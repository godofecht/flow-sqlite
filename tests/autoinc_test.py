#!/usr/bin/env python3
"""autoinc_test.py: AUTOINCREMENT across reopen, rollback and journal modes.

tests/difftest.py runs each corpus script in one process, so it cannot see
whether the sqlite_sequence counter survives a close and reopen. This test
runs each scenario as several sessions against one database file, once in
rollback-journal mode and once in WAL mode, through both flow-sqlite and the
system sqlite3 CLI, and compares the normalized output session by session.

It then swaps the files: sqlite3 opens the database flow wrote (integrity
check, counter rows, rowids, one more insert) and flow opens the database
sqlite3 wrote and continues the sequence. Both must agree with the engine
that wrote the file.

Last, it compares exact error text for the statements sqlite refuses on
sqlite_sequence and for an exhausted counter. difftest folds error wording
into coarse tokens, so the wording is pinned here.

Usage:
  python3 tests/autoinc_test.py          # builds build/repl when stale
"""
import difflib
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import difftest  # noqa: E402
import sessions  # noqa: E402
from sessions import FLOW_DB, SQLITE_DB, rm, copy_db  # noqa: E402

# each scenario: (name, [session sql, ...], probe sql, continue sql)
# probe runs read-only against the finished file; continue inserts once more.
SCENARIOS = [
    ("create-insert-delete-reopen", [
        """CREATE TABLE t(id INTEGER PRIMARY KEY AUTOINCREMENT, v TEXT);
INSERT INTO t(v) VALUES ('a'),('b'),('c');
SELECT * FROM sqlite_sequence;""",
        """SELECT * FROM sqlite_sequence;
DELETE FROM t WHERE id = 3;
INSERT INTO t(v) VALUES ('d');
SELECT * FROM t;""",
        """DELETE FROM t;
SELECT * FROM sqlite_sequence;""",
        """INSERT INTO t(v) VALUES ('e');
SELECT * FROM t;
SELECT * FROM sqlite_sequence;""",
    ], "SELECT id, v FROM t ORDER BY id;", "INSERT INTO t(v) VALUES ('z');"),

    ("rollback-cycles", [
        """CREATE TABLE t(id INTEGER PRIMARY KEY AUTOINCREMENT, v TEXT);
INSERT INTO t(v) VALUES ('a'),('b');
BEGIN;
INSERT INTO t(v) VALUES ('c'),('d');
SELECT * FROM sqlite_sequence;
ROLLBACK;
SELECT * FROM sqlite_sequence;""",
        """SELECT * FROM sqlite_sequence;
BEGIN;
INSERT INTO t(v) VALUES ('e');
SAVEPOINT s;
INSERT INTO t(v) VALUES ('f'),('g');
ROLLBACK TO s;
INSERT INTO t(v) VALUES ('h');
COMMIT;
SELECT * FROM t;
SELECT * FROM sqlite_sequence;""",
        """INSERT INTO t(id, v) VALUES (NULL, 'i'),(1, 'dup');
SELECT * FROM sqlite_sequence;
INSERT OR IGNORE INTO t(id, v) VALUES (1, 'dup'),(NULL, 'j'),(40, 'k'),(2, 'dup');
SELECT * FROM sqlite_sequence;
INSERT OR FAIL INTO t(id, v) VALUES (NULL, 'l'),(1, 'dup'),(NULL, 'm');
SELECT * FROM sqlite_sequence;
INSERT INTO t(id, v) VALUES (NULL, 'n') ON CONFLICT(id) DO NOTHING;
INSERT INTO t(id, v) VALUES (1, 'o') ON CONFLICT(id) DO UPDATE SET v = 'upserted';
SELECT * FROM sqlite_sequence;""",
        """SELECT * FROM t;
INSERT INTO t(v) VALUES ('p');
SELECT max(id) FROM t;
SELECT * FROM sqlite_sequence;""",
    ], "SELECT id, v FROM t ORDER BY id;", "INSERT INTO t(v) VALUES ('z');"),

    ("explicit-rowids-and-direct-writes", [
        """CREATE TABLE t(id INTEGER PRIMARY KEY AUTOINCREMENT, v);
INSERT INTO t VALUES (100, 'high');
INSERT INTO t VALUES (5, 'low');
INSERT INTO t VALUES (-7, 'negative');
INSERT INTO t(v) VALUES ('auto');
SELECT * FROM t;
SELECT * FROM sqlite_sequence;""",
        """SELECT * FROM t;
UPDATE sqlite_sequence SET seq = 5000 WHERE name = 't';""",
        """INSERT INTO t(v) VALUES ('after-direct-write');
SELECT max(id) FROM t;
DELETE FROM sqlite_sequence;""",
        """SELECT count(*) FROM sqlite_sequence;
INSERT INTO t(v) VALUES ('after-seq-delete');
SELECT max(id) FROM t;
SELECT * FROM sqlite_sequence;
INSERT INTO sqlite_sequence VALUES ('ghost', 12);""",
        """SELECT name, seq FROM sqlite_sequence ORDER BY name;
INSERT INTO t VALUES (4611686018427387904, 'big');
INSERT INTO t(v) VALUES ('after-big');
SELECT id FROM t ORDER BY id;""",
    ], "SELECT id, v FROM t ORDER BY id;", "INSERT INTO t(v) VALUES ('z');"),

    ("exhaustion", [
        """CREATE TABLE t(id INTEGER PRIMARY KEY AUTOINCREMENT, v);
INSERT INTO t VALUES (9223372036854775806, 'almost');
INSERT INTO t(v) VALUES ('last');
INSERT INTO t(v) VALUES ('over');
SELECT * FROM sqlite_sequence;""",
        """INSERT INTO t(v) VALUES ('still-over');
SELECT id, v FROM t ORDER BY id;
DELETE FROM t;""",
        """INSERT INTO t(v) VALUES ('empty-but-spent');
SELECT count(*) FROM t;
SELECT * FROM sqlite_sequence;""",
    ], "SELECT count(*) FROM t;", "INSERT INTO t VALUES (3, 'explicit-still-works');"),

    ("drop-vacuum", [
        """CREATE TABLE a(id INTEGER PRIMARY KEY AUTOINCREMENT, v);
CREATE TABLE b(id INTEGER PRIMARY KEY AUTOINCREMENT, v);
INSERT INTO a(v) VALUES (1),(2),(3);
INSERT INTO b(v) VALUES (1);
SELECT name, seq FROM sqlite_sequence ORDER BY name;""",
        """SELECT name, seq FROM sqlite_sequence ORDER BY name;
INSERT INTO a(v) VALUES (4);
DROP TABLE b;
SELECT name, seq FROM sqlite_sequence ORDER BY name;""",
        """DELETE FROM a WHERE id > 1;
VACUUM;
SELECT name, seq FROM sqlite_sequence ORDER BY name;""",
        """INSERT INTO a(v) VALUES (5);
SELECT * FROM a;
CREATE TABLE b(id INTEGER PRIMARY KEY AUTOINCREMENT, v);
INSERT INTO b(v) VALUES ('again');
SELECT * FROM b;
SELECT name, seq FROM sqlite_sequence ORDER BY name;""",
    ], "SELECT id, v FROM a ORDER BY id;", "INSERT INTO a(v) VALUES ('z');"),

    ("rename", [
        """CREATE TABLE a(id INTEGER PRIMARY KEY AUTOINCREMENT, v);
INSERT INTO a(v) VALUES (1),(2),(3);
ALTER TABLE a RENAME TO a2;
SELECT name, seq FROM sqlite_sequence ORDER BY name;""",
        """SELECT name, seq FROM sqlite_sequence ORDER BY name;
INSERT INTO a2(v) VALUES (4);
SELECT * FROM a2;""",
        """ALTER TABLE a2 RENAME TO a3;
DELETE FROM a3;
INSERT INTO a3(v) VALUES (5);
SELECT * FROM a3;
SELECT name, seq FROM sqlite_sequence ORDER BY name;""",
    ], "SELECT id, v FROM a3 ORDER BY id;", "INSERT INTO a3(v) VALUES ('z');"),

    ("plain-rowid-reuse", [
        """CREATE TABLE p(id INTEGER PRIMARY KEY, v);
INSERT INTO p(v) VALUES (1),(2),(3);
DELETE FROM p WHERE id = 3;""",
        """INSERT INTO p(v) VALUES (4);
SELECT * FROM p;
DELETE FROM p;""",
        """INSERT INTO p(v) VALUES (5);
INSERT INTO p VALUES (-9, 6);
SELECT * FROM p;
SELECT count(*) FROM sqlite_master WHERE name = 'sqlite_sequence';""",
    ], "SELECT id, v FROM p ORDER BY id;", "INSERT INTO p(v) VALUES ('z');"),
]

