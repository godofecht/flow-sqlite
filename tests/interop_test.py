#!/usr/bin/env python3
"""interop_test.py — differential file-format interop between flow-sqlite and
the system sqlite3 CLI.

Milestone 40 verification: flow-sqlite writes SQLite's canonical on-disk
freelist (trunk/leaf pages, fileformat2.html §1.5) and overflow-page chains
(§1.7), so a database written by flow can be opened, read, checked with
PRAGMA integrity_check, and VACUUMed by real sqlite3 — and vice versa, flow
can open a database written by sqlite3 that contains a freelist and overflow
records, allocate pages from sqlite's freelist, and hand the file back.

Each test runs a scenario in a scratch dir and reports PASS/FAIL; the script
exits non-zero if any test fails.

Usage:
  python3 tests/interop_test.py              # uses build/repl (rebuilds if stale)
  REPL=/path/to/repl python3 tests/interop_test.py
"""

import os
import shutil
import struct
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REPL = os.environ.get("REPL", os.path.join(ROOT, "build", "repl"))
SQLITE3 = os.environ.get("SQLITE3", "sqlite3")
PAGE = 4096

PASS = 0
FAILS = []


def check(name, cond, detail=""):
    global PASS
    if cond:
        print(f"PASS  {name}")
    else:
        PASS = 1
        FAILS.append(name)
        print(f"FAIL  {name} {detail}")


def flow(sql, cwd):
    """Run SQL through the flow repl in cwd against repl.db; return stdout."""
    p = subprocess.run([REPL], input=sql.encode(), capture_output=True, cwd=cwd)
    return (p.stdout or b"").decode(errors="replace")


def sqlite(sql, cwd, db="repl.db"):
    """Run SQL through the system sqlite3 CLI against db; return stdout.
    -noheader keeps the output bare (like the flow repl's rows), so checks
    compare values without column-name header lines."""
    p = subprocess.run([SQLITE3, "-noheader", db, sql], capture_output=True, cwd=cwd)
    return (p.stdout or b"").decode(errors="replace") + (p.stderr or b"").decode(errors="replace")


def sqlite3_count(sql, cwd):
    p = subprocess.run([SQLITE3, "-noheader", ":memory:", sql], capture_output=True, cwd=cwd)
    return (p.stdout or b"").decode().strip()


def rd32(data, off):
    return struct.unpack(">I", data[off:off + 4])[0]


def walk_freelist(data):
    """Return (trunk_count, leaf_count, seen_set) for a canonical freelist."""
    trunk = rd32(data, 32)
    nfree = rd32(data, 36)
    trunks = 0
    leaves = 0
    seen = set()
    t = trunk
    guard = 0
    while t != 0 and guard <= nfree + 1:
        seen.add(t)
        trunks += 1
        pg = data[(t - 1) * PAGE:(t) * PAGE]
        nleaf = rd32(pg, 4)
        for i in range(nleaf):
            leaf = rd32(pg, 8 + 4 * i)
            seen.add(leaf)
            leaves += 1
        t = rd32(pg, 0)
        guard += 1
    return trunks, leaves, seen


def fresh(dirpath):
    for f in os.listdir(dirpath):
        if f == "repl.db" or f.startswith("repl.db-"):
            os.remove(os.path.join(dirpath, f))


