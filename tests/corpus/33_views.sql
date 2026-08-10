-- 33_views.sql — CREATE VIEW / DROP VIEW / select-through-view (milestone 8)
CREATE TABLE t(a INTEGER, b TEXT);
INSERT INTO t VALUES (1,'x');
INSERT INTO t VALUES (2,'y');
INSERT INTO t VALUES (2,'y');
INSERT INTO t VALUES (3,'z');
CREATE VIEW v AS SELECT a FROM t WHERE a >= 2;
SELECT * FROM v;
SELECT a FROM v WHERE a = 2;
SELECT count(*) FROM v;
SELECT sum(a) FROM v;
CREATE VIEW v2 AS SELECT a * 10 AS b FROM v;
SELECT b FROM v2 ORDER BY 1;
CREATE VIEW v3 AS SELECT a, b FROM t WHERE a < 3;
SELECT b FROM v3 WHERE a = 1;
SELECT * FROM v3 ORDER BY 1, 2;
-- views in subqueries and set operations
SELECT a FROM t WHERE a IN (SELECT a FROM v) ORDER BY 1;
SELECT (SELECT count(*) FROM v);
SELECT * FROM v UNION SELECT * FROM v2 ORDER BY 1;
SELECT * FROM v INTERSECT SELECT a FROM t WHERE a = 2;
-- view over a view over a view
CREATE VIEW v4 AS SELECT b FROM v3;
SELECT b FROM v4 ORDER BY 1;
-- joins with views
SELECT v.a, t.b FROM v, t WHERE v.a = t.a ORDER BY 1, 2;
-- a view can shadow nothing: name collision is an error
CREATE VIEW t AS SELECT 1;
CREATE VIEW v AS SELECT 2;
DROP VIEW v;
SELECT * FROM v;
DROP TABLE v;
SELECT * FROM v2;
-- view bodies are re-parsed per query: table changes show through
INSERT INTO t VALUES (4,'w');
SELECT * FROM v ORDER BY 1;
SELECT * FROM v2 ORDER BY 1;
-- compound body stored as text
CREATE VIEW cv AS SELECT 1 UNION SELECT 2;
SELECT * FROM cv ORDER BY 1;
DROP VIEW cv;
SELECT * FROM cv;
