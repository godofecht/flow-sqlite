-- 116_schema_ctas.sql (issue #6): CREATE TABLE ... AS SELECT stores a column
-- list, never the SELECT. sqlite writes each result column with the type
-- word of its affinity (INT, TEXT, NUM, REAL or nothing), quotes names that
-- are keywords or hold other characters, and puts one column per line once
-- the statement is long.
CREATE TABLE t2(a INTEGER PRIMARY KEY, b TEXT, c INT, d REAL, e NUMERIC, f BLOB, g);
INSERT INTO t2 VALUES (1, 'x', 2, 3.5, 4, x'00', NULL);
CREATE TABLE u AS SELECT a, b AS bb, c + 1, 'lit' FROM t2;
CREATE TABLE u2 AS SELECT * FROM t2;
CREATE TABLE "select" AS SELECT a AS "order", b AS "b c", d AS "1st", e AS "q""r" FROM t2;
CREATE TABLE u3 AS SELECT a, b, c, d, e, f, g, a AS a_long_column_name_here, count(*) FROM t2;
CREATE TEMP TABLE u4 AS SELECT a, b FROM t2;
SELECT name, sql FROM sqlite_master WHERE type = 'table';
SELECT name, sql FROM sqlite_temp_master;
PRAGMA table_info(u);
PRAGMA table_info(u2);
SELECT * FROM u;
SELECT * FROM "select";
SELECT "order", "b c" FROM "select" WHERE "1st" > 1;
