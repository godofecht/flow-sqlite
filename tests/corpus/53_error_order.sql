-- Error-order semantics (milestone 22 hardening): an ambiguous column in an
-- INSERT ... SELECT source reports before the destination width check, a
-- duplicated FROM name is ambiguous regardless of matching width, distinct
-- aliases disambiguate, and standalone HAVING (without GROUP BY) resolves
-- columns before its non-aggregate rejection — byte-for-byte vs sqlite3.
CREATE TABLE t1(x INTEGER);
CREATE TABLE t2(x INTEGER, y INTEGER);
CREATE TABLE u(y INTEGER);
INSERT INTO u VALUES (2);
-- ambiguity beats the width mismatch (both apply here)
INSERT INTO t1 SELECT * FROM u, u;
-- ambiguity fires even when the width matches (a width-only check would pass)
INSERT INTO t2 SELECT * FROM u, u;
-- qualified column lists do not change the order
INSERT INTO t1(x) SELECT * FROM u, u;
-- WHERE / ORDER BY after the star: still ambiguous first
INSERT INTO t1 SELECT * FROM u, u WHERE 1;
INSERT INTO t1 SELECT * FROM u, u ORDER BY y;
-- distinct aliases disambiguate a duplicated table: width error, not ambiguous
INSERT INTO t1 SELECT * FROM u AS a, u AS b;
-- a repeated alias is ambiguous again
INSERT INTO t1 SELECT * FROM u AS a, u AS a;
-- the width estimate also sees through FROM subqueries
WITH RECURSIVE c(x) AS (SELECT * FROM (SELECT * FROM u, u) UNION ALL SELECT y FROM c WHERE y < 5) SELECT * FROM c;
-- standalone HAVING resolves the star before the non-aggregate rejection
SELECT * FROM u, u HAVING 1;
-- non-aggregate HAVING rejected at prepare
SELECT 1 HAVING 1;
-- aggregate HAVING over the single implicit group filters the result row
SELECT count(*) FROM u HAVING 1;
SELECT count(*) FROM u HAVING 0;
SELECT sum(y) FROM u HAVING sum(y) > 4;
