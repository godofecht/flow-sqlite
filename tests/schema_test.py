#!/usr/bin/env python3
"""schema_test.py: sqlite_schema.sql fidelity across reopen and across engines.

tests/corpus/114 to 116 compare schema text inside one process. This test
covers what a single process cannot:

* reopen: the catalog is rebuilt from the stored CREATE text alone, so each
  session compares the full schema listing with sqlite3 after a close and
  reopen, in rollback-journal and WAL mode;
* flow to sqlite3: sqlite3 opens the file flow wrote and must report the
  same sqlite_schema rows, byte for byte, as it does for its own file, and
  read the same table rows;
* sqlite3 to flow: flow opens a file sqlite3 wrote (tables, views, triggers,
  a renamed table with a quoted name) and must report the same rows;
* attached files: the same exchange for a database created through ATTACH,
  then DETACH and ATTACH again inside one flow session.

Index b-trees still use flow's own entry format. sqlite3 can open a flow
file that has indexes and read its tables, and flow refuses a sqlite3 file
that has indexes with a clear error. Both facts are checked here so a
change in either direction shows up.

Usage:
  python3 tests/schema_test.py           # builds build/repl when stale
"""
import difflib
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import difftest  # noqa: E402
import sessions  # noqa: E402
from sessions import FLOW_DB, SQLITE_DB, rm, copy_db  # noqa: E402

LIST = ("SELECT type, name, tbl_name, sql, typeof(sql) FROM sqlite_schema;\n")
ROOT = difftest.ROOT

# sessions over one database; every statement is on one line (the REPL reads
# a statement per line)
WITH_INDEXES = [
    """CREATE TABLE t1(a INTEGER PRIMARY KEY, b TEXT UNIQUE, c);
CREATE   TABLE  "t 2" ( x  ,  y /* note */ , z );
CREATE TABLE IF NOT EXISTS t3(a, b, PRIMARY KEY(a, b)) WITHOUT ROWID;
CREATE TABLE t5(a PRIMARY KEY, b UNIQUE, c, UNIQUE(b, c));
CREATE TABLE main.t4(a);
CREATE INDEX i1 ON t1(c);
CREATE UNIQUE INDEX IF NOT EXISTS main.i2 ON t1 ( c , b );
CREATE VIEW v1 AS SELECT a, b FROM t1;
CREATE VIEW IF NOT EXISTS main.v2 AS   SELECT a,   b FROM t1 WHERE c IS NOT NULL ;
CREATE TRIGGER tr1 AFTER INSERT ON t1 BEGIN INSERT INTO t4 VALUES (new.a); END;
create table lower_kw(a integer primary key autoincrement, b text default 'x');
INSERT INTO t1(b, c) VALUES ('one', 1), ('two', 2);
INSERT INTO "t 2" VALUES (1, 2, 3);
INSERT INTO t5 VALUES ('k', 1, 2);
INSERT INTO lower_kw(b) VALUES ('z');""",
    """INSERT INTO t1(b, c) VALUES ('one', 9);
INSERT INTO t1(b, c) VALUES ('three', 3);
INSERT INTO t5 VALUES ('k', 5, 5);
CREATE TABLE made AS SELECT a, b AS bb, c + 1, 'lit' FROM t1;
ALTER TABLE t4 ADD COLUMN extra TEXT DEFAULT 'e';
ALTER TABLE t4 RENAME COLUMN extra TO "ex tra";
SELECT * FROM t4;
SELECT * FROM made;""",
    """ALTER TABLE t1 RENAME TO "t one";
INSERT INTO "t one"(b, c) VALUES ('four', 4);
INSERT INTO "t one"(b, c) VALUES ('four', 4);
DROP INDEX i1;
DROP TABLE t5;
CREATE TABLE late(a UNIQUE, b NOT NULL DEFAULT 3);
INSERT INTO late(a) VALUES (1);
INSERT INTO late(a) VALUES (1);""",
    """VACUUM;
INSERT INTO late(a) VALUES (1);
INSERT INTO late(a) VALUES (2);
SELECT * FROM late;
SELECT a, b, c FROM "t one";""",
]

