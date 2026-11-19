-- 119_fk_replace.sql (issue #3): INSERT OR REPLACE and UPDATE OR REPLACE on a
-- parent row delete the conflicting row, so the ON DELETE action of every
-- foreign key that references it runs: CASCADE removes the children, SET NULL
-- and SET DEFAULT rewrite them, RESTRICT refuses the replace. The replaced
-- row's key may come back with the new row; NO ACTION is settled when the
-- statement ends.
PRAGMA foreign_keys = ON;
CREATE TABLE p(id INTEGER PRIMARY KEY, code TEXT UNIQUE, v INT);
CREATE TABLE cc(id INTEGER PRIMARY KEY, pid INT REFERENCES p(id) ON DELETE CASCADE ON UPDATE CASCADE);
CREATE TABLE cn(id INTEGER PRIMARY KEY, pid INT REFERENCES p(id) ON DELETE SET NULL ON UPDATE SET NULL);
CREATE TABLE cr(id INTEGER PRIMARY KEY, pid INT REFERENCES p(id) ON DELETE RESTRICT);
CREATE TABLE cd(id INTEGER PRIMARY KEY, pid INT DEFAULT 99 REFERENCES p(id) ON DELETE SET DEFAULT);
INSERT INTO p VALUES (1,'a',1),(2,'b',2),(3,'c',3),(99,'z',0);
INSERT INTO cc VALUES (1,1),(2,2);
INSERT INTO cn VALUES (1,1),(2,2);
INSERT INTO cd VALUES (1,3);
-- REPLACE on parent PK: delete action runs
INSERT OR REPLACE INTO p VALUES (1,'a2',10);
SELECT * FROM p ORDER BY id;
SELECT * FROM cc ORDER BY id;
SELECT * FROM cn ORDER BY id;
-- REPLACE via unique index conflict
INSERT OR REPLACE INTO p VALUES (5,'b',20);
SELECT * FROM p ORDER BY id;
SELECT * FROM cc ORDER BY id;
SELECT * FROM cn ORDER BY id;
REPLACE INTO p VALUES (3,'c3',30);
SELECT * FROM cd ORDER BY id;
INSERT INTO cr VALUES (1,5);
INSERT OR REPLACE INTO p VALUES (5,'e',50);
SELECT * FROM p ORDER BY id;
SELECT * FROM cr;
-- UPDATE OR REPLACE
UPDATE OR REPLACE p SET code='zz' WHERE id=99;
UPDATE OR REPLACE p SET id=2 WHERE id=5;
SELECT * FROM p ORDER BY id;
SELECT * FROM cr;
