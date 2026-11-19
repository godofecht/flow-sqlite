#!/usr/bin/env python3
"""difftest.py — differential harness: flow-sqlite vs the system sqlite3 CLI.

Runs every SQL script in tests/corpus/ through both engines with a fresh
database and diffs the normalized outputs. Any mismatch (wrong values,
different row counts, different error behavior) fails the run.

Engines
-------
* flow-sqlite: the compiled REPL binary (build/repl in this repo, rebuilt
  whenever any src/*.flow is newer), run against a fresh repl.db (the REPL
  reloads that file, so deleting it per script gives a clean start). The build
  is hermetic (Python transpiler + clang into build/, not the shared
  ~/flow/build dir), so concurrent builds elsewhere can't collide with it.
* sqlite3: the system CLI with `-header` on `:memory:` (list mode is the
  default pipe-separated output; NULL renders as the empty string, matching
  the flow REPL).

Normalization
-------------
* Flow-only artifacts are dropped: the banner, `sqlite> ` prompts, `bye`,
  `(N rows)` count lines (the data lines themselves verify counts).
* Errors from both engines map to canonical tokens (e.g. "no such table",
  "unique"), so wording/format differences don't count as mismatches.
* Scripts may end with a `-- KNOWN: <reason>` comment naming a documented
  divergence; such a script's diffs are reported as known (non-fatal).
"""
import glob
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORPUS = os.path.join(ROOT, "tests", "corpus")
REPL_SRC = os.path.join(ROOT, "src", "repl.flow")
FLOW = os.environ.get("FLOW", os.path.expanduser("~/flow/flow"))
BUILD = os.path.join(ROOT, "build", "repl")
SQLITE3 = os.environ.get("SQLITE3", "sqlite3")
DB = os.path.join(ROOT, "repl.db")
# sqlite3 runs against a temp FILE db (not :memory:) so the two engines share
# the same environment: on a memory db sqlite reports journal_mode=memory and
# hides mmap_size (no rows), both file-only behaviors that would diverge from
# flow's file-backed repl.db for no real reason.
SQLITE_DB = os.path.join(ROOT, "difftest_sqlite.db")

# ---------------------------------------------------------------------------
# Canonical error mapping (both engines -> one token)
# ---------------------------------------------------------------------------
ERR_KEYS = [
    (re.compile(r"no such table"), "no such table"),
    (re.compile(r"no such column"), "no such column"),
    (re.compile(r"ambiguous column"), "ambiguous column"),
    (re.compile(r"no such index"), "no such index"),
    (re.compile(r"no such collation"), "no such collation"),
    (re.compile(r"cannot store"), "datatype mismatch"),
    (re.compile(r"unknown datatype"), "datatype mismatch"),
    (re.compile(r"missing datatype"), "datatype mismatch"),
    (re.compile(r"already exists"), "table already exists"),
    (re.compile(r"there is already a table named"), "table already exists"),
    (re.compile(r"columns but \d+ values"), "wrong number of values"),
    (re.compile(r"wrong number of values"), "wrong number of values"),
    (re.compile(r"NOT NULL constraint"), "not null"),
    (re.compile(r"UNIQUE constraint"), "unique"),
    (re.compile(r"CHECK constraint"), "check constraint"),
    (re.compile(r"misuse of aggregate"), "misuse of aggregate"),
    (re.compile(r"column reference without FROM"), "no such column"),
    (re.compile(r"PRIMARY KEY must be"), "datatype mismatch"),
    (re.compile(r"unsupported function"), "unsupported function"),
    (re.compile(r"no such function"), "unsupported function"),
    (re.compile(r"has no column named"), "no such column"),
    (re.compile(r"table full"), "table full"),
    (re.compile(r"row too large"), "row too large"),
    (re.compile(r"too many tables"), "too many tables"),
    (re.compile(r"too many tokens"), "too many tokens"),
    (re.compile(r"cannot start a transaction within a transaction"), "tx in tx"),
    (re.compile(r"cannot commit - no transaction is active"), "tx no-commit"),
    (re.compile(r"cannot rollback - no transaction is active"), "tx no-rollback"),
    (re.compile(r"syntax error"), "parse error"),
    (re.compile(r"near \""), "parse error"),
    (re.compile(r"expected "), "parse error"),
    (re.compile(r"unsupported"), "parse error"),
]


