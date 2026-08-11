-- 43_leftjoin.sql — LEFT [OUTER] JOIN semantics + GROUP BY output-name/ordinal
-- binding. Output-identical to the system sqlite3: NULL-padding of unmatched
-- right rows, ON-vs-WHERE separation, chains of LEFT and inner joins, and the
-- resolveSelectGroupBy fallback (bare GROUP BY names bind to result-column
-- aliases only when no source column matches; bare integers are ordinals).
CREATE TABLE a(x INTEGER, y TEXT);
INSERT INTO a VALUES (1,'one'),(2,'two'),(3,'three');
CREATE TABLE b(y INTEGER, z TEXT);
INSERT INTO b VALUES (2,'B2'),(3,'B3'),(4,'B4');
CREATE TABLE c(w INTEGER);
CREATE TABLE d(k INTEGER);
INSERT INTO d VALUES (7);
-- basic match + NULL padding
SELECT a.x, b.z FROM a LEFT JOIN b ON b.y = a.x ORDER BY a.x;
-- all padded
SELECT a.x, b.z FROM a LEFT JOIN b ON b.y = 99 ORDER BY a.x;
-- LEFT JOIN without ON is a cross join (no padding)
SELECT COUNT(*) FROM a LEFT JOIN b;
-- empty right side pads every left row
SELECT a.x, c.w FROM a LEFT JOIN c ORDER BY a.x;
-- ON NULL matches nothing
SELECT a.x, b.z FROM a LEFT JOIN b ON NULL ORDER BY a.x;
-- WHERE applies after padding (filters it)
SELECT a.x FROM a LEFT JOIN b ON b.y = a.x WHERE b.z IS NOT NULL ORDER BY a.x;
-- padded rows still join later inner tables
SELECT a.x, b.z, d.k FROM a LEFT JOIN b ON b.y = a.x JOIN d ORDER BY a.x;
-- chained LEFT JOINs, inner in the middle
SELECT a.x, b.z, d.k FROM a LEFT JOIN b ON b.y = a.x JOIN d LEFT JOIN c ORDER BY a.x;
-- aggregates over LEFT JOIN
SELECT COUNT(*), COUNT(b.y) FROM a LEFT JOIN b ON b.y = a.x;
SELECT a.x, COUNT(b.y) FROM a LEFT JOIN b ON b.y = a.x GROUP BY a.x ORDER BY a.x;
-- star expansion shows the NULL pad
SELECT * FROM a LEFT JOIN b ON b.y = a.x ORDER BY a.x;
-- correlated scalar subquery inside ON
SELECT a.x, b.z FROM a LEFT JOIN b ON b.y = (SELECT MIN(x) FROM a) ORDER BY a.x;
-- empty left side yields nothing
SELECT COUNT(*) FROM c LEFT JOIN a;
-- GROUP BY output alias (no source column named x2 / p)
SELECT substr(b.z, 1, 1) AS p, COUNT(*) FROM b GROUP BY p ORDER BY p;
SELECT a.x + 1 AS x2, COUNT(*) FROM a GROUP BY x2 ORDER BY x2;
-- GROUP BY ordinal
SELECT a.x, a.y FROM a GROUP BY 1 ORDER BY 1;
-- source column wins over a same-named output alias in GROUP BY
CREATE TABLE g(pid INTEGER, nm TEXT);
INSERT INTO g VALUES (1,'one'),(1,'uno'),(2,'two');
SELECT pid AS nm, COUNT(*) FROM g GROUP BY nm ORDER BY pid;
-- ORDER BY alias (alias wins over source column, unlike GROUP BY)
SELECT pid AS nm FROM g ORDER BY nm;
-- aggregate alias ordering without GROUP BY
SELECT COUNT(*) AS cnt FROM a ORDER BY cnt;
-- cleanup
DROP TABLE g;
DROP TABLE d;
DROP TABLE c;
DROP TABLE b;
DROP TABLE a;
