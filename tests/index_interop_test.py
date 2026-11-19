#!/usr/bin/env python3
"""index_interop_test.py: index b-trees in sqlite's on-disk format.

flow to sqlite3: flow builds tables and indexes (several levels deep, text
under NOCASE, NULLs, reals, large keys that spill to overflow pages, UNIQUE
and multi-column indexes),
then changes them (DELETE, UPDATE, INSERT, REINDEX, VACUUM). After each step
sqlite3 must pass PRAGMA integrity_check on the file, and every index must
give the same rows when sqlite3 reads through it (INDEXED BY) as when it
scans the table.

sqlite3 to flow: sqlite3 writes the same schema and data. flow must open the
file, answer index-driven queries the way sqlite3 does, enforce UNIQUE from
the index, and keep the indexes valid through its own changes. sqlite3 then
checks the file again.

WITHOUT ROWID tables keep their own b-tree layout and are not covered here.

Usage:
  python3 tests/index_interop_test.py     # uses build/repl
"""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sessions

FLOW_DB = sessions.FLOW_DB
SQLITE_DB = sessions.SQLITE_DB

fails = []
npass = 0


def check(name, ok, detail=""):
    global npass
    if ok:
        npass += 1
        print("PASS  " + name)
    else:
        fails.append(name)
        print("FAIL  " + name + "\n" + str(detail)[:600])


SCHEMA = """CREATE TABLE t(id INTEGER PRIMARY KEY, a INT, b TEXT, c REAL, d TEXT COLLATE NOCASE, u INT);
CREATE INDEX i_a ON t(a);
CREATE INDEX i_b ON t(b);
CREATE INDEX i_cd ON t(c, d);
CREATE INDEX i_d ON t(d);
CREATE UNIQUE INDEX u_u ON t(u);
CREATE TABLE s(x, y);
CREATE INDEX s_x ON s(x);
"""

N = 2600


def data_sql():
    rnd = random.Random(7)
    words = ["alpha", "Beta", "GAMMA", "delta", "Epsilon", "zeta", "eta", "THETA", "iota", "kappa"]
    out = ["BEGIN;"]
    for i in range(1, N + 1):
        a = "NULL" if i % 17 == 0 else str(rnd.choice([-5, 0, 1, 2, 3, 100, 2 ** 40, -2 ** 33, 2.5, -7.25, rnd.randint(-1000, 1000)]))
        if i % 41 == 0:
            b = "NULL"
        elif i % 97 == 0:
            b = "'" + ("long%d-" % i) * 200 + "'"      # about 1.4 KB key, spills to overflow
        else:
            b = "'%s-%d'" % (rnd.choice(words), rnd.randint(0, 500))
        c = "NULL" if i % 23 == 0 else repr(round(rnd.uniform(-50, 50), 3) + 0.0001)
        d = "'%s'" % rnd.choice(words) if i % 31 else "NULL"
        out.append("INSERT INTO t VALUES (%d, %s, %s, %s, %s, %d);" % (i, a, b, c, d, i * 7))
    for i in range(300):
        out.append("INSERT INTO s VALUES (%s, %d);" % (rnd.choice(["NULL", "'x'", "x'00ff'", "1.5", "7"]), i))
    out.append("COMMIT;")
    return "\n".join(out) + "\n"


CHANGES = [
    "DELETE FROM t WHERE id % 3 = 0;\nDELETE FROM s WHERE y % 2 = 0;\n",
    "UPDATE t SET a = a + 1, d = 'Moved' WHERE id % 5 = 1;\n",
    "INSERT INTO t(a, b, c, d, u) SELECT a, b, c, d, u + 100000 FROM t WHERE id % 2 = 0;\n",
    "REINDEX;\n",
    "VACUUM;\n",
    "DELETE FROM t WHERE a IN (100, 2, 3, 0, 1) OR id % 4 <> 1;\nDELETE FROM s;\n",
]

# index -> (columns the index orders by), used to compare an INDEXED BY scan with a table scan
INDEXES = [("t", "i_a", "a"), ("t", "i_b", "b"), ("t", "i_cd", "c, d"), ("t", "i_d", "d"),
           ("t", "u_u", "u"), ("s", "s_x", "x")]


def via_indexes():
    q = []
    for tab, ix, cols in INDEXES:
        q.append("SELECT count(*) FROM %s INDEXED BY %s;" % (tab, ix))
        q.append("SELECT %s, rowid FROM %s INDEXED BY %s ORDER BY %s, rowid;" % (cols, tab, ix, cols))
    return "\n".join(q) + "\n"


