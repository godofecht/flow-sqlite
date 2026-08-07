-- transactions: BEGIN / COMMIT / ROLLBACK semantics (rollback journal)
CREATE TABLE t(a INTEGER PRIMARY KEY, b TEXT);
INSERT INTO t VALUES (1, 'one');
INSERT INTO t VALUES (2, 'two');
-- rollback undoes the insert
BEGIN;
INSERT INTO t VALUES (3, 'three');
SELECT COUNT(*) FROM t;
ROLLBACK;
SELECT COUNT(*) FROM t;
-- commit keeps the insert
BEGIN;
INSERT INTO t VALUES (4, 'four');
COMMIT;
SELECT COUNT(*) FROM t;
-- nested BEGIN errors but the outer tx stays open
BEGIN;
BEGIN;
COMMIT;
SELECT COUNT(*) FROM t;
-- COMMIT/ROLLBACK with no open tx are errors
ROLLBACK;
END;
-- a statement error inside a tx rolls back only that statement
BEGIN;
INSERT INTO t VALUES (5, 'five');
INSERT INTO t VALUES (1, 'dup');
INSERT INTO t VALUES (6, 'six');
COMMIT;
SELECT COUNT(*) FROM t;
-- DDL inside a rolled-back transaction disappears
BEGIN;
CREATE TABLE tmp(x INTEGER);
INSERT INTO tmp VALUES (1);
ROLLBACK;
SELECT COUNT(*) FROM tmp;
