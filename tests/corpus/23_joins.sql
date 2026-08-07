-- 23_joins.sql — milestone 4: nested-loop + hash joins
-- FROM a, b (comma), JOIN..ON, cross joins, 3-way joins, grouped/aggregate
-- joins, error cases. Verified byte-for-byte against the system sqlite3 CLI.
CREATE TABLE a(x INTEGER, y TEXT);
CREATE TABLE b(x2 INTEGER, y2 TEXT);
INSERT INTO a VALUES (1, 'one');
INSERT INTO a VALUES (2, 'two');
INSERT INTO a VALUES (3, 'three');
INSERT INTO b VALUES (1, 'A');
INSERT INTO b VALUES (2, 'B');
INSERT INTO b VALUES (3, 'C');
SELECT * FROM a, b;
SELECT a.x, b.y2 FROM a, b WHERE a.x = b.x2;
SELECT * FROM a JOIN b ON a.x = b.x2;
SELECT x, y2 FROM a, b WHERE x = x2 ORDER BY y2 DESC;
SELECT COUNT(*) FROM a, b WHERE a.x = b.x2;
SELECT COUNT(*) FROM a, b WHERE a.x < b.x2;
SELECT COUNT(*) FROM a, b;
SELECT a.x, b.y2 FROM a, b WHERE a.x = b.x2 AND b.y2 != 'B' ORDER BY a.x;
SELECT a.x, b.x2 FROM a, b WHERE a.x + 0 = b.x2;
SELECT * FROM a CROSS JOIN b WHERE a.x = 2;
SELECT y, y2 FROM a, b WHERE a.x = b.x2 AND a.y = 'two';
-- 3-way join
CREATE TABLE c(cx INTEGER, cz TEXT);
INSERT INTO c VALUES (1, 'X');
INSERT INTO c VALUES (2, 'Y');
INSERT INTO c VALUES (4, 'W');
SELECT COUNT(*) FROM a, b, c WHERE a.x = b.x2 AND b.x2 = c.cx;
SELECT a.y, b.y2, c.cz FROM a, b, c WHERE a.x = b.x2 AND b.x2 = c.cx ORDER BY c.cz;
-- grouped / aggregate joins
CREATE TABLE emp(eid INTEGER, dpt TEXT, pay INTEGER);
CREATE TABLE dept(dname TEXT, bonus INTEGER);
INSERT INTO emp VALUES (1, 'eng', 100);
INSERT INTO emp VALUES (2, 'eng', 80);
INSERT INTO emp VALUES (3, 'sales', 90);
INSERT INTO emp VALUES (4, 'sales', 60);
INSERT INTO emp VALUES (5, 'eng', 70);
INSERT INTO dept VALUES ('eng', 10);
INSERT INTO dept VALUES ('sales', 20);
INSERT INTO dept VALUES ('hr', 5);
SELECT emp.dpt, SUM(emp.pay) FROM emp, dept WHERE emp.dpt = dept.dname GROUP BY emp.dpt ORDER BY SUM(emp.pay);
SELECT dept.dname FROM emp, dept WHERE emp.dpt = dept.dname GROUP BY dept.dname HAVING SUM(emp.pay) > 150 ORDER BY dept.dname;
SELECT COUNT(*) FROM emp, dept WHERE emp.dpt = dept.dname;
SELECT dept.dname, SUM(emp.pay + dept.bonus) FROM emp, dept WHERE emp.dpt = dept.dname GROUP BY dept.dname ORDER BY dept.dname;
-- join on text keys
SELECT dname FROM emp, dept WHERE emp.eid = 3 AND emp.dpt = dept.dname;
-- non-equi + extra predicates
SELECT COUNT(*) FROM emp, dept WHERE emp.pay > dept.bonus * 5;
SELECT COUNT(*) FROM emp, dept WHERE emp.dpt = dept.dname AND emp.pay >= 80 AND dept.bonus > 5;
-- errors: ambiguous unqualified column, qualified table missing from FROM
CREATE TABLE aa(x INTEGER, tag TEXT);
CREATE TABLE bb(x INTEGER, note TEXT);
INSERT INTO aa VALUES (1, 'p');
INSERT INTO bb VALUES (1, 'q');
SELECT x FROM aa, bb;
SELECT aa.x FROM bb;
