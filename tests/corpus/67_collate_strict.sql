-- 67_collate_strict.sql — COLLATE collations and STRICT tables (milestone 29)
-- Both engines must produce identical results; error wording is canonicalized
-- by difftest (cannot store / unknown datatype -> "datatype mismatch",
-- no such collation -> "no such collation").

CREATE TABLE nc(a TEXT COLLATE NOCASE);
INSERT INTO nc VALUES ('Alpha'),('BETA'),('gamma'),('alpha');
-- NOCASE equality: 'alpha' matches Alpha and alpha (scan order = rowid order)
SELECT a FROM nc WHERE a = 'alpha';
-- NOCASE ordering (case-insensitive)
SELECT a FROM nc ORDER BY a;
-- NOCASE GROUP BY collapses Alpha/alpha
SELECT a, count(*) FROM nc GROUP BY a ORDER BY a;
-- column collation applies to joins of two NOCASE columns
CREATE TABLE nc2(b TEXT COLLATE NOCASE);
INSERT INTO nc2 VALUES ('alpha'),('GAMMA'),('x');
SELECT count(*) FROM nc, nc2 WHERE nc.a = nc2.b;
-- explicit COLLATE overrides on plain columns
CREATE TABLE pl(a TEXT);
INSERT INTO pl VALUES ('Abc'),('XYZ');
SELECT count(*) FROM pl WHERE a = 'abc' COLLATE NOCASE;
SELECT a FROM pl WHERE a = 'xyz' COLLATE NOCASE;
-- expression-level COLLATE: no column involved
SELECT 'a' = 'A' COLLATE NOCASE;
SELECT 'a' = 'A';
SELECT 'A' < 'a' COLLATE NOCASE;
SELECT 'A' < 'a';
SELECT 'a' = 'A' COLLATE BINARY;
SELECT 'x ' = 'x' COLLATE RTRIM;
SELECT 'x' = 'x' COLLATE RTRIM;
SELECT ' x' = 'x' COLLATE RTRIM;
-- IS with explicit collation
SELECT 'a' IS 'A' COLLATE NOCASE;
SELECT 'a' IS NOT 'A' COLLATE NOCASE;
-- ORDER BY with expression COLLATE
CREATE TABLE ob(a TEXT);
INSERT INTO ob VALUES ('b'),('A'),('C'),('a');
SELECT a FROM ob ORDER BY a COLLATE NOCASE;
SELECT a FROM ob ORDER BY a;
-- column-level RTRIM
CREATE TABLE rt(a TEXT COLLATE RTRIM);
INSERT INTO rt VALUES ('x '),('x'),('y ');
SELECT count(*) FROM rt WHERE a = 'x';
SELECT a, length(a) FROM rt WHERE a = 'x';
SELECT a FROM rt ORDER BY a;
-- unknown collation is a prepare error
CREATE TABLE badc(a TEXT COLLATE BOGUS);
SELECT 'a' = 'A' COLLATE BOGUS;
-- STRICT: valid inserts + affinity-convertible values
CREATE TABLE st(a INTEGER, b TEXT, c REAL, e ANY) STRICT;
INSERT INTO st VALUES (1, 'x', 2.5, 'any');
INSERT INTO st VALUES ('5', 'y', '3', 7);
SELECT a, typeof(a), b, typeof(b), c, typeof(c), e, typeof(e) FROM st ORDER BY a;
INSERT INTO st VALUES (NULL, NULL, NULL, NULL);
SELECT count(*) FROM st;
-- STRICT: lossless conversions accepted, lossy rejected
CREATE TABLE s2(a INTEGER) STRICT;
INSERT INTO s2 VALUES ('5');
INSERT INTO s2 VALUES (5.0);
SELECT a, typeof(a) FROM s2;
INSERT INTO s2 VALUES ('5.5');
INSERT INTO s2 VALUES (5.5);
INSERT INTO s2 VALUES ('x');
INSERT INTO s2 VALUES (x'05');
SELECT count(*) FROM s2;
-- STRICT REAL accepts integers; TEXT accepts numbers (affinity converts)
CREATE TABLE s3(c REAL, d TEXT) STRICT;
INSERT INTO s3 VALUES (1, 5);
INSERT INTO s3 VALUES ('2.5', 5.5);
SELECT c, typeof(c), d, typeof(d) FROM s3;
INSERT INTO s3 VALUES ('x', 'y');
-- STRICT: UPDATE enforces too
CREATE TABLE s4(a INTEGER, b TEXT) STRICT;
INSERT INTO s4 VALUES (1, 'ok');
UPDATE s4 SET a = '2';
SELECT a, typeof(a) FROM s4;
UPDATE s4 SET a = 2.5;
UPDATE s4 SET b = 7;
SELECT a, b FROM s4;
-- STRICT: DEFAULT values are affinity-checked
CREATE TABLE s5(a INTEGER DEFAULT '5', b TEXT DEFAULT 7) STRICT;
INSERT INTO s5 DEFAULT VALUES;
SELECT a, typeof(a), b, typeof(b) FROM s5;
-- STRICT datatype validation at CREATE (unknown datatype)
CREATE TABLE bad1(v VARCHAR(10)) STRICT;
CREATE TABLE bad2(v DOUBLE PRECISION) STRICT;
CREATE TABLE bad3(v CHARACTER VARYING(20)) STRICT;
CREATE TABLE bad4(v) STRICT;
-- the six STRICT datatypes are all accepted
CREATE TABLE good(a INT, b INTEGER, c REAL, d TEXT, e BLOB, f ANY) STRICT;
INSERT INTO good VALUES (1, 2, 3.0, 't', x'00', 9);
SELECT typeof(a), typeof(b), typeof(c), typeof(d), typeof(f) FROM good;
-- STRICT + COLLATE combine
CREATE TABLE stc(x TEXT COLLATE NOCASE) STRICT;
INSERT INTO stc VALUES ('Hi');
SELECT count(*) FROM stc WHERE x = 'hi';
-- STRICT flag visible in table_list
PRAGMA table_list;
-- STRICT rejects on ALTER TABLE ADD COLUMN with a bad type
CREATE TABLE s6(a INTEGER) STRICT;
ALTER TABLE s6 ADD COLUMN b VARCHAR(5);
-- ... but accepts a valid added column
ALTER TABLE s6 ADD COLUMN b TEXT;
INSERT INTO s6 VALUES (1, 'x');
SELECT a, b FROM s6;
