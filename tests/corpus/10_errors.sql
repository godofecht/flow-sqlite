-- 10_errors.sql — runtime errors, then one parse error at the very end
CREATE TABLE t(a INTEGER, b TEXT NOT NULL, id INTEGER PRIMARY KEY);
INSERT INTO t VALUES (1, 'ok', 1);
SELECT * FROM nope;
SELECT nope FROM t;
CREATE TABLE t(a INTEGER);
INSERT INTO t VALUES (1, 'too many');
INSERT INTO t (a, b) VALUES (2, 'x');
INSERT INTO t VALUES (3, NULL);
INSERT INTO t VALUES (4, 'four', 4);
INSERT INTO t VALUES (5, 'five', 4);
SELECT * FROM t;
SELECT * FORM t;
