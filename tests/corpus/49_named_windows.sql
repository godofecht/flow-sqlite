-- Named windows + FILTER (milestone 19): the WINDOW clause, OVER <name> and
-- OVER (<name> [clauses]) references, base/override merge rules, and
-- FILTER (WHERE expr) on plain and window aggregates — byte-for-byte vs sqlite3.
CREATE TABLE t(x INTEGER, v INTEGER);
INSERT INTO t VALUES (1,10),(2,20),(3,30),(1,40);
-- basic named-window references
SELECT x, v, sum(v) OVER w FROM t WINDOW w AS (ORDER BY v) ORDER BY v, x;
SELECT x, v, row_number() OVER w FROM t WINDOW w AS (PARTITION BY x ORDER BY v) ORDER BY x, v;
SELECT x, v, sum(v) OVER w FROM t WINDOW w AS (PARTITION BY x) ORDER BY x, v;
-- parenthesized reference, empty definition
SELECT x, v, sum(v) OVER (w) FROM t WINDOW w AS (PARTITION BY x ORDER BY v) ORDER BY x, v;
SELECT x, v, sum(v) OVER w FROM t WINDOW w AS () ORDER BY x, v;
-- several definitions, reuse, multiple functions
SELECT x, v, sum(v) OVER w1, max(v) OVER w2 FROM t WINDOW w1 AS (PARTITION BY x), w2 AS (ORDER BY v) ORDER BY x, v;
SELECT x, v, sum(v) OVER w, count(*) OVER w FROM t WINDOW w AS (PARTITION BY x) ORDER BY x, v;
-- OVER (<name> extra clause): ORDER BY and frames may be added when the base lacks them
SELECT sum(v) OVER (w ORDER BY v) FROM t WINDOW w AS (PARTITION BY x) ORDER BY v;
SELECT sum(v) OVER (w ROWS BETWEEN 1 PRECEDING AND CURRENT ROW) FROM t WINDOW w AS (PARTITION BY x ORDER BY v) ORDER BY v;
SELECT sum(v) OVER (w RANGE BETWEEN 1 PRECEDING AND 1 FOLLOWING) FROM t WINDOW w AS (ORDER BY v) ORDER BY v;
-- a named window with a frame, referenced bare
SELECT x, v, sum(v) OVER w FROM t WINDOW w AS (ORDER BY v ROWS BETWEEN 1 PRECEDING AND CURRENT ROW) ORDER BY x, v;
-- FILTER (WHERE expr) on window aggregates
SELECT x, v, sum(v) FILTER (WHERE x = 1) OVER (PARTITION BY x) FROM t ORDER BY x, v;
SELECT x, v, sum(v) FILTER (WHERE v > 10) OVER (ORDER BY v ROWS BETWEEN 1 PRECEDING AND CURRENT ROW) FROM t ORDER BY v;
SELECT x, v, count(*) FILTER (WHERE v > 20) OVER (PARTITION BY x) FROM t ORDER BY x, v;
SELECT x, v, sum(v) FILTER (WHERE x = 1) OVER w FROM t WINDOW w AS (PARTITION BY x) ORDER BY x, v;
-- FILTER on plain aggregates (no OVER)
SELECT sum(v) FILTER (WHERE x = 1) FROM t;
SELECT count(*) FILTER (WHERE v > 10) FROM t;
SELECT sum(v) FILTER (WHERE x = 1), avg(v) FILTER (WHERE x = 2) FROM t;
-- FILTER inside expressions and with GROUP BY
SELECT coalesce(sum(v) FILTER (WHERE x = 1), -1) FROM t;
SELECT x, sum(v) FILTER (WHERE v > 15), count(v) FILTER (WHERE v < 25) FROM t GROUP BY x ORDER BY x;
SELECT max(v) FILTER (WHERE x = 1) + min(v) FILTER (WHERE x = 2) FROM t;
-- FILTER + DISTINCT
SELECT count(DISTINCT x) FILTER (WHERE v > 15) FROM t;
-- named windows do not leak into subqueries; subqueries may use their own
SELECT x, v FROM (SELECT x, v, row_number() OVER w FROM t WINDOW w AS (ORDER BY v)) WHERE x = 1 ORDER BY v;
-- errors: override rules, unknown window, invalid definitions, FILTER misuse
SELECT sum(v) OVER (w PARTITION BY x) FROM t WINDOW w AS (PARTITION BY x);
SELECT sum(v) OVER (w ORDER BY v) FROM t WINDOW w AS (ORDER BY x);
SELECT sum(v) OVER (w ROWS BETWEEN 1 PRECEDING AND CURRENT ROW) FROM t WINDOW w AS (ROWS BETWEEN 1 PRECEDING AND CURRENT ROW);
SELECT sum(v) OVER nope FROM t;
SELECT 1 FROM t WINDOW w AS (ROWS BETWEEN 1 FOLLOWING AND 1 PRECEDING);
SELECT row_number() FILTER (WHERE x = 1) OVER () FROM t;
SELECT length(x) FILTER (WHERE x = 1) FROM t;
SELECT sum(v) FILTER (WHERE count(*) > 0) FROM t;
SELECT sum(v) FILTER (WHERE x = 1) FILTER (WHERE x = 2) OVER () FROM t;