# scenarios whose sqlite3-written file flow cannot load yet, with the reason.
# sqlite3 rewrites a renamed table's CREATE text with a quoted name
# (CREATE TABLE "a2"(...)); loading that text is part of issue #6.
FLOW_CANNOT_LOAD = {
    "rename": "sqlite3 quotes the renamed table in sqlite_schema.sql, issue #6",
}

TAIL = "\nSELECT name, seq FROM sqlite_sequence ORDER BY name;"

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


def has_seq_table(sess):
    return any("AUTOINCREMENT" in s for s in sess)


def run_scenario(name, sess, probe, cont, mode):
    tag = "%s [%s]" % (name, mode)
    tail = TAIL if has_seq_table(sess) else ""
    for i, sql in enumerate(sess):
        if i == 0 and mode == "wal":
            sql = "PRAGMA journal_mode=WAL;\n" + sql
        sql = sql + "\n"
        f = sessions.flow(sql, fresh=(i == 0))
        s = sessions.sqlite(sql, fresh=(i == 0))
        check("%s session %d" % (tag, i + 1), f == s, diff(s, f, "sqlite3", "flow-sqlite"))
    if mode == "wal":
        f = sessions.flow("PRAGMA journal_mode;\n")
        check("%s journal mode persisted" % tag, f[-1:] == ["wal"], str(f))

    # sqlite3 reads the file flow wrote
    q = "PRAGMA integrity_check;\n" + probe + tail + "\n"
    own = sessions.sqlite(q)
    cross_db = FLOW_DB + ".cross"
    copy_db(FLOW_DB, cross_db)
    cross = sessions.sqlite(q, db=cross_db)
    check("%s sqlite3 reads flow file" % tag, own == cross and "ok" in cross,
          diff(own, cross, "sqlite3 on its own file", "sqlite3 on flow file"))
    # sqlite3 continues the sequence in the file flow wrote
    q2 = cont + "\n" + probe + tail + "\n"
    own2 = sessions.sqlite(q2)
    cross2 = sessions.sqlite(q2, db=cross_db)
    check("%s sqlite3 continues flow file" % tag, own2 == cross2,
          diff(own2, cross2, "sqlite3 on its own file", "sqlite3 on flow file"))
    rm(cross_db)

    # flow applies the same continuation to its own file
    f_own = sessions.flow(q2)
    check("%s flow continues its own file" % tag, f_own == own2,
          diff(own2, f_own, "sqlite3", "flow-sqlite"))
    if name in FLOW_CANNOT_LOAD:
        print("SKIP  %s flow reads sqlite3 file (%s)" % (tag, FLOW_CANNOT_LOAD[name]))
        rm(FLOW_DB)
        rm(SQLITE_DB)
        return
    # flow reads the file sqlite3 wrote, then continues the sequence in it
    copy_db(SQLITE_DB, FLOW_DB)
    q4 = probe + tail + "\n"
    f_cross = sessions.flow(q4)
    s_own = sessions.sqlite(q4)
    check("%s flow reads sqlite3 file" % tag, f_cross == s_own,
          diff(s_own, f_cross, "sqlite3", "flow-sqlite on sqlite3 file"))
    q5 = cont.replace("'z'", "'x'").replace("(3,", "(5,") + "\n" + probe + tail + "\n"
    f_cross5 = sessions.flow(q5)
    s_own5 = sessions.sqlite(q5)
    check("%s flow continues sqlite3 file" % tag, f_cross5 == s_own5,
          diff(s_own5, f_cross5, "sqlite3", "flow-sqlite on sqlite3 file"))
    rm(FLOW_DB)
    rm(SQLITE_DB)