def canon_error(msg: str) -> str:
    for rx, key in ERR_KEYS:
        if rx.search(msg):
            return key
    return "parse error"


def _is_tl_row(line):
    # a PRAGMA table_list data row: schema|name|type|ncol|wr|strict, where
    # the type field is a real table/view name category. sqlite's table_list
    # row order is page-layout dependent (deliberately unordered), so both
    # canons sort these runs positionally.
    parts = line.split("|")
    return len(parts) == 6 and parts[2] in ("table", "view")


def _sort_tl_block(lines):
    out = []
    i = 0
    while i < len(lines):
        if _is_tl_row(lines[i]):
            j = i
            while j < len(lines) and _is_tl_row(lines[j]):
                j += 1
            out.extend(sorted(lines[i:j]))
            i = j
        else:
            out.append(lines[i])
            i += 1
    return out


def canon_flow(out: str):
    lines = []
    for raw in out.splitlines():
        line = raw.strip()
        if not line or line.startswith("flow-sqlite shell"):
            continue
        # the REPL glues several prompts onto one line (e.g. the header after
        # DDL statements): strip every leading "sqlite>" before processing
        while line.startswith("sqlite>"):
            line = line[len("sqlite>"):].lstrip()
        if not line or line == "bye":
            continue
        if line.startswith("\u2139") or line.startswith("\u2705") or line.startswith("\u274c"):
            continue  # launcher info lines
        if re.match(r"\(\d+ rows\)$", line):
            continue  # counts are verified by the data lines themselves
        if line.startswith("Error: "):
            lines.append("ERR " + canon_error(line[7:]))
        else:
            lines.append(line)
    return _sort_tl_block(lines)


def canon_sqlite(out: str):
    raw = out.splitlines()
    # drop the CLI's echoed statement + caret pairs on syntax errors
    cleaned = []
    for i, r in enumerate(raw):
        if "error here" in r:
            if cleaned:
                cleaned.pop()  # the echoed statement that precedes the caret
            continue
        cleaned.append(r)
    lines = []
    for raw in cleaned:
        line = raw.strip()
        if not line:
            continue
        m = re.match(r"Runtime error near line \d+: (.*?)(?: \(\d+\))?$", line)
        if m:
            lines.append("ERR " + canon_error(m.group(1)))
            continue
        m = re.match(r"Parse error near line \d+: (.*)$", line)
        if m:
            lines.append("ERR " + canon_error(m.group(1)))
            continue  # prepare errors abort the statement, not the batch
        m = re.match(r"Runtime error: (.*?)(?: \(\d+\))?$", line)
        if m:
            lines.append("ERR " + canon_error(m.group(1)))
            continue
        m = re.match(r"Parse error: (.*)$", line)
        if m:
            lines.append("ERR " + canon_error(m.group(1)))
            continue
        lines.append(line)
    return _sort_tl_block(lines)


# ---------------------------------------------------------------------------
# Engine runners
# ---------------------------------------------------------------------------
def _build_hermetic():
    """Build the REPL into build/ via the Python transpiler + clang.

    Deliberately avoids the shared ~/flow/build dir and the `flow run`
    launcher: a concurrent build elsewhere on the machine cannot clobber this
    build, and the binary provably comes from this checkout's own tree.
    """
    build_dir = os.path.dirname(BUILD)
    os.makedirs(build_dir, exist_ok=True)
    c_path = BUILD + ".c"
    flow_src = os.path.join(os.path.dirname(FLOW), "src")
    env = dict(os.environ, PYTHONPATH=flow_src)
    print("building flow REPL binary...")
    subprocess.run([sys.executable, "-m", "flow.transpiler", REPL_SRC, "--c", "--lenient", "-o", c_path],
                   cwd=ROOT, check=True, env=env, capture_output=True, text=True)
    subprocess.run(["clang", "-std=c11", "-O2", "-Wno-everything", "-lm", c_path, "-o", BUILD],
                   check=True, capture_output=True, text=True)


def ensure_built():
    newest = max(os.path.getmtime(p) for p in glob.glob(os.path.join(ROOT, "src", "*.flow")))
    if os.path.exists(BUILD) and os.path.getmtime(BUILD) >= newest:
        return
    _build_hermetic()


