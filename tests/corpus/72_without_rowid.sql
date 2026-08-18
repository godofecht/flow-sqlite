-- 72_without_rowid.sql — WITHOUT ROWID tables (milestone 34)
-- Tables cluster on the PRIMARY KEY b-tree; rowid/_rowid_/oid references are
-- rejected; the PK is NOT NULL and unique; rows[] stays PK-ordered; secondary
-- indexes suffix their entries with the PK key; VACUUM rebuilds WR tables.
CREATE TABLE t(a TEXT PRIMARY KEY, b INT) WITHOUT ROWID;
INSERT INTO t VALUES ('x', 1);
INSERT INTO t VALUES ('y', 2);
SELECT * FROM t;
SELECT a, b FROM t ORDER BY b;
SELECT rowid FROM t;
SELECT _rowid_ FROM t;
SELECT oid FROM t;
SELECT t.rowid FROM t;
INSERT INTO t(a) VALUES (NULL);
INSERT INTO t VALUES ('x', 5);
UPDATE t SET a = 'z' WHERE b = 2;
SELECT a, b FROM t ORDER BY b;
DELETE FROM t WHERE b = 1;
SELECT a, b FROM t;
-- NULL and duplicate PKs are rejected (NOT NULL + UNIQUE on the PK)
INSERT INTO t VALUES (NULL, 9);
INSERT INTO t VALUES ('y', 9);
INSERT INTO t VALUES ('z', 1), ('w', 2), ('v', 3);
SELECT count(*) FROM t;
-- INTEGER PKs work too
CREATE TABLE n(i INTEGER PRIMARY KEY, pad TEXT) WITHOUT ROWID;
INSERT INTO n VALUES (3, 'c'), (1, 'a'), (2, 'b');
SELECT i, pad FROM n;
-- composite PKs cluster on the full key
CREATE TABLE c(a INT, b TEXT, v INT, PRIMARY KEY (a, b)) WITHOUT ROWID;
INSERT INTO c VALUES (1, 'x', 10), (2, 'x', 20), (1, 'y', 30);
SELECT a, b, v FROM c;
SELECT a, b, v FROM c ORDER BY a, b;
INSERT INTO c VALUES (1, 'x', 99);
-- rowid is rejected everywhere, even qualified
CREATE TABLE d(p INT PRIMARY KEY, q INT) WITHOUT ROWID;
INSERT INTO d VALUES (1, 10), (2, 20), (3, 30);
SELECT p, q FROM d WHERE q > 15;
SELECT count(*), sum(q) FROM d;
-- explicit rowid writes are rejected
INSERT INTO d(rowid, p, q) VALUES (9, 5, 50);
INSERT INTO d(_rowid_, p, q) VALUES (9, 5, 50);
UPDATE d SET rowid = 9 WHERE p = 1;
UPDATE d SET _rowid_ = 9 WHERE p = 1;
SELECT p, q FROM d ORDER BY p;
-- UPDATE of the PK re-clusters and enforces uniqueness
UPDATE d SET p = 2 WHERE p = 3;
SELECT p, q FROM d ORDER BY p;
UPDATE d SET p = 99 WHERE p = 1;
SELECT p, q FROM d ORDER BY p;
-- secondary indexes work on WR tables and survive VACUUM
CREATE INDEX d_q ON d(q);
SELECT p FROM d WHERE q = 20;
VACUUM;
SELECT p, q FROM d ORDER BY p;
SELECT p FROM d WHERE q = 20;
-- joins between WR and rowid tables
CREATE TABLE e(k INT PRIMARY KEY, lab TEXT) WITHOUT ROWID;
INSERT INTO e VALUES (1, 'one'), (2, 'two');
SELECT d.p, e.lab FROM d JOIN e ON d.q = e.k * 10 ORDER BY d.p;
-- subqueries see WR tables normally
SELECT count(*) FROM (SELECT p FROM d) s;
-- PK order is the natural scan order (a, b clustered)
CREATE TABLE ord(k INT PRIMARY KEY, v TEXT) WITHOUT ROWID;
INSERT INTO ord VALUES (5, 'e'), (1, 'a'), (4, 'd'), (2, 'b'), (3, 'c');
SELECT k, v FROM ord;
-- WITHOUT ROWID requires a PRIMARY KEY
CREATE TABLE nopk(x) WITHOUT ROWID;
CREATE TABLE ainc(i INTEGER PRIMARY KEY AUTOINCREMENT) WITHOUT ROWID;
-- STRICT and WITHOUT ROWID can combine in either order
CREATE TABLE s1(x INT PRIMARY KEY) WITHOUT ROWID, STRICT;
CREATE TABLE s2(x INT PRIMARY KEY) STRICT, WITHOUT ROWID;
INSERT INTO s1 VALUES (1);
INSERT INTO s2 VALUES (1);
SELECT x FROM s1 UNION ALL SELECT x FROM s2;
-- PRAGMA table_list reports wr=1 for WR tables
PRAGMA table_list;
-- index_list shows the PK as a synthetic autoindex with origin 'pk'
CREATE TABLE tl(p INT PRIMARY KEY, u INT UNIQUE, q INT) WITHOUT ROWID;
PRAGMA index_list(tl);
PRAGMA index_info(tl);
