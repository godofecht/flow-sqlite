-- CREATE TABLE ... AS SELECT (CTAS): the table's columns are inferred from
-- the SELECT result — names from the result-column headers, declared types /
-- affinities from the expression (source-column affinity for a bare column,
-- CAST target for CAST, BLOB/NONE otherwise) — and the rows are copied in.
-- byte-for-byte vs sqlite3.
CREATE TABLE src(a INTEGER, b TEXT, c REAL, d, e VARCHAR, f NUMERIC);
INSERT INTO src VALUES (1, 'x', 1.5, 'keep', 'v', '12.5');
-- explicit column references copy their source types/affinities
CREATE TABLE c1 AS SELECT a, b, c, d, e, f FROM src;
SELECT * FROM c1;
SELECT typeof(a), typeof(b), typeof(c), typeof(d), typeof(e), typeof(f) FROM c1;
-- star expands to the source columns (same affinities)
CREATE TABLE c2 AS SELECT * FROM src;
SELECT * FROM c2 ORDER BY a;
-- literals, expressions, functions and aggregates are BLOB/NONE
CREATE TABLE c3 AS SELECT 1 AS i, 2.5 AS f, 'hi' AS s, NULL AS n, a + b AS x, count(*) AS cnt FROM src;
SELECT typeof(i), typeof(f), typeof(s), typeof(n), typeof(x), typeof(cnt) FROM c3;
-- CAST gives the cast target's affinity
CREATE TABLE c4 AS SELECT CAST(a AS TEXT) AS ta, CAST(b AS INTEGER) AS ib FROM src;
INSERT INTO c4 VALUES ('hello', 7);
SELECT typeof(ta), typeof(ib) FROM c4 ORDER BY 1;
-- NUMERIC affinity coerces numeric text on later inserts
CREATE TABLE c5 AS SELECT f FROM src;
INSERT INTO c5 VALUES ('99.5');
SELECT typeof(f), f FROM c5 ORDER BY 2;
-- ORDER BY / LIMIT shape the copied rows
CREATE TABLE c6 AS SELECT a FROM src ORDER BY a DESC LIMIT 2;
SELECT * FROM c6;
-- compound SELECT
CREATE TABLE c7 AS SELECT 1 AS n UNION SELECT 2 UNION SELECT 3;
SELECT * FROM c7 ORDER BY n;
-- duplicate result-column names are allowed (two columns both named 'a')
CREATE TABLE c8 AS SELECT 1 AS a, 2 AS a;
SELECT count(*) FROM c8;
-- GROUP BY / aggregate
CREATE TABLE c9 AS SELECT b, count(*) AS n FROM src GROUP BY b;
SELECT * FROM c9;
-- a self-referencing body sees the table as missing (it runs before CREATE)
CREATE TABLE c10 AS SELECT * FROM c10;
-- name/existence checks run before the SELECT (a pre-existing name wins)
CREATE TABLE c11(x);
CREATE TABLE c11 AS SELECT * FROM nope;
-- ambiguous star reports before anything else
CREATE TABLE c12 AS SELECT * FROM src, src;
-- IF NOT EXISTS on an existing table is a no-op (the SELECT never runs)
CREATE TABLE IF NOT EXISTS c11 AS SELECT * FROM nope;
SELECT count(*) FROM c11;
-- TEMP CTAS
CREATE TEMP TABLE tmpc AS SELECT a FROM src WHERE a = 1;
SELECT count(*) FROM tmpc;
