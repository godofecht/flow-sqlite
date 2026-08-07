-- 13_nested_agg.sql — aggregates nested inside larger expressions, and bare
-- columns beside aggregates (previously a documented divergence; SQLite's
-- rules are now implemented, so this is a plain passing test)
CREATE TABLE t(a INTEGER);
INSERT INTO t VALUES (1);
INSERT INTO t VALUES (2);
INSERT INTO t VALUES (3);
SELECT SUM(a) + 1 FROM t;
SELECT COUNT(*) + 1 FROM t;
SELECT SUM(a) * 2, -SUM(a), SUM(a) > 2 FROM t;
SELECT SUM(a) + 1, SUM(a) - 1 FROM t;
SELECT a + SUM(a) FROM t;
SELECT a, SUM(a) FROM t;
SELECT 5 + SUM(a) FROM t;
CREATE TABLE g(k TEXT, a INTEGER);
INSERT INTO g VALUES ('x', 1);
INSERT INTO g VALUES ('x', 2);
INSERT INTO g VALUES ('y', 10);
SELECT k, SUM(a) + 1 FROM g GROUP BY k;
SELECT k, SUM(a) + 1 FROM g GROUP BY k ORDER BY k;
SELECT k, SUM(a) FROM g GROUP BY k HAVING SUM(a) > 5;
