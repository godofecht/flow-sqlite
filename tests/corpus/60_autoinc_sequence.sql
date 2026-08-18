-- 60_autoinc_sequence.sql — AUTOINCREMENT counters via the sqlite_sequence
-- table, diff-verified against sqlite3: monotonic (never-reused) rowids,
-- seq = max(seq, explicit rowid), direct writes to sqlite_sequence take
-- effect, DROP TABLE removes the counter row, and the counter survives
-- deletes and reloads.
CREATE TABLE t(x INTEGER PRIMARY KEY AUTOINCREMENT, v TEXT);
SELECT name FROM sqlite_master WHERE type='table' ORDER BY name;
SELECT sql FROM sqlite_master WHERE name='sqlite_sequence';
SELECT COUNT(*) FROM sqlite_sequence;
INSERT INTO t(v) VALUES ('a');
INSERT INTO t(v) VALUES ('b');
SELECT * FROM sqlite_sequence;
DELETE FROM t;
INSERT INTO t(v) VALUES ('c');
SELECT rowid FROM t;
SELECT seq FROM sqlite_sequence;
INSERT INTO t(rowid, v) VALUES (100, 'd');
SELECT seq FROM sqlite_sequence;
INSERT INTO t(v) VALUES ('e');
SELECT rowid FROM t;
UPDATE sqlite_sequence SET seq = 500 WHERE name='t';
INSERT INTO t DEFAULT VALUES;
SELECT rowid FROM t;
INSERT INTO t(rowid) VALUES (0);
INSERT INTO t(rowid) VALUES (-5);
SELECT seq FROM sqlite_sequence;
SELECT rowid FROM t ORDER BY rowid;
INSERT INTO sqlite_sequence(name, seq) VALUES ('z', '99');
SELECT name, seq, typeof(seq) FROM sqlite_sequence ORDER BY name;
INSERT INTO t DEFAULT VALUES;
SELECT rowid FROM t WHERE v IS NULL;
DELETE FROM sqlite_sequence WHERE name='t';
INSERT INTO t DEFAULT VALUES;
SELECT rowid FROM t WHERE v IS NULL;
SELECT name, seq FROM sqlite_sequence ORDER BY name;
DROP TABLE t;
SELECT COUNT(*) FROM sqlite_sequence;
CREATE TABLE u(x INTEGER PRIMARY KEY AUTOINCREMENT);
INSERT INTO u DEFAULT VALUES;
INSERT INTO u DEFAULT VALUES;
SELECT * FROM sqlite_sequence;
CREATE TABLE sqlite_foo(y);
DROP TABLE sqlite_sequence;
CREATE TEMP TABLE tt(x INTEGER PRIMARY KEY AUTOINCREMENT);
INSERT INTO tt DEFAULT VALUES;
INSERT INTO tt DEFAULT VALUES;
SELECT * FROM temp.sqlite_sequence;
