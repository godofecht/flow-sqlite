-- 118_fk_prepare_drop.sql (issue #3): what sqlite decides before any row is
-- looked at, and what DROP TABLE does with foreign keys on.
-- A parent UPDATE that leaves a constraint's parent columns unchanged does
-- not touch that constraint. Any INSERT or DELETE on a child whose parent
-- table is missing fails with "no such table", as does an UPDATE that sets
-- the child column; a parent key that is not unique is "foreign key
-- mismatch". DROP TABLE on a parent runs an implicit DELETE: CASCADE and
-- SET NULL apply, an immediate violation keeps the table, and triggers do
-- not fire.
PRAGMA foreign_keys = ON;
CREATE TABLE p(id INTEGER PRIMARY KEY, code TEXT UNIQUE, a INT, b INT, note, UNIQUE(a, b));
CREATE TABLE c2(id INTEGER PRIMARY KEY, pcode TEXT REFERENCES p(code) ON DELETE SET NULL ON UPDATE SET NULL);
CREATE TABLE c3(id INTEGER PRIMARY KEY, x INT, y INT, FOREIGN KEY(x, y) REFERENCES p(a, b) ON DELETE RESTRICT ON UPDATE NO ACTION);
INSERT INTO p VALUES (1, 'one', 10, 20, 'n1'), (2, 'two', 30, 40, 'n2');
INSERT INTO c2 VALUES (1, 'one'), (2, 'two');
INSERT INTO c3 VALUES (1, 10, 20);
UPDATE p SET note = 'changed' WHERE id = 1;
UPDATE p SET code = 'uno' WHERE id = 1;
SELECT * FROM c2;
UPDATE p SET a = 10, b = 20 WHERE id = 1;
UPDATE p SET a = 11 WHERE id = 1;
UPDATE p SET id = 7 WHERE id = 1;
SELECT * FROM p;
-- missing parent table
CREATE TABLE orphan(x REFERENCES nosuch(y), z);
INSERT INTO orphan VALUES (NULL, 1);
INSERT INTO orphan VALUES (1, 1);
PRAGMA foreign_keys = OFF;
INSERT INTO orphan VALUES (NULL, 1), (5, 2);
PRAGMA foreign_keys = ON;
UPDATE orphan SET z = 9;
UPDATE orphan SET x = 9;
DELETE FROM orphan WHERE z = 9;
SELECT * FROM orphan;
PRAGMA foreign_key_check(orphan);
-- mismatched parent key
CREATE TABLE mism(x REFERENCES p(note), z);
INSERT INTO mism VALUES (NULL, 1);
UPDATE mism SET z = 2;
DELETE FROM mism;
CREATE TABLE cnt(x, y, FOREIGN KEY(x) REFERENCES p(a, b));
CREATE TABLE cnt2(x, y, FOREIGN KEY(x, y) REFERENCES p(a));
DROP TABLE mism;
DROP TABLE orphan;
-- DROP TABLE of a parent
CREATE TABLE log(m);
CREATE TRIGGER p_bd BEFORE DELETE ON p BEGIN INSERT INTO log VALUES ('deleted ' || old.id); END;
DROP TABLE p;
SELECT count(*) FROM p;
DELETE FROM c3;
DROP TABLE p;
SELECT count(*) FROM log;
SELECT * FROM c2;
SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name;
INSERT INTO c2 VALUES (3, NULL);
INSERT INTO c2 VALUES (4, 'x');
-- deferred violation left by a DROP is reported at COMMIT
CREATE TABLE dp(id INTEGER PRIMARY KEY);
CREATE TABLE dc(pid REFERENCES dp DEFERRABLE INITIALLY DEFERRED);
INSERT INTO dp VALUES (1);
INSERT INTO dc VALUES (1);
BEGIN;
DROP TABLE dp;
COMMIT;
CREATE TABLE dp(id INTEGER PRIMARY KEY);
INSERT INTO dp VALUES (1);
COMMIT;
SELECT * FROM dc;
-- an immediate NO ACTION check is settled when the statement ends: a child
-- row that another constraint's CASCADE removed no longer violates it
CREATE TABLE np(id INTEGER PRIMARY KEY, a INT, b INT, UNIQUE(a, b));
CREATE TABLE nc(id INTEGER PRIMARY KEY, x INT, y INT, FOREIGN KEY(x, y) REFERENCES np(a, b) ON DELETE CASCADE, FOREIGN KEY(id) REFERENCES np);
CREATE TABLE nk(id INTEGER PRIMARY KEY REFERENCES np);
INSERT INTO np VALUES (1, 10, 20), (2, 30, 40), (3, 50, 60);
INSERT INTO nc VALUES (1, 10, 20), (2, 30, 40);
INSERT INTO nk VALUES (3);
DELETE FROM np WHERE id = 2;
SELECT * FROM nc;
DELETE FROM np WHERE id = 3;
SELECT count(*) FROM np;
UPDATE np SET id = id + 10 WHERE id = 3;
UPDATE np SET id = 4 - id WHERE id IN (1, 3);
SELECT id FROM np ORDER BY id;
DROP TABLE np;
SELECT count(*) FROM np;
DELETE FROM nk;
DROP TABLE np;
SELECT * FROM nc;
