-- 31_ctes.sql — WITH common table expressions (milestone 7)
CREATE TABLE a(x INTEGER, y TEXT);
INSERT INTO a VALUES (1, 'one');
INSERT INTO a VALUES (2, 'two');
INSERT INTO a VALUES (3, 'three');
INSERT INTO a VALUES (NULL, 'none');
CREATE TABLE b(z INTEGER);
INSERT INTO b VALUES (2);
INSERT INTO b VALUES (3);
INSERT INTO b VALUES (5);
-- simple CTE
WITH big AS (SELECT * FROM a) SELECT COUNT(*) FROM big;
WITH hi AS (SELECT x FROM a WHERE x >= 2) SELECT COUNT(*) FROM hi;
WITH hi AS (SELECT x FROM a WHERE x >= 2) SELECT SUM(x) FROM hi;
WITH hi AS (SELECT x FROM a WHERE x >= 2) SELECT MAX(x) FROM hi;
WITH hi AS (SELECT x FROM a WHERE x >= 2) SELECT x FROM hi ORDER BY x;
-- multiple CTEs in one WITH
WITH lo AS (SELECT x FROM a WHERE x < 2), hi AS (SELECT x FROM a WHERE x >= 2) SELECT COUNT(*) FROM lo, hi;
WITH lo AS (SELECT x FROM a WHERE x IS NOT NULL) SELECT COUNT(*) FROM lo WHERE x IN (SELECT z FROM b);
-- chained CTEs (later bodies reference earlier tables)
WITH lo AS (SELECT x FROM a WHERE x IS NOT NULL), hi AS (SELECT x FROM lo WHERE x >= 2) SELECT COUNT(*) FROM hi;
WITH lo AS (SELECT x FROM a WHERE x IS NOT NULL), hi AS (SELECT x FROM lo WHERE x >= 2) SELECT SUM(x) FROM hi;
-- CTE body referencing a real table + aggregate
WITH cnt AS (SELECT COUNT(*) AS n FROM a) SELECT n FROM cnt;
WITH cnt AS (SELECT COUNT(*) AS n FROM a) SELECT n + 1 FROM cnt;
-- CTE with a join body
WITH j AS (SELECT a.x FROM a, b WHERE a.x = b.z) SELECT COUNT(*) FROM j;
WITH j AS (SELECT a.x FROM a, b WHERE a.x = b.z) SELECT SUM(x) FROM j;
-- CTE used twice
WITH sq AS (SELECT x FROM a WHERE x IS NOT NULL) SELECT (SELECT COUNT(*) FROM sq) + (SELECT SUM(x) FROM sq);
-- CTE shadowing a real table name
CREATE TABLE tmp(x INTEGER);
INSERT INTO tmp VALUES (100);
WITH tmp AS (SELECT x FROM a WHERE x IS NOT NULL) SELECT COUNT(*) FROM tmp;
SELECT x FROM tmp;
-- CTE + FROM subquery together
WITH hi AS (SELECT x FROM a WHERE x >= 2) SELECT COUNT(*) FROM (SELECT x FROM hi) AS q;
-- CTE + DISTINCT / GROUP BY
WITH d AS (SELECT y FROM a WHERE y IS NOT NULL) SELECT COUNT(DISTINCT y) FROM d;
WITH g AS (SELECT x FROM a WHERE x IS NOT NULL) SELECT COUNT(*) FROM g GROUP BY x % 2 ORDER BY x % 2;
-- no-FROM CTE
WITH c AS (SELECT 42 AS n) SELECT n FROM c;
WITH c AS (SELECT 1 AS n) SELECT n + 1 FROM c;
-- CTE with WHERE on the outer query
WITH hi AS (SELECT x FROM a) SELECT COUNT(*) FROM hi WHERE x IN (SELECT z FROM b);
-- CTE column used in an expression
WITH hi AS (SELECT x FROM a WHERE x IS NOT NULL) SELECT SUM(x * 2) FROM hi;