def _clean_attach_files():
    # corpus scripts may ATTACH auxiliary databases (tests/corpus/*_attach.sql
    # uses a63_aux.db); they must not leak between runs or the second run
    # sees a stale schema
    for f in glob.glob(os.path.join(ROOT, "*_aux.db")) + glob.glob(os.path.join(ROOT, "*_aux.db-journal")):
        if os.path.exists(f):
            os.remove(f)


def run_flow(sql: str) -> str:
    for f in (DB, DB + "-journal"):
        if os.path.exists(f):
            os.remove(f)
    _clean_attach_files()
    # decode with errors="replace": blob columns can hold arbitrary bytes
    # (e.g. SELECT x'DEADBEEF' prints raw binary), which strict UTF-8 rejects
    p = subprocess.run([BUILD], input=sql.encode(), capture_output=True, cwd=ROOT)
    return (p.stdout or b"").decode(errors="replace") + (p.stderr or b"").decode(errors="replace")


def run_sqlite(sql: str) -> str:
    # the aux file must be fresh for sqlite too: flow may have just written
    # it in flow's own on-disk format, which sqlite cannot read
    _clean_attach_files()
    # fresh file db (plus any journal/wal shards from a previous script)
    for f in (SQLITE_DB, SQLITE_DB + "-journal", SQLITE_DB + "-wal", SQLITE_DB + "-shm"):
        if os.path.exists(f):
            os.remove(f)
    # run under a pty so stdout and stderr interleave in real time (errors
    # stay at their statement's position in the script, like the flow side).
    # stdin is fed from a thread: sqlite3 stops consuming stdin whenever its
    # pty output buffer is full, so a blocking write of a large script (over
    # the ~64KB pipe buffer) deadlocks unless draining and feeding overlap.
    import pty
    import threading
    master, slave = pty.openpty()
    p = subprocess.Popen([SQLITE3, "-header", SQLITE_DB],
                         stdin=subprocess.PIPE, stdout=slave,
                         stderr=subprocess.STDOUT)
    os.close(slave)

    def _feed():
        try:
            p.stdin.write(sql.encode())
        except (BrokenPipeError, OSError):
            pass
        finally:
            try:
                p.stdin.close()
            except OSError:
                pass

    feeder = threading.Thread(target=_feed, daemon=True)
    feeder.start()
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
    # remove the sqlite file db so it never leaks into the repo or the next run
    for f in (SQLITE_DB, SQLITE_DB + "-journal", SQLITE_DB + "-wal", SQLITE_DB + "-shm"):
        if os.path.exists(f):
            try:
                os.remove(f)
            except OSError:
                pass
    return out.decode(errors="replace")


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
def main(argv):
    only = set(argv)  # argv is already sys.argv[1:]
    ensure_built()
    scripts = sorted(glob.glob(os.path.join(CORPUS, "*.sql")))
    if only:
        scripts = [s for s in scripts if os.path.basename(s) in only]
    if not scripts:
        print("FAIL: no corpus scripts found under tests/corpus/ (0-script run is never a pass)")
        return 1
    total = failed = known = 0
    for path in scripts:
        sql = open(path).read()
        total += 1
        name = os.path.basename(path)
        known_reason = None
        for line in sql.splitlines():
            m = re.match(r"\s*-- KNOWN:\s*(.*)$", line)
            if m:
                known_reason = m.group(1).strip()
        flow = canon_flow(run_flow(sql))
        sq = canon_sqlite(run_sqlite(sql))
        if flow == sq:
            print("PASS  %-28s" % name)
            continue
        failed += 1
        tag = "KNOWN" if known_reason else "FAIL"
        print("%s  %-28s (%s)" % (tag, name, known_reason or "mismatch"))
        if known_reason:
            known += 1
            continue
        # show a unified-ish diff of the two normalized streams
        import difflib
        for d in list(difflib.unified_diff(sq, flow, "sqlite3", "flow-sqlite", lineterm=""))[:60]:
            print("    " + d)
    print("----")
    print("corpus: %d scripts, %d mismatched (%d known, %d unexpected)" % (total, failed, known, failed - known))
    return 1 if failed > known else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
