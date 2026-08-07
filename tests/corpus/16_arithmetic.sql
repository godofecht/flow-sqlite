-- 16_arithmetic.sql — arithmetic edge cases: division, negatives, int/real mix
CREATE TABLE t(a INTEGER, b REAL);
INSERT INTO t VALUES (7, 2.0);
INSERT INTO t VALUES (6, 3.0);
INSERT INTO t VALUES (5, NULL);
INSERT INTO t VALUES (-4, 2.0);
INSERT INTO t VALUES (10, 4.0);
SELECT a / b FROM t;
SELECT a / 0 FROM t;
SELECT a / 2 FROM t;
SELECT a * b + a FROM t;
SELECT -a, a - 1 FROM t;
SELECT a FROM t WHERE a / 2 = 3;
SELECT 1 / 2, 1.0 / 2, 7 / 2.0 FROM t WHERE a = 7;
SELECT a FROM t ORDER BY a DESC;
SELECT a + 0.5 FROM t ORDER BY a;
