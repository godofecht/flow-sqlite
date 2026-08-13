-- WITH before INSERT / UPDATE / DELETE (SQLite 3.35+): the CTE list precedes a
-- DML statement and its tables are visible to the statement's source SELECT,
-- SET expressions, WHERE predicates and RETURNING — byte-for-byte vs sqlite3.
CREATE TABLE t(a INTEGER, b INTEGER);
CREATE TABLE s(id INTEGER PRIMARY KEY, v TEXT);
-- basic: CTE feeds INSERT ... SELECT
WITH c(x) AS (SELECT 2) INSERT INTO t SELECT x, x * 5 FROM c;
SELECT * FROM t ORDER BY a;
-- explicit CTE column list
WITH c(x, y) AS (SELECT 7, 8) INSERT INTO t SELECT x, y FROM c;
SELECT * FROM t ORDER BY a;
-- CTE feeds UPDATE via a scalar subquery in SET
WITH c(x) AS (SELECT 42) UPDATE t SET a = (SELECT x FROM c) WHERE a = 2;
SELECT * FROM t ORDER BY a;
-- CTE feeds UPDATE via a subquery in WHERE
WITH c(x) AS (SELECT 7) UPDATE t SET b = 99 WHERE a IN (SELECT x FROM c);
SELECT * FROM t ORDER BY a;
-- CTE feeds DELETE via a subquery in WHERE
WITH c(x) AS (SELECT 42) DELETE FROM t WHERE a IN (SELECT x FROM c);
SELECT * FROM t ORDER BY a;
-- recursive CTE drives INSERT ... SELECT
WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM c WHERE x < 4) INSERT INTO s SELECT x, 'r' || x FROM c;
SELECT * FROM s ORDER BY id;
-- CTE referenced by scalar subqueries inside INSERT ... VALUES
WITH q AS (SELECT 9 AS n, 'hi' AS m) INSERT INTO s VALUES ((SELECT n FROM q), (SELECT m FROM q));
SELECT * FROM s ORDER BY id;
-- a CTE that shadows a real table: the INSERT target is the real table, the
-- source reads the CTE
WITH t AS (SELECT 100 AS a, 200 AS b) INSERT INTO t SELECT * FROM t;
SELECT * FROM t ORDER BY a;
-- multiple CTEs, later referencing earlier
WITH c(x) AS (SELECT 1), d(y) AS (SELECT x + 10 FROM c) INSERT INTO t SELECT y, y FROM d;
SELECT * FROM t ORDER BY a;
-- aggregate over the CTE in the source SELECT
WITH c(x) AS (SELECT 1 UNION ALL SELECT 2) INSERT INTO t SELECT sum(x), count(*) FROM c;
SELECT * FROM t ORDER BY a;
-- UPDATE ... FROM with a CTE in the FROM list
CREATE TABLE u(k INTEGER, val INTEGER);
INSERT INTO u VALUES (1, 10), (2, 20);
WITH c AS (SELECT 1 AS k, 555 AS nv) UPDATE u SET val = c.nv FROM c WHERE u.k = c.k;
SELECT * FROM u ORDER BY k;
-- unused but valid CTE is fine
WITH c AS (SELECT 1) INSERT INTO t VALUES (1, 1);
SELECT count(*) FROM t;
-- WITH before a non-DML statement is a syntax error (near <kw>)
WITH c AS (SELECT 1) CREATE TABLE x(a);
-- a missing DML target reports before an invalid CTE body (prepare order)
WITH c AS (SELECT * FROM nope) INSERT INTO missing_tbl VALUES (1);
-- DML through the CTE into a table with a UNIQUE constraint (error paths)
CREATE TABLE pk(k INTEGER PRIMARY KEY);
INSERT INTO pk VALUES (1);
WITH c AS (SELECT 1 AS k) INSERT INTO pk SELECT k FROM c;
-- recursive CTE + DELETE with a subquery guard
WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM c WHERE x < 3) DELETE FROM s WHERE id IN (SELECT x FROM c);
SELECT * FROM s ORDER BY id;
-- WITH + DML + RETURNING (also exercises INSERT ... SELECT ... RETURNING)
WITH c AS (SELECT 77 AS id, 'ret' AS v) INSERT INTO s SELECT * FROM c RETURNING id, v;
WITH c AS (SELECT 77 AS id) UPDATE s SET v = 'upd' WHERE id = (SELECT id FROM c) RETURNING id, v;
WITH c AS (SELECT 77 AS id) DELETE FROM s WHERE id = (SELECT id FROM c) RETURNING id;
SELECT count(*) FROM s;
-- INSERT ... SELECT ... RETURNING without a WITH prefix (regression from the
-- RETURNING-as-alias fix)
CREATE TABLE r(a INTEGER, b INTEGER);
CREATE TABLE src(a INTEGER, b INTEGER);
INSERT INTO src VALUES (5, 6);
INSERT INTO r SELECT * FROM src RETURNING a, b;
