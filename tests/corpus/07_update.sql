-- 07_update.sql — UPDATE with WHERE, expression SETs, multi-assignment
CREATE TABLE t(a INTEGER, b TEXT, c INTEGER);
INSERT INTO t VALUES (1, 'one', 10);
INSERT INTO t VALUES (2, 'two', 20);
INSERT INTO t VALUES (3, 'three', 30);
SELECT * FROM t;
UPDATE t SET b = 'UPD' WHERE a = 1;
SELECT * FROM t;
UPDATE t SET c = c + 5;
SELECT * FROM t;
UPDATE t SET b = 'x', c = 0 WHERE a >= 2;
SELECT * FROM t;
UPDATE t SET c = 99 WHERE a = 1;
SELECT * FROM t;
UPDATE t SET c = c * 2 WHERE b = 'UPD';
SELECT * FROM t;
