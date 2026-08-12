-- Window functions (milestone 18): OVER clauses, frames, ranking functions,
-- LAG/LEAD, PARTITION BY, NULL ordering, GROUP BY interaction, subqueries,
-- and error messages — compared byte-for-byte with sqlite3.
CREATE TABLE t(x INTEGER, v INTEGER);
INSERT INTO t VALUES (1,10),(2,20),(3,30),(1,40);
-- running sums: default frame (RANGE, current row peer group)
SELECT x, v, sum(v) OVER (ORDER BY v) FROM t ORDER BY v, x;
-- explicit ROWS frame
SELECT x, v, sum(v) OVER (ORDER BY x ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) FROM t ORDER BY x;
SELECT x, v, sum(v) OVER (ORDER BY x ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING) FROM t ORDER BY x;
SELECT x, v, sum(v) OVER (ORDER BY x ROWS UNBOUNDED PRECEDING) FROM t ORDER BY x;
SELECT x, v, sum(v) OVER (ORDER BY x ROWS BETWEEN CURRENT ROW AND UNBOUNDED FOLLOWING) FROM t ORDER BY x;
-- PARTITION BY + ORDER BY
SELECT x, v, sum(v) OVER (PARTITION BY x ORDER BY v) FROM t ORDER BY x, v;
SELECT x, v, count(*) OVER (PARTITION BY x) FROM t ORDER BY x, v;
-- RANGE with value offsets
SELECT x, v, sum(v) OVER (ORDER BY v RANGE BETWEEN 5 PRECEDING AND 5 FOLLOWING) FROM t ORDER BY v;
-- ranking functions
SELECT x, v, row_number() OVER (ORDER BY v) FROM t ORDER BY v, x;
SELECT x, v, rank() OVER (ORDER BY v) FROM t ORDER BY v, x;
SELECT x, v, dense_rank() OVER (ORDER BY v) FROM t ORDER BY v, x;
SELECT x, v, ntile(2) OVER (ORDER BY v) FROM t ORDER BY v, x;
SELECT x, v, cume_dist() OVER (ORDER BY v) FROM t ORDER BY v, x;
SELECT x, v, percent_rank() OVER (ORDER BY v) FROM t ORDER BY v, x;
-- value functions
SELECT x, v, lag(v) OVER (ORDER BY x), lead(v) OVER (ORDER BY x) FROM t ORDER BY x;
SELECT x, v, lag(v, 2, -1) OVER (ORDER BY x), lead(v, 1, 99) OVER (ORDER BY x) FROM t ORDER BY x;
SELECT x, v, first_value(v) OVER (PARTITION BY x ORDER BY v) FROM t ORDER BY x, v;
SELECT x, v, last_value(v) OVER (PARTITION BY x ORDER BY v ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) FROM t ORDER BY x, v;
SELECT x, v, nth_value(v, 2) OVER (PARTITION BY x ORDER BY v) FROM t ORDER BY x, v;
-- window functions inside expressions
SELECT x, v, v - lag(v) OVER (ORDER BY x) AS delta FROM t ORDER BY x;
SELECT x, v, sum(v) OVER () + 100 FROM t ORDER BY x;
-- NULL ordering (defaults: NULLS FIRST ASC, NULLS LAST DESC; explicit overrides)
CREATE TABLE n(x INTEGER, v INTEGER);
INSERT INTO n VALUES (1,NULL),(2,5),(3,NULL),(4,15);
SELECT x, v, sum(v) OVER (ORDER BY v) FROM n ORDER BY x;
SELECT x, v, sum(v) OVER (ORDER BY v DESC) FROM n ORDER BY x;
SELECT x, v, sum(v) OVER (ORDER BY v NULLS LAST) FROM n ORDER BY x;
SELECT x, v, row_number() OVER (ORDER BY v DESC NULLS FIRST) FROM n ORDER BY x;
-- GROUP BY + window function over the grouped result
CREATE TABLE g(g INTEGER, v INTEGER);
INSERT INTO g VALUES (1,10),(1,20),(2,30),(2,40),(2,50);
SELECT g, sum(v) OVER (ORDER BY g) FROM g GROUP BY g ORDER BY g;
-- window over a filtered set
SELECT v, row_number() OVER (ORDER BY v) FROM g WHERE v > 20 ORDER BY v;
-- window functions inside a FROM subquery
SELECT g, v FROM (SELECT g, v, row_number() OVER (PARTITION BY g ORDER BY v) rn FROM g) WHERE rn = 1 ORDER BY g;
-- multiple window functions in one SELECT
SELECT x, v, sum(v) OVER (ORDER BY x), max(v) OVER (ORDER BY x ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING) FROM t ORDER BY x;
-- bare aliases on window expressions
SELECT v, sum(v) OVER (ORDER BY x) AS s FROM t ORDER BY x;
-- errors: window functions without OVER, wrong arity, DISTINCT
SELECT row_number() FROM t;
SELECT lag() OVER (ORDER BY x) FROM t;
SELECT sum(DISTINCT v) OVER (ORDER BY x) FROM t;
