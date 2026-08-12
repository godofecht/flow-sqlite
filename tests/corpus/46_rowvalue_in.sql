-- Row-value IN and row comparisons (milestone 17): (a,b) IN / NOT IN with
-- subqueries and row lists, row = / <> / < / > / <= / >=, NULL 3VL, and the
-- exact SQLite prepare errors for misused rows.
CREATE TABLE a(x INTEGER, y INTEGER);
CREATE TABLE b(p INTEGER, q INTEGER);
INSERT INTO a VALUES (1,10),(2,20),(3,30);
INSERT INTO b VALUES (1,10),(2,99),(4,40);
-- row IN subquery (single column of the probe matches any subquery row)
SELECT * FROM a WHERE (x,y) IN (SELECT p,q FROM b);
-- NOT IN
SELECT * FROM a WHERE (x,y) NOT IN (SELECT p,q FROM b);
-- row IN row list
SELECT * FROM a WHERE (x,y) IN ((1,10),(3,30),(9,9));
-- row = row
SELECT * FROM a WHERE (x,y) = (2,20);
-- constant row probe against a subquery
SELECT * FROM a WHERE (1,10) IN (SELECT p,q FROM b);
-- constant row probe against a row list
SELECT * FROM a WHERE (1,10) IN ((1,10),(2,20));
-- NOT IN row list
SELECT * FROM a WHERE (2,20) NOT IN ((1,10),(3,30));
-- row comparisons (lexicographic)
SELECT * FROM a WHERE (x,y) > (1,5);
SELECT * FROM a WHERE (x,y) < (3,30);
SELECT * FROM a WHERE (x,y) >= (2,20);
SELECT * FROM a WHERE (x,y) <= (1,10);
-- <> is NOT of row equality
SELECT (1,2) <> (1,3), (1,2) <> (1,2), (1,NULL) <> (1,2);
-- NULL 3VL: a NULL probe column or NULL subquery value yields NULL, not FALSE
SELECT * FROM a WHERE (x, NULL) IN (SELECT p,q FROM b);
SELECT (NULL,5) IN ((NULL,5)), (NULL,5) IN ((NULL,6));
SELECT (1,NULL) IN ((1,NULL),(1,2)), (1,2) IN ((1,NULL),(1,2));
SELECT (NULL,NULL) = (NULL,NULL), (1,NULL) = (1,2);
-- row IN through the tree-walking join executor too
SELECT a.x, a.y FROM a, b WHERE (a.x,a.y) IN (SELECT p,q FROM b) ORDER BY a.x, a.y;
-- row comparisons inside CASE and arithmetic guard
SELECT CASE WHEN (x,y) > (1,5) THEN 'big' ELSE 'small' END FROM a ORDER BY x;
-- prepare errors: width mismatches and row misuses (SQLite messages)
SELECT (1,2) IN (1,2);
SELECT 1 IN ((1,2),(3,4));
SELECT (1,2) IN ((1,2,3));
SELECT (1,2) > 5;
SELECT (1,2) IN (SELECT p FROM b);