# a database with no index of any kind: both engines can exchange it
NO_INDEXES = [
    """CREATE TABLE p(id INTEGER PRIMARY KEY, name TEXT, n INT DEFAULT 1);
CREATE TABLE log(id INTEGER PRIMARY KEY AUTOINCREMENT, what);
CREATE VIEW big AS SELECT id, name FROM p WHERE n > 1;
CREATE TRIGGER p_ai AFTER INSERT ON p BEGIN INSERT INTO log(what) VALUES ('ins ' || new.name); END;
INSERT INTO p(name, n) VALUES ('a', 1), ('b', 2), ('c', 3);
CREATE TABLE copy AS SELECT id, name, n * 2 AS "n twice" FROM p;""",
    """ALTER TABLE p ADD COLUMN note TEXT;
ALTER TABLE copy RENAME TO "copy 2";
ALTER TABLE log RENAME TO log2;
INSERT INTO p(name, n) VALUES ('d', 4);
SELECT * FROM big;""",
]
NO_INDEXES_PROBE = ('SELECT * FROM p;\nSELECT * FROM "copy 2";\nSELECT * FROM big;\n'
                    'SELECT * FROM sqlite_sequence;\n')
NO_INDEXES_CONT = "INSERT INTO p(name, n) VALUES ('e', 5);\n"

fails = []
npass = 0


def check(name, cond, detail=""):
    global npass
    if cond:
        npass += 1
        print("PASS  %s" % name)
    else:
        fails.append(name)
        print("FAIL  %s" % name)
        if detail:
            print(detail)


def diff(a, b, la, lb):
    return "\n".join("    " + d for d in difflib.unified_diff(a, b, la, lb, lineterm=""))


def run_sessions(tag, sess, mode):
    for i, sql in enumerate(sess):
        if i == 0 and mode == "wal":
            sql = "PRAGMA journal_mode=WAL;\n" + sql
        sql = sql + "\n" + LIST
        f = sessions.flow(sql, fresh=(i == 0))
        s = sessions.sqlite(sql, fresh=(i == 0))
        check("%s [%s] session %d" % (tag, mode, i + 1), f == s, diff(s, f, "sqlite3", "flow-sqlite"))
        # the listing again from a fresh process: nothing but the stored
        # text is left to rebuild it from
        f2 = sessions.flow(LIST)
        s2 = sessions.sqlite(LIST)
        check("%s [%s] session %d after reopen" % (tag, mode, i + 1), f2 == s2,
              diff(s2, f2, "sqlite3", "flow-sqlite"))


def scenario_with_indexes(mode):
    tag = "with-indexes"
    run_sessions(tag, WITH_INDEXES, mode)
    cross = FLOW_DB + ".cross"
    copy_db(FLOW_DB, cross)
    q = LIST + 'SELECT a, b, c FROM "t one" NOT INDEXED;\nSELECT * FROM late NOT INDEXED;\nSELECT * FROM made;\n'
    own = sessions.sqlite(q)
    got = sessions.sqlite(q, db=cross)
    check("%s [%s] sqlite3 reads flow file: schema and rows" % (tag, mode), own == got,
          diff(own, got, "sqlite3 on its own file", "sqlite3 on flow file"))
    rm(cross)
    # the reverse direction is refused until index pages are exchangeable
    copy_db(SQLITE_DB, FLOW_DB)
    errs = sessions.flow_errors("SELECT 1;\n")
    raw = sessions.flow_raw("SELECT 1;\n")
    check("%s [%s] flow refuses a sqlite3 file with indexes" % (tag, mode),
          "unsupported file format" in raw, raw[:300] + str(errs))
    rm(FLOW_DB)
    rm(SQLITE_DB)


