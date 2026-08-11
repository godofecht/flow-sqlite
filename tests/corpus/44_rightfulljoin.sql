-- RIGHT / FULL OUTER JOIN semantics (milestone 16), pinned against sqlite3
CREATE TABLE a(x INTEGER, p TEXT);
INSERT INTO a VALUES (1,'a1'),(2,'a2'),(3,'a3');
CREATE TABLE b(y INTEGER, q TEXT);
INSERT INTO b VALUES (2,'b2'),(4,'b4');
-- basic RIGHT JOIN: b drives, unmatched b row (4) NULL-pads a's columns
SELECT * FROM a RIGHT JOIN b ON a.x = b.y ORDER BY 1, 2, 3, 4;
-- RIGHT JOIN with no matches: every b row survives, a's columns all NULL
SELECT * FROM a RIGHT JOIN b ON a.x = 99 ORDER BY 1, 2, 3, 4;
-- RIGHT JOIN without ON is a cross join preserving b
SELECT a.x, b.y FROM a RIGHT JOIN b ORDER BY 1, 2;
-- FULL JOIN: matched pair, unmatched a rows padded, unmatched b row padded
SELECT * FROM a FULL JOIN b ON a.x = b.y ORDER BY 1, 2, 3, 4;
-- FULL JOIN without ON is a cross join
SELECT a.x, b.y FROM a FULL JOIN b ORDER BY 1, 2;
-- RIGHT JOIN + WHERE on the driving table
SELECT * FROM a RIGHT JOIN b ON a.x = b.y WHERE b.y > 2 ORDER BY 1, 2, 3, 4;
-- RIGHT JOIN + GROUP BY aggregate over the padded set
SELECT b.y, COUNT(a.x) FROM a RIGHT JOIN b ON a.x = b.y GROUP BY b.y ORDER BY 1;
-- RIGHT JOIN + aggregate where nothing matches: COUNT is 0
SELECT b.y, COUNT(a.x) FROM a RIGHT JOIN b ON a.x = 99 GROUP BY b.y ORDER BY 1;
-- RIGHT JOIN whose ON references only the right table
SELECT * FROM a RIGHT JOIN b ON b.y = 4 ORDER BY 1, 2, 3, 4;
-- FULL JOIN + WHERE filtering the padded rows
SELECT * FROM a FULL JOIN b ON a.x = b.y WHERE a.x IS NULL ORDER BY 1, 2, 3, 4;
-- three-table chain: flip, then LEFT step
CREATE TABLE c(z INTEGER);
INSERT INTO c VALUES (3),(5);
SELECT * FROM a RIGHT JOIN b ON a.x = b.y LEFT JOIN c ON b.y = c.z ORDER BY 1, 2, 3;
-- three-table FULL chain: each intermediate survives once
SELECT * FROM a FULL JOIN b ON a.x = b.y FULL JOIN c ON b.y = c.z ORDER BY 1, 2, 3;
-- INNER step after a flip
SELECT a.x, b.y, c.z FROM a RIGHT JOIN b ON a.x = b.y JOIN c ON b.y = c.z ORDER BY 1, 2, 3;
-- LEFT join before a flip: the whole LEFT result is the flip's left input
CREATE TABLE d(w INTEGER);
INSERT INTO d VALUES (2);
SELECT * FROM d LEFT JOIN a ON d.w = a.x RIGHT JOIN b ON a.x = b.y ORDER BY 1, 2, 3, 4, 5;
-- ON clause referencing a table to the right of the join is rejected
SELECT * FROM a RIGHT JOIN b ON b.y = c.z, c;