# statements sqlite refuses; both engines must report the same text
MESSAGES = """CREATE TABLE t(id INTEGER PRIMARY KEY AUTOINCREMENT, v);
INSERT INTO t(v) VALUES (1);
CREATE INDEX sx ON sqlite_sequence(name);
CREATE UNIQUE INDEX sx2 ON sqlite_master(name);
CREATE TRIGGER strg AFTER INSERT ON sqlite_sequence BEGIN SELECT 1; END;
CREATE TRIGGER strg2 AFTER INSERT ON sqlite_master BEGIN SELECT 1; END;
ALTER TABLE sqlite_sequence RENAME TO foo;
ALTER TABLE sqlite_sequence ADD COLUMN extra;
ALTER TABLE sqlite_sequence RENAME COLUMN seq TO s2;
ALTER TABLE sqlite_sequence DROP COLUMN seq;
ALTER TABLE sqlite_master RENAME TO foo;
ALTER TABLE t RENAME TO sqlite_foo;
DROP TABLE sqlite_sequence;
DROP TABLE sqlite_master;
CREATE TABLE sqlite_sequence(a,b);
CREATE TABLE sqlite_master(a);
CREATE TABLE sqlite_temp_master(a);
ANALYZE;
CREATE INDEX sx3 ON sqlite_stat1(tbl);
ALTER TABLE sqlite_stat1 RENAME TO foo;
CREATE TRIGGER strg3 AFTER INSERT ON sqlite_stat1 BEGIN SELECT 1; END;
UPDATE sqlite_sequence SET seq = 9223372036854775807;
INSERT INTO t(v) VALUES (2);
INSERT INTO t(id, v) VALUES (1, 'dup');
INSERT INTO t(id, v) VALUES ('abc', 'bad');
"""


def run_messages():
    f = sessions.flow_errors(MESSAGES, fresh=True)
    s = sessions.sqlite_errors(MESSAGES, fresh=True)
    check("error text matches sqlite3 (%d messages)" % len(s), f == s and len(s) >= 18,
          diff(s, f, "sqlite3", "flow-sqlite"))
    rm(FLOW_DB)
    rm(SQLITE_DB)


def main(argv):
    difftest.ensure_built()
    only = set(argv)
    for name, sess, probe, cont in SCENARIOS:
        if only and name not in only:
            continue
        for mode in ("delete", "wal"):
            run_scenario(name, sess, probe, cont, mode)
    if not only or "messages" in only:
        run_messages()
    print("----")
    print("autoinc: %d checks passed, %d failed" % (npass, len(fails)))
    if npass == 0:
        print("FAIL: no checks ran")
        return 1
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
