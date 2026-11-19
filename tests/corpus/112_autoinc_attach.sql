-- 112_autoinc_attach.sql (issue #4): every schema keeps its own
-- sqlite_sequence. main, temp and an attached database each hold a table
-- named t with its own counter; RENAME, DELETE, direct writes, ROLLBACK of a
-- transaction spanning all three, DROP and VACUUM act on the right one.
ATTACH DATABASE 'a112_aux.db' AS aux;
CREATE TABLE aux.t(id INTEGER PRIMARY KEY AUTOINCREMENT, v);
CREATE TABLE t(id INTEGER PRIMARY KEY AUTOINCREMENT, v);
CREATE TEMP TABLE t(id INTEGER PRIMARY KEY AUTOINCREMENT, v);
INSERT INTO aux.t(v) VALUES ('a1'),('a2'),('a3');
INSERT INTO main.t(v) VALUES ('m1');
INSERT INTO temp.t(v) VALUES ('t1'),('t2');
INSERT INTO t(v) VALUES ('unq');
SELECT 'main', * FROM main.sqlite_sequence;
SELECT 'aux', * FROM aux.sqlite_sequence;
SELECT 'temp', * FROM temp.sqlite_sequence;
SELECT name FROM aux.sqlite_master ORDER BY name;
SELECT name FROM temp.sqlite_master ORDER BY name;
DELETE FROM aux.t;
INSERT INTO aux.t(v) VALUES ('a4');
SELECT * FROM aux.t;
UPDATE aux.sqlite_sequence SET seq = 40;
INSERT INTO aux.t(v) VALUES ('a5');
SELECT * FROM aux.t;
ALTER TABLE aux.t RENAME TO t9;
SELECT 'aux', * FROM aux.sqlite_sequence;
SELECT 'main', * FROM main.sqlite_sequence;
ALTER TABLE temp.t RENAME TO tt9;
SELECT 'temp', * FROM temp.sqlite_sequence;
INSERT INTO tt9(v) VALUES ('t3');
SELECT * FROM tt9;
BEGIN;
INSERT INTO aux.t9(v) VALUES ('a6');
INSERT INTO tt9(v) VALUES ('t4');
INSERT INTO main.t(v) VALUES ('m2');
ROLLBACK;
SELECT 'aux', * FROM aux.sqlite_sequence;
SELECT 'temp', * FROM temp.sqlite_sequence;
SELECT 'main', * FROM main.sqlite_sequence;
DROP TABLE aux.t9;
DROP TABLE tt9;
SELECT 'aux', count(*) FROM aux.sqlite_sequence;
SELECT 'temp', count(*) FROM temp.sqlite_sequence;
VACUUM;
SELECT 'main', * FROM main.sqlite_sequence;
INSERT INTO main.t(v) VALUES ('m3');
SELECT * FROM main.t;
