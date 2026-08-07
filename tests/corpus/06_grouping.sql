-- 06_grouping.sql — GROUP BY, HAVING, grouped aggregates and ordering
CREATE TABLE t(item TEXT, qty INTEGER);
INSERT INTO t VALUES ('apple', 3);
INSERT INTO t VALUES ('apple', 5);
INSERT INTO t VALUES ('apple', 4);
INSERT INTO t VALUES ('banana', 2);
INSERT INTO t VALUES ('banana', 6);
INSERT INTO t VALUES ('cherry', 1);
SELECT item, SUM(qty) FROM t GROUP BY item;
SELECT item, COUNT(*) FROM t GROUP BY item ORDER BY item;
SELECT item FROM t GROUP BY item HAVING SUM(qty) > 5;
SELECT item, SUM(qty) FROM t GROUP BY item HAVING COUNT(*) >= 2 ORDER BY SUM(qty) DESC;
SELECT item, AVG(qty) FROM t GROUP BY item ORDER BY item DESC;
SELECT item, MIN(qty), MAX(qty) FROM t GROUP BY item ORDER BY item;
SELECT item FROM t GROUP BY item ORDER BY SUM(qty);
SELECT item, SUM(qty) FROM t WHERE qty >= 3 GROUP BY item HAVING SUM(qty) > 3 ORDER BY item;