def via_scans():
    q = []
    for tab, ix, cols in INDEXES:
        q.append("SELECT count(*) FROM %s NOT INDEXED;" % tab)
        q.append("SELECT %s, rowid FROM %s NOT INDEXED ORDER BY %s, rowid;" % (cols, tab, cols))
    return "\n".join(q) + "\n"


PROBES = """SELECT id FROM t WHERE a = 100 ORDER BY id;
SELECT id FROM t WHERE a = 1099511627776 ORDER BY id;
SELECT id FROM t WHERE a > 900 ORDER BY id;
SELECT id FROM t WHERE b = 'alpha-7' ORDER BY id;
SELECT id FROM t WHERE b >= 'delta' AND b < 'eta' ORDER BY id;
SELECT id, length(b) FROM t WHERE b LIKE 'long%' ORDER BY b;
SELECT id FROM t WHERE d = 'alpha' ORDER BY id;
SELECT id FROM t WHERE d = 'ALPHA' ORDER BY id;
SELECT d, count(*) FROM t GROUP BY d ORDER BY d;
SELECT id FROM t WHERE c = 3 ORDER BY id;
SELECT id FROM t WHERE c > 40.5 ORDER BY id;
SELECT id FROM t WHERE c IS NULL ORDER BY id;
SELECT id FROM t WHERE a IS NULL ORDER BY id;
SELECT id FROM t WHERE u = 700;
SELECT y FROM s WHERE x = 'x' ORDER BY y;
SELECT y FROM s WHERE x = 7 ORDER BY y;
SELECT y FROM s WHERE x = 1.5 ORDER BY y;
SELECT y FROM s WHERE x IS NULL ORDER BY y;
SELECT count(*) FROM t;
"""


def integrity(db):
    out = sessions.sqlite_raw("PRAGMA integrity_check;\n", db=db).replace("\r", "").strip()
    return out[len("integrity_check"):].strip() if out.startswith("integrity_check") else out


def same_via_index(tag, db):
    a = sessions.sqlite(via_indexes(), db=db)
    b = sessions.sqlite(via_scans(), db=db)
    # the INDEXED BY output lists the same numbers as the scan output
    check(tag + " sqlite3 reads every index like a table scan", a == b and len(a) > 100,
          (a[:200], b[:200]))


def flow_to_sqlite():
    sessions.rm(FLOW_DB)
    steps = [("build", SCHEMA + data_sql())] + [("change %d" % i, c) for i, c in enumerate(CHANGES, 1)]
    for i, (name, sql) in enumerate(steps):
        sessions.flow(sql, fresh=(i == 0))
        ic = integrity(FLOW_DB)
        check("flow->sqlite3 %s: integrity_check" % name, ic == "ok", ic)
        if i < len(steps) - 1:
            same_via_index("flow->sqlite3 %s:" % name, FLOW_DB)
        if i == 0:
            f = sessions.flow(PROBES)
            s = sessions.sqlite(PROBES, db=FLOW_DB)
            check("flow->sqlite3 build: flow and sqlite3 answer the probes alike", f == s,
                  "flow:\n%s\nsqlite3:\n%s" % (f[:300], s[:300]))
    sessions.rm(FLOW_DB)


def sqlite_to_flow():
    sessions.rm(FLOW_DB)
    sessions.sqlite(SCHEMA + data_sql(), fresh=True, db=SQLITE_DB)
    ic = integrity(SQLITE_DB)
    check("sqlite3->flow build: sqlite3 integrity_check", ic == "ok", ic)
    sessions.copy_db(SQLITE_DB, FLOW_DB)
    raw = sessions.flow_raw("SELECT count(*) FROM t;\n")
    check("sqlite3->flow: flow opens a file with indexes", "unsupported" not in raw and str(N) in raw, raw[:300])
    f = sessions.flow(PROBES)
    s = sessions.sqlite(PROBES, db=SQLITE_DB)
    check("sqlite3->flow: flow answers index probes like sqlite3", f == s,
          "flow:\n%s\nsqlite3:\n%s" % (f[:300], s[:300]))
    f = sessions.flow(via_scans())
    s = sessions.sqlite(via_scans(), db=SQLITE_DB)
    check("sqlite3->flow: full ordered reads match", f == s, (f[:200], s[:200]))
    # UNIQUE is enforced from sqlite3's index pages
    errs = sessions.flow_errors("INSERT INTO t(a, u) VALUES (1, 700);\n")
    check("sqlite3->flow: UNIQUE enforced from sqlite3's index", errs and "UNIQUE" in errs[0], errs)
    f = sessions.flow("SELECT count(*) FROM t WHERE u = 700;\n")
    s = sessions.sqlite("SELECT count(*) FROM t WHERE u = 700;\n", db=SQLITE_DB)
    check("sqlite3->flow: the failed insert left no row", f == s and "1" in f, (f, s))
    # flow changes the file and sqlite3 checks it after each step
    for i, c in enumerate(CHANGES, 1):
        sessions.flow(c)
        ic = integrity(FLOW_DB)
        check("sqlite3->flow change %d: sqlite3 integrity_check" % i, ic == "ok", ic)
        if i < len(CHANGES):
            same_via_index("sqlite3->flow change %d:" % i, FLOW_DB)
    # sqlite3 can carry on in a file flow has rewritten
    sessions.rm(FLOW_DB)
    sessions.copy_db(SQLITE_DB, FLOW_DB)
    sessions.flow("DELETE FROM t WHERE id % 2 = 0;\nINSERT INTO t(a, b, c, d, u) VALUES (1, 'zz', 1.5, 'Q', 99999999);\n")
    out = sessions.sqlite("INSERT INTO t(a, b, c, d, u) VALUES (2, 'yy', 2.5, 'R', 99999998);\n"
                          "DELETE FROM t WHERE id % 5 = 0;\n", db=FLOW_DB)
    ic = integrity(FLOW_DB)
    check("flow then sqlite3 write the same file: integrity_check", ic == "ok", (ic, out))
    same_via_index("flow then sqlite3:", FLOW_DB)
    sessions.rm(FLOW_DB)
    sessions.rm(SQLITE_DB)


