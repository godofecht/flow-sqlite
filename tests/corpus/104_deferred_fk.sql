-- 104_deferred_fk.sql — deferred-FK edge cases, diff-verified against sqlite3:
-- PRAGMA defer_foreign_keys lifecycle (auto-reset at txn end), deferred
-- RESTRICT firing immediately (never deferrable), deferred NO ACTION checked
-- at COMMIT / at the autocommit statement boundary, self-referential and
-- circular ON DELETE CASCADE propagation (iterative, cycle-safe), and UPDATE
-- deferral on both the child and parent side.
PRAGMA foreign_keys=ON;
-- s1: failed COMMIT (pending violation) leaves the explicit txn open and
-- defer_foreign_keys ON; ROLLBACK resets it to OFF
CREATE TABLE p1(a INTEGER PRIMARY KEY, b TEXT);
CREATE TABLE c1(x INTEGER, y INTEGER REFERENCES p1(a));
BEGIN;
PRAGMA defer_foreign_keys=ON;
INSERT INTO c1 VALUES (2, 99);
SELECT 'in-txn', count(*) FROM c1;
COMMIT;
SELECT 'after-failed-commit', count(*) FROM c1;
PRAGMA defer_foreign_keys;
BEGIN;
ROLLBACK;
SELECT 'after-rollback', count(*) FROM c1;
PRAGMA defer_foreign_keys;
-- s2: in autocommit, defer_foreign_keys=ON lets the bad INSERT succeed and
-- the pragma auto-resets after the statement; the next bad INSERT fails
CREATE TABLE p2(a INTEGER PRIMARY KEY, b TEXT);
CREATE TABLE c2(x INTEGER, y INTEGER REFERENCES p2(a));
PRAGMA defer_foreign_keys=ON;
INSERT INTO c2 VALUES (3, 99);
SELECT 'row-survived', count(*) FROM c2;
PRAGMA defer_foreign_keys;
INSERT INTO c2 VALUES (4, 99);
SELECT 'after-pragma-off', count(*) FROM c2;
-- s3: deferred CASCADE still fires immediately inside the txn
CREATE TABLE p3(a INTEGER PRIMARY KEY, b TEXT);
CREATE TABLE d3(x INTEGER, y INTEGER REFERENCES p3(a) ON DELETE CASCADE);
INSERT INTO p3 VALUES (1, 'one');
INSERT INTO d3 VALUES (10, 1);
INSERT INTO d3 VALUES (11, 1);
BEGIN;
PRAGMA defer_foreign_keys=ON;
DELETE FROM p3 WHERE a = 1;
SELECT 'in-txn', count(*) FROM d3;
COMMIT;
SELECT 'after-commit', count(*) FROM d3;
SELECT 'p-count', count(*) FROM p3;
-- s4: RESTRICT is enforced immediately even on DEFERRABLE INITIALLY DEFERRED
CREATE TABLE p4(a INTEGER PRIMARY KEY, b TEXT);
CREATE TABLE c4(x INTEGER, y INTEGER REFERENCES p4(a) ON DELETE RESTRICT DEFERRABLE INITIALLY DEFERRED);
INSERT INTO p4 VALUES (1, 'one');
INSERT INTO c4 VALUES (10, 1);
BEGIN;
DELETE FROM p4 WHERE a = 1;
SELECT 'in-txn', count(*) FROM p4;
COMMIT;
SELECT 'after-commit', count(*) FROM p4;
SELECT 'child-count', count(*) FROM c4;
-- s5: self-referential deferred CASCADE propagates; self-referential deferred
-- NO ACTION errors at COMMIT and rolls back on ROLLBACK
CREATE TABLE e5(id INTEGER PRIMARY KEY, mgr INTEGER REFERENCES e5(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED);
INSERT INTO e5 VALUES (1, NULL);
INSERT INTO e5 VALUES (2, 1);
INSERT INTO e5 VALUES (3, 2);
INSERT INTO e5 VALUES (4, 3);
BEGIN;
DELETE FROM e5 WHERE id = 1;
SELECT 'in-txn', count(*) FROM e5;
COMMIT;
SELECT 'after-commit', count(*) FROM e5;
CREATE TABLE f5(id INTEGER PRIMARY KEY, mgr INTEGER REFERENCES f5(id) ON DELETE NO ACTION DEFERRABLE INITIALLY DEFERRED);
INSERT INTO f5 VALUES (1, NULL);
INSERT INTO f5 VALUES (2, 1);
BEGIN;
DELETE FROM f5 WHERE id = 1;
SELECT 'f-in-txn', count(*) FROM f5;
ROLLBACK;
SELECT 'f-after-rollback', count(*) FROM f5;
-- s6: circular deferred CASCADE deletes both sides of the cycle
CREATE TABLE a6(x INTEGER PRIMARY KEY, b_y INTEGER REFERENCES b6(y) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED);
CREATE TABLE b6(y INTEGER PRIMARY KEY, a_x INTEGER REFERENCES a6(x) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED);
INSERT INTO a6 VALUES (1, 10);
INSERT INTO b6 VALUES (10, 1);
INSERT INTO a6 VALUES (2, 20);
INSERT INTO b6 VALUES (20, 2);
BEGIN;
DELETE FROM a6 WHERE x = 1;
SELECT 'in-txn-a', count(*) FROM a6;
SELECT 'in-txn-b', count(*) FROM b6;
COMMIT;
SELECT 'after-commit-a', count(*) FROM a6;
SELECT 'after-commit-b', count(*) FROM b6;
-- s7: deferred NO ACTION on DELETE errors at COMMIT; ROLLBACK restores
CREATE TABLE p7(a INTEGER PRIMARY KEY, b TEXT);
CREATE TABLE c7(x INTEGER, y INTEGER REFERENCES p7(a) ON DELETE NO ACTION DEFERRABLE INITIALLY DEFERRED);
INSERT INTO p7 VALUES (1, 'one');
INSERT INTO c7 VALUES (10, 1);
BEGIN;
DELETE FROM p7 WHERE a = 1;
SELECT 'in-txn', count(*) FROM p7;
COMMIT;
SELECT 'after-failed-commit', count(*) FROM p7;
BEGIN;
ROLLBACK;
SELECT 'after-rollback', count(*) FROM p7;
SELECT 'child-count', count(*) FROM c7;
-- s9: deferred UPDATE on the child errors at COMMIT; deferred parent-key
-- UPDATE errors at COMMIT when the child still points at the old key
CREATE TABLE p9(a INTEGER PRIMARY KEY, b TEXT);
CREATE TABLE c9(x INTEGER, y INTEGER REFERENCES p9(a) ON UPDATE NO ACTION DEFERRABLE INITIALLY DEFERRED);
INSERT INTO p9 VALUES (1, 'one');
INSERT INTO p9 VALUES (2, 'two');
INSERT INTO c9 VALUES (10, 1);
BEGIN;
UPDATE c9 SET y = 99 WHERE x = 10;
SELECT 'in-txn', count(*) FROM c9;
COMMIT;
SELECT 'after-failed-commit', count(*) FROM c9;
BEGIN;
ROLLBACK;
SELECT 'after-rollback', count(*) FROM c9;
CREATE TABLE d9(x INTEGER, y INTEGER REFERENCES p9(a) ON UPDATE NO ACTION DEFERRABLE INITIALLY DEFERRED);
INSERT INTO d9 VALUES (20, 2);
BEGIN;
UPDATE p9 SET a = 3 WHERE a = 2;
SELECT 'd-in-txn', count(*) FROM d9;
ROLLBACK;
SELECT 'd-after-rollback', count(*) FROM d9;
-- s10: defer_foreign_keys reset boundaries — SELECT keeps it ON in
-- autocommit, COMMIT of an explicit txn resets it, RELEASE of the implicit
-- savepoint txn resets it, and a failed COMMIT leaves it ON
CREATE TABLE p10(a INTEGER PRIMARY KEY, b TEXT);
CREATE TABLE c10(x INTEGER, y INTEGER REFERENCES p10(a));
PRAGMA defer_foreign_keys=ON;
SELECT 1;
PRAGMA defer_foreign_keys;
BEGIN;
PRAGMA defer_foreign_keys=ON;
COMMIT;
PRAGMA defer_foreign_keys;
PRAGMA defer_foreign_keys=ON;
SAVEPOINT sp;
RELEASE sp;
PRAGMA defer_foreign_keys;
BEGIN;
PRAGMA defer_foreign_keys=ON;
INSERT INTO c10 VALUES (1, 99);
COMMIT;
PRAGMA defer_foreign_keys;
ROLLBACK;
PRAGMA defer_foreign_keys;
