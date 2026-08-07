-- 22_indexes.sql — secondary index b-trees (milestone 3)
-- CREATE/DROP INDEX, unique + non-unique indexes, WHERE equality lookups,
-- DML maintenance, NULL handling, and error paths. Equality lookups here
-- use distinct key values so both engines return rows in the same order.
CREATE TABLE t(a INTEGER, b TEXT, c REAL);
INSERT INTO t VALUES (1, 'one', 1.5);
INSERT INTO t VALUES (2, 'two', 2.5);
INSERT INTO t VALUES (3, 'three', 3.5);
CREATE INDEX ia ON t(a);
SELECT * FROM t WHERE a = 2;
SELECT COUNT(*) FROM t WHERE a = 99;
SELECT a FROM t WHERE a = 1;
CREATE UNIQUE INDEX ub ON t(b);
INSERT INTO t VALUES (4, 'two', 4.5);
SELECT COUNT(*) FROM t;
SELECT * FROM t WHERE b = 'three';
SELECT b FROM t WHERE b = 'one';
UPDATE t SET a = 20 WHERE b = 'two';
SELECT * FROM t WHERE a = 2;
SELECT * FROM t WHERE a = 20;
DELETE FROM t WHERE a = 1;
SELECT COUNT(*) FROM t;
SELECT * FROM t WHERE a = 1;
CREATE INDEX ia2 ON t(a, c);
SELECT * FROM t WHERE a = 3 AND c = 3.5;
SELECT * FROM t WHERE a = 3 AND c = 9.9;
DROP INDEX ia;
SELECT * FROM t WHERE a = 3;
DROP INDEX nope;
CREATE INDEX ibad ON t(nope);
CREATE INDEX idup ON t(a);
CREATE INDEX idup ON t(a);
CREATE TABLE dup(x INTEGER);
INSERT INTO dup VALUES (7);
INSERT INTO dup VALUES (7);
CREATE UNIQUE INDEX ud ON dup(x);
SELECT COUNT(*) FROM dup;
DROP TABLE dup;
CREATE UNIQUE INDEX ud ON t(c);
SELECT COUNT(*) FROM t WHERE c = 3.5;
-- a unique index allows multiple NULLs (SQLite semantics)
CREATE TABLE n(k INTEGER, v TEXT);
CREATE UNIQUE INDEX nv ON n(v);
INSERT INTO n VALUES (1, NULL);
INSERT INTO n VALUES (2, NULL);
INSERT INTO n VALUES (3, 'x');
INSERT INTO n VALUES (4, 'x');
SELECT COUNT(*) FROM n;
SELECT k FROM n WHERE k = 2;
SELECT k FROM n WHERE k = 4;
