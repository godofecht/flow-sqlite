-- Recursive CTEs (milestone 21): WITH [RECURSIVE] name [(col,...)] AS (seed
-- compound) with a self-referencing last arm, delta iteration, UNION vs
-- UNION ALL dedup, transitive closure, text recursion, and the sqlite error
-- cases — byte-for-byte vs sqlite3.
CREATE TABLE edges(src INTEGER, dst INTEGER);
INSERT INTO edges VALUES (1,2),(2,3),(3,4),(2,5),(5,6),(6,7),(7,5);
-- transitive closure (recursive term joins the CTE)
WITH RECURSIVE reach(x) AS (SELECT 1 UNION SELECT dst FROM edges JOIN reach ON edges.src = reach.x) SELECT * FROM reach ORDER BY x;
-- plain counting with UNION ALL
WITH RECURSIVE cnt(x) AS (SELECT 1 UNION ALL SELECT x+1 FROM cnt WHERE x<5) SELECT * FROM cnt;
-- UNION (dedup) counting
WITH RECURSIVE c(x) AS (SELECT 1 UNION SELECT x+1 FROM c WHERE x<4) SELECT * FROM c ORDER BY x;
-- doubling
WITH RECURSIVE c(x) AS (SELECT 2 UNION ALL SELECT x*2 FROM c WHERE x<100) SELECT * FROM c;
-- fibonacci pair
WITH RECURSIVE fib(a,b) AS (SELECT 0,1 UNION ALL SELECT b, a+b FROM fib WHERE b<50) SELECT * FROM fib;
-- aggregates over the recursive result
WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT x+1 FROM c WHERE x<5) SELECT count(*), sum(x), min(x), max(x) FROM c;
-- outer WHERE filters the recursive result
WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT x+1 FROM c WHERE x<10) SELECT x FROM c WHERE x % 2 = 0;
-- text recursion (string concatenation)
WITH RECURSIVE c(x) AS (SELECT 'a' UNION ALL SELECT x || 'b' FROM c WHERE length(x) < 4) SELECT * FROM c;
-- multi-CTE: the second CTE reads the first (materialize order)
WITH c(x) AS (SELECT 1), d(y) AS (SELECT x+10 FROM c) SELECT * FROM d;
-- seed compound of three arms (SELECT 1 UNION SELECT 2 is the seed)
WITH RECURSIVE c(x) AS (SELECT 1 UNION SELECT 2 UNION ALL SELECT x+1 FROM c WHERE x<6) SELECT * FROM c ORDER BY x;
-- descending countdown
WITH RECURSIVE c(x) AS (SELECT 5 UNION ALL SELECT x-1 FROM c WHERE x>0) SELECT count(*) FROM c;
-- explicit column list renamed, non-recursive
WITH c(a,b) AS (SELECT 1,2) SELECT a+b FROM c;
-- explicit column list + recursion
WITH RECURSIVE c(a) AS (SELECT 1 UNION ALL SELECT a+1 FROM c WHERE a<4) SELECT * FROM c;
-- unnamed CTE columns take the seed's output names
WITH c AS (SELECT 1, 2) SELECT * FROM c;
-- recursive CTE inside a subquery FROM
SELECT * FROM (WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT x+1 FROM c WHERE x<3) SELECT * FROM c) q;
-- recursion on a real table (self-reference through a join)
WITH RECURSIVE c(x) AS (SELECT 1 UNION SELECT dst FROM edges, c WHERE edges.src = c.x AND edges.dst > 2) SELECT * FROM c ORDER BY x;
-- error: self-reference in the seed arm
WITH RECURSIVE c(x) AS (SELECT x FROM c) SELECT * FROM c;
-- error: aggregate in the recursive term
WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT sum(x) FROM c) SELECT * FROM c;
-- error: recursive term width mismatch
WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT x, x+1 FROM c WHERE x<3) SELECT * FROM c;
-- error: explicit column list width mismatch
WITH c(a) AS (SELECT 1, 2) SELECT * FROM c;
-- error: self-reference in a middle arm
WITH RECURSIVE c(x) AS (SELECT 1 UNION SELECT x FROM c UNION ALL SELECT x+1 FROM c WHERE x<3) SELECT * FROM c;
