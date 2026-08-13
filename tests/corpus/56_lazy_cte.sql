-- Lazy CTE materialization: an unused CTE never runs, so an invalid body
-- (missing table, width mismatch, even a circular self-reference) does not
-- error — only CTEs actually referenced by the statement (directly or
-- transitively through another used CTE) are materialized. Matches sqlite3.
CREATE TABLE t(x INTEGER);
INSERT INTO t VALUES (1);
INSERT INTO t VALUES (2);
-- unused CTE with an invalid body: no error, returns 1
WITH unused AS (SELECT * FROM nope) SELECT 1;
-- unused circular self-reference: still no error
WITH c AS (SELECT 1 UNION ALL SELECT 2 FROM c) SELECT 5;
-- unused explicit column list that mismatches the body width: no error
WITH c(a,b) AS (SELECT 1) SELECT 5;
-- a chain of unused CTEs (b references a, but b is unused): no error
WITH a AS (SELECT * FROM nope), b AS (SELECT * FROM a) SELECT 1;
-- the same chain, now b is used: a becomes needed transitively and errors
WITH a AS (SELECT * FROM nope), b AS (SELECT * FROM a) SELECT * FROM b;
-- a CTE referenced only in an ORDER BY subquery is used and errors
WITH c AS (SELECT * FROM nope) SELECT 2 ORDER BY (SELECT count(*) FROM c);
-- a CTE referenced inside a FROM subquery is used and errors
WITH c AS (SELECT * FROM nope) SELECT * FROM (SELECT * FROM c);
-- a used CTE with a non-last-arm self-reference is a circular reference
WITH c AS (SELECT * FROM c UNION ALL SELECT 2) SELECT * FROM c;
-- a CTE referenced in a scalar projection subquery is used and errors
WITH c AS (SELECT * FROM nope) SELECT (SELECT count(*) FROM c);
-- a valid used CTE still materializes and returns its rows
WITH used AS (SELECT 7) SELECT * FROM used;
-- a used CTE with an invalid body errors
WITH used AS (SELECT * FROM nope) SELECT * FROM used;
-- recursive CTEs still run through the lazy gate
WITH RECURSIVE r AS (SELECT 1 AS x UNION ALL SELECT x+1 FROM r WHERE x < 5) SELECT * FROM r;
-- WITH before DML: an unused CTE does not error, a used one does
WITH u AS (SELECT * FROM nope) SELECT * FROM t;
WITH u AS (SELECT * FROM nope) INSERT INTO t VALUES (9);
WITH u AS (SELECT * FROM nope) UPDATE t SET x = x + 1 WHERE 1;
WITH u AS (SELECT * FROM nope) DELETE FROM t WHERE x > 1;
WITH u AS (SELECT * FROM nope) INSERT INTO t SELECT * FROM u;
-- a CTE referenced in a DML SET / WHERE subquery IS used and errors
CREATE TABLE u(x INTEGER, v INTEGER);
INSERT INTO u VALUES (1, 10);
WITH c AS (SELECT * FROM nope) UPDATE u SET v = (SELECT v FROM c);
WITH c AS (SELECT * FROM nope) DELETE FROM u WHERE x = (SELECT v FROM c);
-- a valid CTE referenced in a DML subquery materializes and works
WITH c AS (SELECT 5 AS v) UPDATE u SET v = (SELECT v FROM c);
SELECT v FROM u;
