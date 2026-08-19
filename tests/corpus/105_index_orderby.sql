-- 105_index_orderby.sql — secondary indexes satisfy ORDER BY / GROUP BY
-- (milestone 42): the scan walks the index in key order, so the sort (or the
-- group-key sort) is skipped. The result rows AND the EXPLAIN QUERY PLAN
-- output must match sqlite3 exactly — including tie order (the covering
-- index decides it), NULL placement, lexicographic text order, and the
-- fallbacks (mixed INT/REAL columns, expressions, multi-direction ORDER BY,
-- non-prefix ORDER BY).
CREATE TABLE t(a INTEGER, b TEXT, c INTEGER);
CREATE INDEX t_a ON t(a);
CREATE INDEX t_ab ON t(a, b);
CREATE INDEX t_b ON t(b);
INSERT INTO t VALUES (3,'cc',1),(1,'aa',2),(2,'bb',3),(1,'ab',4),(2,'aa',5),(3,'zz',6);
SELECT a, b FROM t ORDER BY a;
SELECT a, b FROM t ORDER BY a, b;
SELECT b FROM t ORDER BY b;
SELECT * FROM t ORDER BY a DESC;
SELECT b, count(*) FROM t GROUP BY b ORDER BY b;
SELECT a, count(*) FROM t GROUP BY a;
SELECT a, count(*) FROM t GROUP BY a ORDER BY a DESC;
SELECT * FROM t WHERE b = 'aa' ORDER BY a;
SELECT DISTINCT a FROM t ORDER BY a;
EXPLAIN QUERY PLAN SELECT a, b FROM t ORDER BY a;
EXPLAIN QUERY PLAN SELECT b FROM t ORDER BY b;
EXPLAIN QUERY PLAN SELECT * FROM t ORDER BY a DESC;
EXPLAIN QUERY PLAN SELECT a, count(*) FROM t GROUP BY a;
EXPLAIN QUERY PLAN SELECT b, count(*) FROM t GROUP BY b;

-- prefix ORDER BY over a wider index; non-prefix ORDER BY keeps the sort
CREATE TABLE v(n INTEGER, m INTEGER);
CREATE INDEX v_nm ON v(n, m);
INSERT INTO v VALUES (1, 2), (1, 1), (2, 1), (2, 2);
SELECT n, m FROM v ORDER BY n;
SELECT n, m FROM v ORDER BY n, m;
SELECT n, m FROM v ORDER BY m;
SELECT n, m FROM v ORDER BY n ASC, m DESC;
SELECT n, count(*) FROM v GROUP BY n;
EXPLAIN QUERY PLAN SELECT n, m FROM v ORDER BY n;
EXPLAIN QUERY PLAN SELECT n, m FROM v ORDER BY n, m;
EXPLAIN QUERY PLAN SELECT n, m FROM v ORDER BY m;

-- the INTEGER PRIMARY KEY alias is the rowid, so the index covers it
CREATE TABLE w(p INTEGER PRIMARY KEY, q TEXT, r INTEGER);
CREATE INDEX w_q ON w(q);
INSERT INTO w VALUES (1, 'x', 10), (2, 'x', 20), (3, 'y', 30);
SELECT p, q FROM w ORDER BY q;
SELECT q, sum(r) FROM w GROUP BY q;
EXPLAIN QUERY PLAN SELECT q, sum(r) FROM w GROUP BY q;
EXPLAIN QUERY PLAN SELECT p, q FROM w ORDER BY q;

-- NULL placement via the index: first on ASC, last on DESC
CREATE TABLE n2(a INTEGER, b TEXT);
CREATE INDEX n2_a ON n2(a);
INSERT INTO n2 VALUES (NULL, 'z'), (2, 'b'), (NULL, 'a'), (1, 'c');
SELECT a FROM n2 ORDER BY a;
SELECT a FROM n2 ORDER BY a DESC;
SELECT a, b FROM n2 ORDER BY a, b;

-- text ordering is lexicographic (the order-preserving key encoding)
CREATE TABLE m2(x INTEGER, y TEXT);
CREATE INDEX m2_y ON m2(y);
INSERT INTO m2 VALUES (1, 'B'), (2, 'a'), (3, 'aa'), (4, 'A'), (5, 'ab');
SELECT x, y FROM m2 ORDER BY y;
SELECT y FROM m2 ORDER BY y DESC;
SELECT y FROM m2 WHERE y >= 'a' ORDER BY y;

-- mixed INT/REAL columns must NOT use the index (byte order would diverge
-- from the numeric ORDER BY comparator) — the sort stays correct
CREATE TABLE mx(a INTEGER);
CREATE INDEX mx_a ON mx(a);
INSERT INTO mx VALUES (5), (1.5), (3), (2.5);
SELECT a FROM mx ORDER BY a;

-- expressions, LIMIT, and multi-term ORDER BY through the sort fallback
CREATE TABLE l(p INTEGER, q INTEGER);
CREATE INDEX l_p ON l(p);
INSERT INTO l VALUES (3, 30), (1, 10), (2, 20), (1, 11), (3, 31);
SELECT p, q FROM l ORDER BY p LIMIT 3;
SELECT p, q FROM l ORDER BY p DESC LIMIT 2;
SELECT p, sum(q) FROM l GROUP BY p ORDER BY p;
SELECT p, sum(q) FROM l GROUP BY p HAVING sum(q) > 40 ORDER BY p DESC;
SELECT p + 1 FROM l ORDER BY p + 1;
SELECT p FROM l ORDER BY p % 2, p;