def main():
    if not os.path.exists(REPL):
        print(f"FATAL: repl not found at {REPL} — build it first (tests/difftest.py builds it)")
        sys.exit(2)

    work = tempfile.mkdtemp(prefix="fsqinterop.")
    print(f"scratch: {work}")
    print(f"sqlite3: {SQLITE3} ({subprocess.run([SQLITE3, '--version'], capture_output=True, text=True).stdout.strip()})")

    # ------------------------------------------------------------------
    # A. single-trunk freelist: flow frees pages, sqlite3 must accept them
    # ------------------------------------------------------------------
    fresh(work)
    flow_sql = "CREATE TABLE big(a INTEGER PRIMARY KEY, b TEXT);\n" + \
        "\n".join(f"INSERT INTO big VALUES ({i}, 'row-{i}-pad');" for i in range(1, 500)) + \
        "\nDROP TABLE big;\n.exit\n"
    flow(flow_sql, work)
    data = open(os.path.join(work, "repl.db"), "rb").read()
    nfree = rd32(data, 36)
    trunks, leaves, seen = walk_freelist(data)
    check("A1 flow freelist structurally valid", trunks >= 1 and trunks + leaves == nfree,
          f"trunks={trunks} leaves={leaves} nfree={nfree}")
    ic = sqlite("PRAGMA integrity_check;", work).strip()
    check("A2 sqlite3 integrity_check on flow db", ic == "ok", ic[:120])
    fc = sqlite("PRAGMA freelist_count;", work).strip()
    check("A3 sqlite3 freelist_count matches header", fc == str(nfree), f"got {fc} want {nfree}")
    # sqlite3 allocates from flow's freelist and the result stays valid
    out = sqlite("CREATE TABLE t2(a INTEGER PRIMARY KEY, b TEXT); INSERT INTO t2 SELECT value,'x' FROM generate_series(1, 200); SELECT count(*) FROM t2; PRAGMA integrity_check;", work)
    check("A4 sqlite3 allocates from flow freelist", "ok" in out and "200" in out, out[:120])

    # ------------------------------------------------------------------
    # B. multi-trunk freelist (> 1016 free pages forces 2+ trunks)
    # ------------------------------------------------------------------
    fresh(work)
    # ~50-byte rows: 50k rows span ~1200 pages, so the drop frees > 1016
    # pages and the freelist must grow a second trunk
    flow_sql = "CREATE TABLE big(a INTEGER PRIMARY KEY, b TEXT);\n" + \
        "\n".join(f"INSERT INTO big VALUES ({i}, 'row-{i}-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx');" for i in range(1, 50000)) + \
        "\nDROP TABLE big;\n.exit\n"
    flow(flow_sql, work)
    data = open(os.path.join(work, "repl.db"), "rb").read()
    nfree = rd32(data, 36)
    trunks, leaves, seen = walk_freelist(data)
    check("B1 multi-trunk freelist", trunks >= 2 and trunks + leaves == nfree,
          f"trunks={trunks} leaves={leaves} nfree={nfree}")
    ic = sqlite("PRAGMA integrity_check;", work).strip()
    check("B2 sqlite3 integrity_check multi-trunk", ic == "ok", ic[:120])
    out = sqlite("CREATE TABLE t2(a INTEGER PRIMARY KEY); INSERT INTO t2 SELECT value FROM generate_series(1,3000); VACUUM; PRAGMA integrity_check; SELECT count(*) FROM t2;", work)
    check("B3 sqlite3 VACUUM on multi-trunk flow db", "ok" in out and "3000" in out, out[:120])

    # ------------------------------------------------------------------
    # C. overflow pages: flow writes records > one page, sqlite3 reads them
    # ------------------------------------------------------------------
    fresh(work)
    sizes = [4096, 4095, 4200, 8000, 20000, 100000]
    flow_sql = "CREATE TABLE big(a INTEGER PRIMARY KEY, b TEXT);\n" + \
        "\n".join(f"INSERT INTO big VALUES ({i}, '{'x' * n}');" for i, n in enumerate(sizes, 1)) + \
        "\n.exit\n"
    flow(flow_sql, work)
    out = sqlite("PRAGMA integrity_check; SELECT a, length(b) FROM big ORDER BY a;", work).strip()
    want = "ok\n" + "\n".join(f"{i}|{n}" for i, n in enumerate(sizes, 1))
    check("C1 sqlite3 reads flow overflow records", out == want,
          f"got {out[:100]!r} want {want[:100]!r}")
    out = sqlite("VACUUM; PRAGMA integrity_check; SELECT a, length(b) FROM big ORDER BY a;", work).strip()
    check("C2 sqlite3 VACUUM keeps overflow records", out == want, out[:120])

    # ------------------------------------------------------------------
    # D. reverse: flow opens sqlite3-written db (freelist + overflow),
    #    reads it, allocates from sqlite's freelist, hands it back
    # ------------------------------------------------------------------
    fresh(work)
    s3 = """
import sqlite3
con = sqlite3.connect('repl.db')
cur = con.cursor()
cur.execute('CREATE TABLE big(a INTEGER PRIMARY KEY, b TEXT)')
for i in range(1, 10):
    cur.execute('INSERT INTO big VALUES (?, ?)', (i, 'y' * (i * 5000)))
cur.execute('CREATE TABLE dropme(a INTEGER PRIMARY KEY)')
for i in range(1, 3000):
    cur.execute('INSERT INTO dropme VALUES (?)', (i,))
cur.execute('DROP TABLE dropme')
con.commit(); con.close()
"""
    subprocess.run([sys.executable, "-c", s3], cwd=work, check=True)
    out = flow("SELECT a, length(b) FROM big ORDER BY a;\n.exit\n", work)
    want = [f"{i}|{i * 5000}" for i in range(1, 10)]
    check("D1 flow reads sqlite overflow records", all(w in out for w in want),
          [w for w in want if w not in out][:3])
    out = flow("CREATE TABLE t2(x INTEGER PRIMARY KEY, y TEXT);\nINSERT INTO t2 VALUES (1, 'hello');\nSELECT count(*) FROM t2;\n.exit\n", work)
    check("D2 flow allocates from sqlite freelist", "(1 rows)" in out, out[-200:])
    ic = sqlite("PRAGMA integrity_check; SELECT * FROM t2;", work).strip()
    check("D3 sqlite3 re-reads flow-modified file", ic.startswith("ok") and "1|hello" in ic, ic[:120])

    # ------------------------------------------------------------------
    # E. rollback journal: freeing pages inside a rolled-back txn restores
    # ------------------------------------------------------------------
    fresh(work)
    flow_sql = "CREATE TABLE big(a INTEGER PRIMARY KEY, b TEXT);\n" + \
        "\n".join(f"INSERT INTO big VALUES ({i}, 'x');" for i in range(1, 601)) + \
        "\nBEGIN;\nDROP TABLE big;\nROLLBACK;\nSELECT count(*) FROM big;\n.exit\n"
    out = flow(flow_sql, work)
    check("E1 rollback restores dropped table", "600" in out and "(1 rows)" in out, out[-200:])
    ic = sqlite("PRAGMA integrity_check; SELECT count(*) FROM big; PRAGMA freelist_count;", work).strip()
    check("E2 sqlite3 agrees after flow rollback", ic.startswith("ok") and "600" in ic, ic[:120])

    # ------------------------------------------------------------------
    # F. WAL mode: freelist operations go through the wal; sqlite3 recovers
    # ------------------------------------------------------------------
    fresh(work)
    flow_sql = "PRAGMA journal_mode=WAL;\nCREATE TABLE big(a INTEGER PRIMARY KEY, b TEXT);\n" + \
        "\n".join(f"INSERT INTO big VALUES ({i}, 'r{i}');" for i in range(1, 1500)) + \
        "\nDROP TABLE big;\nCREATE TABLE keep(a INTEGER PRIMARY KEY);\nINSERT INTO keep VALUES (42);\n.exit\n"
    out = flow(flow_sql, work)
    ic = sqlite("PRAGMA integrity_check; SELECT * FROM keep; PRAGMA freelist_count; PRAGMA journal_mode;", work).strip()
    check("F1 sqlite3 recovers flow WAL with freelist", "ok" in ic and "42" in ic and "wal" in ic, ic[:160])

    # ------------------------------------------------------------------
    # H. a whole-number REAL written by sqlite3 is stored as an integer
    # serial type; flow must apply REAL affinity when it reads it (issue 19)
    # ------------------------------------------------------------------
    fresh(work)
    sqlite("CREATE TABLE r(id INTEGER PRIMARY KEY, a REAL, b, c REAL NOT NULL DEFAULT 0); "
           "INSERT INTO r VALUES(1,-48.0,7.0,2.0),(2,3.5,3.5,0.5),(3,0.0,0.0,1e3),(4,NULL,NULL,5.0);", work)
    q = "SELECT id, a, typeof(a), typeof(b), typeof(c) FROM r ORDER BY id;"
    want = sqlite(q, work).strip().splitlines()
    out = flow(q + "\n.exit\n", work)
    got = [l for l in out.splitlines() if "|" in l]
    check("H1 REAL values from sqlite3 file keep their type", [g.split("sqlite> ")[-1] for g in got][-4:] == want[-4:], f"{got[-5:]} vs {want}")
    # ------------------------------------------------------------------
    # G. DELETE that empties table leaves: sqlite3 rejects an empty
    # non-root page, so flow must unlink and free it (issue 18)
    # ------------------------------------------------------------------
    ins = lambda n: "CREATE TABLE t(id INTEGER PRIMARY KEY, v TEXT);\nBEGIN;\n" + \
        "\n".join(f"INSERT INTO t VALUES({i}, 'row number {i} padding padding');" for i in range(1, n + 1)) + "\nCOMMIT;\n"
    cases = [
        ("G1 low range", 2600, "id < 500", 2101),
        ("G2 high range", 2600, "id > 2000", 2000),
        ("G3 middle range", 2600, "id BETWEEN 800 AND 1700", 1699),
        ("G4 every other leaf-sized stripe", 2600, "(id / 60) % 2 = 0", None),
        ("G5 everything", 2600, "1", 0),
        ("G6 three levels, most rows", 60000, "id % 100 != 0", 600),
        ("G7 three levels, low half", 60000, "id <= 30000", 30000),
    ]
    for name, n, cond, want in cases:
        fresh(work)
        flow(ins(n) + f"DELETE FROM t WHERE {cond};\n.exit\n", work)
        ic = sqlite("PRAGMA integrity_check;", work).strip()
        cnt = sqlite("SELECT count(*) FROM t;", work).strip()
        if want is None:
            want = int(sqlite3_count(f"SELECT count(*) FROM (WITH RECURSIVE s(id) AS (SELECT 1 UNION ALL SELECT id+1 FROM s WHERE id<{n}) SELECT id FROM s) WHERE NOT ({cond})", work))
        check(f"{name}: sqlite3 integrity_check", ic == "ok", ic[:120])
        check(f"{name}: sqlite3 row count", cnt == str(want), f"got {cnt} want {want}")
        out = flow("SELECT count(*), sum(id) FROM t;\n.exit\n", work)
        want_sum = sqlite("SELECT sum(id) FROM t;", work).strip()
        check(f"{name}: flow reads same rows back", f"{want}|{want_sum}" in out or (want == 0 and "0|" in out), out[-120:])
    # reinsert after unlinking, then confirm again
    fresh(work)
    flow(ins(2600) + "DELETE FROM t WHERE id < 1500;\nINSERT INTO t VALUES(5, 'again');\nINSERT INTO t VALUES(3000, 'tail');\n.exit\n", work)
    ic = sqlite("PRAGMA integrity_check; SELECT count(*) FROM t;", work).strip()
    check("G8 insert after leaf unlink", ic == "ok\n1103", ic[:120])

    # ------------------------------------------------------------------
    print()
    if PASS == 0:
        print(f"INTEROP PASS — {len([1])} file-format interop scenarios green")
        shutil.rmtree(work, ignore_errors=True)
        sys.exit(0)
    print(f"INTEROP FAIL — {len(FAILS)} failing: {FAILS}")
    sys.exit(1)


if __name__ == "__main__":
    main()
