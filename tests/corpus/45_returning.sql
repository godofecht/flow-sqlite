-- RETURNING clause (milestone 17): INSERT / UPDATE / DELETE projections
-- compared byte-for-byte with sqlite3, including headers, expressions,
-- aliases, ORDER BY + LIMIT rules, upsert RETURNING, and parse errors.
CREATE TABLE t(a INTEGER PRIMARY KEY, b TEXT, c REAL);
INSERT INTO t VALUES (1,'one',1.5),(2,'two',2.5),(3,'three',3.5);
-- basic INSERT RETURNING
INSERT INTO t VALUES (4,'four',4.5) RETURNING a, b, c;
-- aliases + expression in the projection
INSERT INTO t VALUES (5,'five',5.5) RETURNING a AS id, upper(b) AS name, c * 2 AS double_c;
-- UPDATE RETURNING sees the NEW row values
UPDATE t SET b = upper(b) WHERE a >= 3 RETURNING a, b;
-- DELETE RETURNING sees the OLD row values
DELETE FROM t WHERE a = 4 RETURNING a, b;
-- RETURNING * expands to all columns (including the pk alias column)
INSERT INTO t VALUES (6,'six',6.5) RETURNING *;
-- upsert: RETURNING reflects the UPDATED row
INSERT INTO t VALUES (1,'ONE!',9.9) ON CONFLICT(a) DO UPDATE SET b = excluded.b RETURNING a, b;
-- RETURNING with subqueries in the projection
UPDATE t SET c = c + 100 RETURNING a, (SELECT max(a) FROM t) AS mx;
-- ORDER BY + LIMIT / OFFSET on the RETURNING output
UPDATE t SET c = c + 1 RETURNING a ORDER BY a DESC LIMIT 2;
DELETE FROM t RETURNING a ORDER BY a LIMIT 2 OFFSET 1;
-- RETURNING rows in scan order (rowid order) without ORDER BY
DELETE FROM t RETURNING a;
-- multi-row INSERT RETURNING
INSERT INTO t VALUES (7,'seven',7.5),(8,'eight',8.5) RETURNING a, b;
-- RETURNING on statements that match no rows -> empty output
DELETE FROM t WHERE a = 999 RETURNING a;
-- parse errors: aggregates, ORDER BY without LIMIT (UPDATE/DELETE), INSERT
INSERT INTO t VALUES (9,'nine',1) RETURNING count(a);
UPDATE t SET b = 'x' RETURNING a ORDER BY a;
DELETE FROM t RETURNING a ORDER BY a;
INSERT INTO t VALUES (9,'nine',1) RETURNING a ORDER BY a;
INSERT INTO t VALUES (9,'nine',1) RETURNING a LIMIT 1;
