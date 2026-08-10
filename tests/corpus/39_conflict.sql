-- 39_conflict.sql — INSERT conflict resolution (milestone 12)
-- OR REPLACE / IGNORE / ABORT / FAIL / ROLLBACK, ON CONFLICT DO NOTHING /
-- DO UPDATE with excluded.* refs and WHERE, multi-row partial-insert
-- semantics, and prepare-time target validation (no such column, and a
-- target that must exactly match a PK or UNIQUE constraint).
CREATE TABLE t(a INTEGER PRIMARY KEY, b TEXT UNIQUE, c INTEGER);
INSERT INTO t VALUES (1, 'one', 10);
INSERT INTO t VALUES (2, 'two', 20);
INSERT OR IGNORE INTO t VALUES (1, 'dup', 99);
INSERT OR REPLACE INTO t VALUES (1, 'repl', 99);
SELECT * FROM t ORDER BY a;
INSERT OR FAIL INTO t VALUES (2, 'fail', 99);
SELECT * FROM t ORDER BY a;
INSERT OR ABORT INTO t VALUES (2, 'abort', 99);
SELECT * FROM t ORDER BY a;
INSERT OR ROLLBACK INTO t VALUES (2, 'roll', 99);
SELECT * FROM t ORDER BY a;
-- multi-row: OR IGNORE skips only the conflicting tuple
INSERT OR IGNORE INTO t VALUES (1, 'x', 1), (5, 'five', 50), (1, 'y', 2);
SELECT * FROM t ORDER BY a;
-- multi-row: OR FAIL keeps prior tuples of the statement
INSERT OR FAIL INTO t VALUES (6, 'six', 60), (1, 'z', 3), (7, 'seven', 70);
SELECT * FROM t ORDER BY a;
-- ON CONFLICT DO NOTHING: with target (PK and UNIQUE column)
INSERT INTO t(a,b,c) VALUES (5, 'five', 99) ON CONFLICT(a) DO NOTHING;
INSERT INTO t(a,b,c) VALUES (5, 'five2', 99) ON CONFLICT(b) DO NOTHING;
INSERT INTO t(a,b,c) VALUES (8, 'eight', 80) ON CONFLICT(a) DO NOTHING;
SELECT * FROM t ORDER BY a;
-- ON CONFLICT DO UPDATE: excluded.* reads the candidate, t.* the existing row
INSERT INTO t(a,b,c) VALUES (1, 'one', 100) ON CONFLICT(a) DO UPDATE SET c = excluded.c;
SELECT * FROM t ORDER BY a;
INSERT INTO t(a,b,c) VALUES (1, 'one', 1000) ON CONFLICT(a) DO UPDATE SET c = excluded.c + t.c WHERE t.c < 200;
SELECT * FROM t ORDER BY a;
INSERT INTO t(a,b,c) VALUES (2, 'two', 200) ON CONFLICT(a) DO UPDATE SET c = excluded.c WHERE t.c > 1000;
SELECT * FROM t ORDER BY a;
-- ON CONFLICT DO UPDATE without a target: fires on any unique conflict
INSERT INTO t(a,b,c) VALUES (3, 'three', 300) ON CONFLICT DO UPDATE SET c = excluded.c;
SELECT * FROM t ORDER BY a;
INSERT INTO t(a,b,c) VALUES (3, 'newb', 301) ON CONFLICT DO UPDATE SET c = excluded.c, b = excluded.b;
SELECT * FROM t ORDER BY a;
-- target validation errors (prepare-time; canonicalized to parse error)
INSERT INTO t(a,b,c) VALUES (9, 'nine', 90) ON CONFLICT (zzz) DO NOTHING;
INSERT INTO t(a,b,c) VALUES (9, 'nine', 90) ON CONFLICT (a,b) DO NOTHING;
INSERT INTO t(a,b,c) VALUES (9, 'nine', 90) ON CONFLICT (b,a) DO NOTHING;
INSERT INTO t(a,b,c) VALUES (9, 'nine', 90) ON CONFLICT (c) DO UPDATE SET c = 1;
SELECT * FROM t ORDER BY a;
-- upsert SET can reference both the candidate and the existing row
CREATE TABLE u(x INTEGER PRIMARY KEY, y TEXT, z INTEGER);
INSERT INTO u VALUES (1, 'a', 5);
INSERT INTO u VALUES (2, 'b', 6);
INSERT INTO u(x,y,z) VALUES (1, 'new-a', 7) ON CONFLICT(x) DO UPDATE SET y = excluded.y || '+' || u.y, z = u.z + excluded.z;
SELECT * FROM u ORDER BY x;
INSERT INTO u(x,y,z) VALUES (3, 'c', 8);
SELECT * FROM u ORDER BY x;
-- OR REPLACE across a multi-row statement with mixed unique/rowid conflicts
CREATE TABLE v(id INTEGER PRIMARY KEY, code TEXT UNIQUE);
INSERT INTO v VALUES (1, 'a'), (2, 'b');
INSERT OR REPLACE INTO v VALUES (1, 'c'), (2, 'd');
SELECT * FROM v ORDER BY id;
