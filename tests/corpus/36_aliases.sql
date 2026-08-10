-- 36_aliases.sql — FROM table aliases and qualified references (milestone 10)
-- AS aliases and SQLite's implicit `FROM t a` form, qualified column refs
-- (a.x), qualified stars (a.*), aliases in joins / subqueries / set
-- operations, and the error paths (real name hidden behind an alias,
-- unknown star qualifier).
CREATE TABLE t(a INTEGER, b TEXT);
CREATE TABLE u(c INTEGER, d TEXT);
INSERT INTO t VALUES (1, 'one'), (2, 'two'), (3, 'three');
INSERT INTO u VALUES (1, 'uno'), (2, 'dos');
SELECT a.a, a.b FROM t AS a;
SELECT x.a FROM t x WHERE x.a = 2;
SELECT t2.a, u2.d FROM t AS t2, u AS u2 WHERE t2.a = u2.c;
SELECT a.* FROM t AS a WHERE a.a < 3;
SELECT a.a FROM t AS a, u AS b WHERE a.a = b.c ORDER BY a.a DESC;
SELECT COUNT(*) FROM t AS a, u AS b WHERE a.a = b.c;
SELECT a.b FROM t AS a WHERE a.a IN (SELECT c FROM u);
SELECT a.a FROM t AS a, u AS b WHERE a.a = b.c AND b.d = 'dos';
SELECT a.b FROM t a ORDER BY a.a;
SELECT a.a FROM t AS a UNION SELECT c FROM u;
SELECT a.a FROM t AS a INTERSECT SELECT c FROM u;
SELECT COUNT(*) FROM (SELECT a.a FROM t AS a WHERE a.a >= 2) AS q;
SELECT q.a FROM (SELECT a FROM t) AS q WHERE q.a = 1;
SELECT t.a FROM t AS a;
SELECT q.* FROM t;
SELECT a.nope FROM t AS a;
SELECT a.* FROM t AS a, u AS b WHERE a.a = b.c ORDER BY a.a;
SELECT b.d FROM t AS a, u AS b WHERE a.a = b.c;
