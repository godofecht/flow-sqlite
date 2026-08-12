-- UPDATE ... FROM (milestone 17): multi-table targets with SET / WHERE /
-- RETURNING referencing the joined row, alias + self-join, last-match-wins
-- with duplicate keys, unqualified-column ambiguity errors, and the RETURNING
-- target-only visibility rule.
CREATE TABLE t(k INTEGER PRIMARY KEY, v TEXT);
CREATE TABLE u(k INTEGER, w TEXT);
CREATE TABLE s(k INTEGER, z TEXT);
INSERT INTO t VALUES (1,'a'),(2,'b'),(3,'c');
INSERT INTO u VALUES (2,'BB'),(3,'CC'),(2,'B2');
-- basic UPDATE FROM: t.k=2 matches two u rows -> last match (B2) wins
UPDATE t SET v = u.w FROM u WHERE u.k = t.k;
SELECT * FROM t ORDER BY k;
-- SET expression referencing multiple from tables (comma join)
CREATE TABLE t3(k INTEGER, v TEXT);
CREATE TABLE u3(k INTEGER, w TEXT);
CREATE TABLE s3(k INTEGER, z TEXT);
INSERT INTO t3 VALUES (1,'x');
INSERT INTO u3 VALUES (1,'U1'),(1,'U2');
INSERT INTO s3 VALUES (1,'S1'),(1,'S2');
UPDATE t3 SET v = u3.w || s3.z FROM u3, s3 WHERE u3.k = t3.k AND s3.k = t3.k;
SELECT v FROM t3;
-- constant SET with FROM tables restricting the match
UPDATE t3 SET v = 'X' FROM u3 WHERE u3.k = t3.k;
SELECT v FROM t3;
-- self-join through an alias
UPDATE t SET v = t2.v || '!' FROM t AS t2 WHERE t2.k = t.k + 1;
SELECT * FROM t ORDER BY k;
-- WHERE referencing only the target table still joins
UPDATE t SET v = 'Y' FROM u WHERE t.k = 1;
SELECT * FROM t ORDER BY k;
-- RETURNING sees the NEW target row; FROM columns are NOT visible (error)
UPDATE t SET v = u.w FROM u WHERE u.k = t.k RETURNING k, v;
UPDATE t SET v = u.w FROM u WHERE u.k = t.k RETURNING u.w;
-- unqualified column that exists in both target and FROM is ambiguous
UPDATE t SET v = u.w FROM u WHERE k = 1;
-- a missing FROM table is an error
UPDATE t SET v = u.w FROM missing WHERE u.k = t.k;
-- no WHERE: every combination matches, last one wins
UPDATE t SET v = u.w FROM u;
SELECT * FROM t ORDER BY k;
-- UPDATE FROM with a no-match target row leaves it unchanged
UPDATE t SET v = 'Z' FROM u WHERE u.k = 999;
SELECT * FROM t ORDER BY k;
