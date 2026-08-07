-- 02_projection.sql — projections, arithmetic, literals, no-FROM selects
CREATE TABLE t(a INTEGER, b TEXT);
INSERT INTO t VALUES (10, 'x');
INSERT INTO t VALUES (20, 'y');
INSERT INTO t VALUES (30, 'z');
SELECT a * 2 FROM t;
SELECT a + 5, b FROM t;
SELECT a - 3, a / 4 FROM t;
SELECT a * a FROM t;
SELECT -a FROM t;
SELECT 1 + 2;
SELECT 5 * 3;
SELECT 7 / 2;
SELECT 10.5 + 1.5;
SELECT 42.0;
SELECT -7 / 2;
SELECT 2 + 3 * 4;
SELECT (2 + 3) * 4;
