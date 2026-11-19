#!/usr/bin/env python3
"""sessions.py: run SQL through flow-sqlite and sqlite3 against database
files that persist between calls.

tests/difftest.py gives every corpus script a fresh database and removes it
afterwards. The multi-session tests (tests/autoinc_test.py) need to close a
database and open it again, hand one engine the file the other wrote, and
compare raw error text. These runners do that. Output normalization is
shared with difftest (canon_flow / canon_sqlite).
"""
import os
import pty
import shutil
import subprocess
import threading

import difftest

ROOT = difftest.ROOT
REPL = difftest.BUILD
SQLITE3 = difftest.SQLITE3
FLOW_DB = difftest.DB            # the REPL always opens repl.db in its cwd
SQLITE_DB = os.path.join(ROOT, "sessions_sqlite.db")
SHARDS = ("", "-journal", "-wal", "-shm")


def rm(base):
    for s in SHARDS:
        if os.path.exists(base + s):
            os.remove(base + s)


def copy_db(src, dst):
    rm(dst)
    for s in SHARDS:
        if os.path.exists(src + s):
            shutil.copyfile(src + s, dst + s)


def flow_raw(sql, fresh=False):
    """Run sql through the flow REPL on repl.db. fresh=True starts empty."""
    if fresh:
        rm(FLOW_DB)
    p = subprocess.run([REPL], input=sql.encode(), capture_output=True, cwd=ROOT)
    return (p.stdout or b"").decode(errors="replace") + (p.stderr or b"").decode(errors="replace")


def sqlite_raw(sql, fresh=False, db=None):
    """Run sql through the sqlite3 CLI on db (default: the session file).
    A pty keeps stdout and stderr interleaved in statement order."""
    db = db or SQLITE_DB
    if fresh:
        rm(db)
    master, slave = pty.openpty()
    p = subprocess.Popen([SQLITE3, "-header", db], stdin=subprocess.PIPE,
                         stdout=slave, stderr=subprocess.STDOUT, cwd=ROOT)
    os.close(slave)

    def feed():
        try:
            p.stdin.write(sql.encode())
        except (BrokenPipeError, OSError):
            pass
        finally:
            try:
                p.stdin.close()
            except OSError:
                pass

    threading.Thread(target=feed, daemon=True).start()
    out = b""
    while True:
        try:
            chunk = os.read(master, 4096)
        except OSError:
            break
        if not chunk:
            break
        out += chunk
    p.wait()
    os.close(master)
    return out.decode(errors="replace")


def flow(sql, fresh=False):
    return difftest.canon_flow(flow_raw(sql, fresh))


def sqlite(sql, fresh=False, db=None):
    return difftest.canon_sqlite(sqlite_raw(sql, fresh, db))


def flow_errors(sql, fresh=False):
    """The exact error messages flow reports, in order."""
    out = []
    for line in flow_raw(sql, fresh).splitlines():
        line = line.strip()
        while line.startswith("sqlite>"):
            line = line[len("sqlite>"):].lstrip()
        if line.startswith("Error: "):
            out.append(line[len("Error: "):])
    return out


def sqlite_errors(sql, fresh=False, db=None):
    """The exact error messages sqlite3 reports, in order, without the CLI's
    "near line N" prefix and "(code)" suffix."""
    import re
    out = []
    for line in sqlite_raw(sql, fresh, db).splitlines():
        m = re.match(r"\s*(?:Runtime|Parse) error(?: near line \d+)?: (.*?)(?: \(\d+\))?\s*$", line)
        if m:
            out.append(m.group(1))
    return out
