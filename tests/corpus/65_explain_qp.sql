-- 65_explain_qp.sql — EXPLAIN QUERY PLAN output must match sqlite3 exactly
-- (the tree rendering: QUERY PLAN header + SCAN/SEARCH + temp b-trees). The
-- statements are chosen so both engines plan identically: no covering
-- indexes on the compound/ORDER/GROUP/DISTINCT arms, no FROM subqueries or
-- CTEs (sqlite flattens or co-routines them; flow materializes), no joins
-- (sqlite builds an automatic covering index), no compound+ORDER BY (sqlite
-- plans a MERGE).
CREATE TABLE t(a INTEGER, b TEXT);
CREATE TABLE u(x INTEGER, y TEXT);
INSERT INTO t VALUES (1,'one'),(2,'two'),(3,'three');
INSERT INTO u VALUES (1,'a'),(2,'b');

-- plain scans
EXPLAIN QUERY PLAN SELECT * FROM t;
EXPLAIN QUERY PLAN SELECT a FROM t WHERE b = 'x';
EXPLAIN QUERY PLAN SELECT * FROM t LIMIT 2;
EXPLAIN QUERY PLAN SELECT 1;

-- temp b-trees (no covering index exists for these keys)
EXPLAIN QUERY PLAN SELECT * FROM t ORDER BY b;
EXPLAIN QUERY PLAN SELECT * FROM t ORDER BY b, a;
EXPLAIN QUERY PLAN SELECT * FROM t ORDER BY b LIMIT 2;
EXPLAIN QUERY PLAN SELECT b, count(*) FROM t GROUP BY b;
EXPLAIN QUERY PLAN SELECT DISTINCT b FROM t;
EXPLAIN QUERY PLAN SELECT b, count(*) FROM t GROUP BY b ORDER BY count(*);
EXPLAIN QUERY PLAN SELECT b, count(*) FROM t GROUP BY b ORDER BY a;

-- compounds (arms select a, which is only covered after the index below)
EXPLAIN QUERY PLAN SELECT a FROM t UNION ALL SELECT x FROM u;
EXPLAIN QUERY PLAN SELECT a FROM t UNION SELECT x FROM u;
EXPLAIN QUERY PLAN SELECT a FROM t INTERSECT SELECT x FROM u;
EXPLAIN QUERY PLAN SELECT a FROM t EXCEPT SELECT x FROM u;
EXPLAIN QUERY PLAN SELECT 1 UNION ALL SELECT 2;

-- DML plans
EXPLAIN QUERY PLAN UPDATE t SET b = 'z' WHERE a = 1;
EXPLAIN QUERY PLAN UPDATE t SET b = 'z';
EXPLAIN QUERY PLAN DELETE FROM t WHERE a = 2;
EXPLAIN QUERY PLAN DELETE FROM t;
EXPLAIN QUERY PLAN INSERT INTO t VALUES (1, 'q');
EXPLAIN QUERY PLAN INSERT INTO t SELECT x, y FROM u;

-- DDL: accepted, no plan rows
EXPLAIN QUERY PLAN CREATE TABLE w(a INTEGER);

-- index lookup (non-covering: SELECT * / b need the table row, so both
-- engines report USING INDEX, not COVERING)
CREATE INDEX t_a ON t(a);
EXPLAIN QUERY PLAN SELECT * FROM t WHERE a = 2;
EXPLAIN QUERY PLAN SELECT b FROM t WHERE a = 2;

-- errors behave the same on both engines
EXPLAIN QUERY PLAN SELECT * FROM nosuch;
EXPLAIN;
EXPLAIN QUERY PLAN;
