-- 108_autoinc_statement.sql (issue #4): the AUTOINCREMENT counter follows
-- sqlite's per-statement register. It is read from sqlite_sequence when the
-- statement starts, advanced per row before the conflict checks, and written
-- back once when the statement completes. Rows skipped by OR IGNORE,
-- DO NOTHING and DO UPDATE consume a rowid; a failed statement writes
-- nothing (OR FAIL keeps its rows but not the counter); ROLLBACK and
-- ROLLBACK TO restore the counter; RENAME carries the counter row; the
-- largest rowid ends the sequence with "database or disk is full".
CREATE TABLE t(id INTEGER PRIMARY KEY AUTOINCREMENT, v TEXT UNIQUE);
INSERT INTO t(v) VALUES ('a'),('b'),('c');
SELECT * FROM sqlite_sequence;
BEGIN;
INSERT INTO t(v) VALUES ('d');
INSERT INTO t(v) VALUES ('e');
SELECT * FROM sqlite_sequence;
ROLLBACK;
SELECT * FROM sqlite_sequence;
INSERT INTO t(v) VALUES ('f');
SELECT * FROM t;
INSERT INTO t(v) VALUES ('a');
SELECT * FROM sqlite_sequence;
INSERT INTO t(v) VALUES ('g');
SELECT * FROM t;
INSERT INTO t(v) VALUES ('h'),('i'),('a');
SELECT * FROM sqlite_sequence;
INSERT INTO t(v) VALUES ('j');
SELECT * FROM t;
INSERT OR IGNORE INTO t(v) VALUES ('a');
SELECT * FROM sqlite_sequence;
INSERT OR REPLACE INTO t(v) VALUES ('a');
SELECT * FROM t;
SELECT * FROM sqlite_sequence;
INSERT OR REPLACE INTO t(id, v) VALUES (2, 'zz');
SELECT * FROM sqlite_sequence;
INSERT INTO t(v) VALUES ('a') ON CONFLICT(v) DO UPDATE SET v = 'a2';
SELECT * FROM t;
SELECT * FROM sqlite_sequence;
INSERT INTO t(v) VALUES ('k') ON CONFLICT(v) DO NOTHING;
INSERT INTO t(v) VALUES ('k') ON CONFLICT(v) DO NOTHING;
SELECT * FROM sqlite_sequence;
INSERT INTO t(v) VALUES ('l');
SELECT * FROM t;
SAVEPOINT s1;
INSERT INTO t(v) VALUES ('m');
INSERT INTO t(id, v) VALUES (1000, 'n');
SELECT * FROM sqlite_sequence;
ROLLBACK TO s1;
SELECT * FROM sqlite_sequence;
RELEASE s1;
INSERT INTO t(v) VALUES ('o');
SELECT * FROM t ORDER BY id;
UPDATE t SET id = 5000 WHERE v = 'o';
SELECT * FROM sqlite_sequence;
INSERT INTO t(v) VALUES ('p');
SELECT * FROM t ORDER BY id;
SELECT * FROM sqlite_sequence;
ALTER TABLE t RENAME TO t2;
SELECT * FROM sqlite_sequence;
INSERT INTO t2(v) VALUES ('q');
SELECT max(id) FROM t2;
SELECT * FROM sqlite_sequence;
VACUUM;
SELECT * FROM sqlite_sequence;
INSERT INTO t2(v) VALUES ('r');
SELECT max(id) FROM t2;
DELETE FROM t2;
SELECT * FROM sqlite_sequence;
INSERT INTO t2(v) VALUES ('s');
SELECT * FROM t2;
CREATE TABLE big(id INTEGER PRIMARY KEY AUTOINCREMENT, v);
INSERT INTO big VALUES (9223372036854775807, 'max');
SELECT * FROM sqlite_sequence ORDER BY name;
INSERT INTO big(v) VALUES ('over');
SELECT * FROM big;
CREATE TABLE plain(id INTEGER PRIMARY KEY, v);
INSERT INTO plain VALUES (9223372036854775807, 'max');
INSERT INTO plain(v) VALUES ('rand');
SELECT count(*) FROM plain;
CREATE TABLE b2(id INTEGER PRIMARY KEY AUTOINCREMENT, v);
INSERT INTO b2(v) VALUES ('x');
UPDATE sqlite_sequence SET seq = 9223372036854775807 WHERE name = 'b2';
INSERT INTO b2(v) VALUES ('y');
SELECT * FROM b2;
UPDATE sqlite_sequence SET seq = 9223372036854775806 WHERE name = 'b2';
INSERT INTO b2(v) VALUES ('y');
INSERT INTO b2(v) VALUES ('z');
SELECT * FROM b2;
SELECT * FROM sqlite_sequence ORDER BY name;