def scenario_no_indexes(mode):
    tag = "no-indexes"
    run_sessions(tag, NO_INDEXES, mode)
    q = "PRAGMA integrity_check;\n" + LIST + NO_INDEXES_PROBE
    cross = FLOW_DB + ".cross"
    copy_db(FLOW_DB, cross)
    own = sessions.sqlite(q)
    got = sessions.sqlite(q, db=cross)
    check("%s [%s] sqlite3 reads flow file" % (tag, mode), own == got and "ok" in got,
          diff(own, got, "sqlite3 on its own file", "sqlite3 on flow file"))
    q2 = NO_INDEXES_CONT + LIST + NO_INDEXES_PROBE
    own2 = sessions.sqlite(q2)
    got2 = sessions.sqlite(q2, db=cross)
    check("%s [%s] sqlite3 continues flow file" % (tag, mode), own2 == got2,
          diff(own2, got2, "sqlite3 on its own file", "sqlite3 on flow file"))
    rm(cross)
    # flow opens the file sqlite3 wrote and continues in it
    copy_db(SQLITE_DB, FLOW_DB)
    q3 = LIST + NO_INDEXES_PROBE
    f3 = sessions.flow(q3)
    s3 = sessions.sqlite(q3)
    check("%s [%s] flow reads sqlite3 file" % (tag, mode), f3 == s3,
          diff(s3, f3, "sqlite3", "flow-sqlite on sqlite3 file"))
    q4 = NO_INDEXES_CONT.replace("'e'", "'f'") + LIST + NO_INDEXES_PROBE
    f4 = sessions.flow(q4)
    s4 = sessions.sqlite(q4)
    check("%s [%s] flow continues sqlite3 file" % (tag, mode), f4 == s4,
          diff(s4, f4, "sqlite3", "flow-sqlite on sqlite3 file"))
    rm(FLOW_DB)
    rm(SQLITE_DB)


def scenario_attach():
    aux_f = os.path.join(ROOT, "schema_f_aux.db")
    aux_s = os.path.join(ROOT, "schema_s_aux.db")
    rm(aux_f)
    rm(aux_s)
    body = """CREATE TABLE aux.t(id INTEGER PRIMARY KEY AUTOINCREMENT, v TEXT UNIQUE);
CREATE TABLE IF NOT EXISTS aux.plain(a, b);
CREATE INDEX aux.tv ON t(v);
CREATE VIEW aux.vv AS SELECT id, v FROM t;
CREATE TRIGGER aux.tg AFTER INSERT ON t BEGIN INSERT INTO plain VALUES (new.id, new.v); END;
INSERT INTO aux.t(v) VALUES ('one');
SELECT type, name, tbl_name, sql, typeof(sql) FROM aux.sqlite_schema;
DETACH aux;
ATTACH '%s' AS again;
INSERT INTO again.t(v) VALUES ('two');
INSERT INTO again.t(v) VALUES ('two');
SELECT * FROM again.vv;
SELECT * FROM again.plain;
SELECT type, name, tbl_name, sql, typeof(sql) FROM again.sqlite_schema;
SELECT * FROM again.sqlite_sequence;
"""
    f = sessions.flow(("ATTACH '%s' AS aux;\n" % os.path.basename(aux_f)) + body % os.path.basename(aux_f), fresh=True)
    s = sessions.sqlite(("ATTACH '%s' AS aux;\n" % os.path.basename(aux_s)) + body % os.path.basename(aux_s), fresh=True)
    check("attach: create, detach, attach again", f == s, diff(s, f, "sqlite3", "flow-sqlite"))
    q = LIST + "SELECT * FROM t NOT INDEXED;\nSELECT * FROM plain;\n"
    own = sessions.sqlite(q, db=aux_s)
    got = sessions.sqlite(q, db=aux_f)
    check("attach: sqlite3 reads the attached file flow wrote", own == got,
          diff(own, got, "sqlite3 on its own file", "sqlite3 on flow file"))
    for b in (aux_f, aux_s, FLOW_DB, SQLITE_DB):
        rm(b)


def main(argv):
    difftest.ensure_built()
    for mode in ("delete", "wal"):
        scenario_with_indexes(mode)
        scenario_no_indexes(mode)
    scenario_attach()
    print("----")
    print("schema: %d checks passed, %d failed" % (npass, len(fails)))
    if npass == 0:
        print("FAIL: no checks ran")
        return 1
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