def python_sqlite_to_flow():
    """A file with no reserved bytes (the sqlite3 module in Python) takes
    the same path, and flow writes to it without rebuilding it first."""
    import sqlite3
    sessions.rm(FLOW_DB)
    con = sqlite3.connect(FLOW_DB)
    con.executescript(SCHEMA + data_sql())
    con.commit()
    con.close()
    with open(FLOW_DB, "rb") as fh:
        hdr = fh.read(100)
    check("python sqlite3 file: no reserved bytes", hdr[20] == 0, hdr[20])
    f = sessions.flow(PROBES)
    s = sessions.sqlite(PROBES, db=FLOW_DB)
    check("python sqlite3 file: flow answers index probes like sqlite3", f == s, (f[:200], s[:200]))
    for i, c in enumerate(CHANGES[:3], 1):
        sessions.flow(c)
        ic = integrity(FLOW_DB)
        check("python sqlite3 file, flow change %d: integrity_check" % i, ic == "ok", ic)
    sessions.rm(FLOW_DB)


def legacy_file():
    """A file from a flow build that kept indexes in its own entry format has
    zero at header offset 96. Flow rebuilds such a file when it opens it."""
    sessions.flow(SCHEMA + data_sql(), fresh=True)
    with open(FLOW_DB, "rb") as fh:
        data = bytearray(fh.read())
    check("flow stamps the library version at header offset 96", data[96:100] == (3051000).to_bytes(4, "big"), data[96:100])
    data[96:100] = b"\0\0\0\0"
    with open(FLOW_DB, "wb") as fh:
        fh.write(data)
    out = sessions.flow("SELECT count(*) FROM t;\n")
    check("legacy file opens", str(N) in out, out)
    with open(FLOW_DB, "rb") as fh:
        stamp = fh.read(100)[96:100]
    check("legacy file is rewritten with the version stamp", stamp == (3051000).to_bytes(4, "big"), stamp)
    ic = integrity(FLOW_DB)
    check("legacy file: integrity_check after the rewrite", ic == "ok", ic)
    same_via_index("legacy file:", FLOW_DB)
    sessions.rm(FLOW_DB)


def small_cases():
    # a single-leaf index, a multi-column unique index and an empty index
    sql = ("CREATE TABLE q(a, b, c);\nCREATE INDEX q_ab ON q(a, b);\nCREATE UNIQUE INDEX q_c ON q(c);\n"
           "CREATE INDEX q_empty ON q(b);\nINSERT INTO q VALUES (1, 'x', 10), (1, 'y', 11), (2, 'x', 12);\n"
           "DELETE FROM q;\nINSERT INTO q VALUES (3, 'z', 13);\n")
    sessions.flow(sql, fresh=True)
    ic = integrity(FLOW_DB)
    check("small index trees: integrity_check", ic == "ok", ic)
    out = sessions.sqlite("SELECT a, b, c FROM q INDEXED BY q_ab;\nSELECT c FROM q INDEXED BY q_c;\n", db=FLOW_DB)
    check("small index trees: sqlite3 reads through the indexes", "3|z|13" in out and "13" in out, out)
    sessions.rm(FLOW_DB)


def main():
    small_cases()
    flow_to_sqlite()
    sqlite_to_flow()
    python_sqlite_to_flow()
    legacy_file()
    print("----")
    print("index interop: %d checks passed, %d failed" % (npass, len(fails)))
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
