-- 01_basic.sql — create, insert, select * roundtrip across all storage classes
CREATE TABLE t(a INTEGER, b TEXT, c REAL);
INSERT INTO t VALUES (1, 'one', 1.5);
INSERT INTO t VALUES (2, 'two', 2.5);
INSERT INTO t VALUES (3, 'three', 3.25);
SELECT * FROM t;
SELECT a FROM t;
SELECT b FROM t;
SELECT c FROM t;
INSERT INTO t VALUES (4, 'it''s', 4.0);
SELECT b FROM t WHERE a = 4;
