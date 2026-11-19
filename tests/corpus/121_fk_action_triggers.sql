-- 121_fk_action_triggers.sql (issue #3): rows a foreign key action changes
-- run the child table's triggers: BEFORE and AFTER DELETE for ON DELETE
-- CASCADE, BEFORE and AFTER UPDATE (with the UPDATE OF column filter) for
-- CASCADE, SET NULL and SET DEFAULT. The actions run newest constraint
-- first. total_changes() counts the rows the actions change, changes() does
-- not. A trigger that raises stops the parent statement. DROP TABLE runs no
-- triggers.
PRAGMA foreign_keys = ON;
CREATE TABLE p(id INTEGER PRIMARY KEY, code TEXT UNIQUE, v INT);
CREATE TABLE cc(id INTEGER PRIMARY KEY, pid INT REFERENCES p(id) ON DELETE CASCADE ON UPDATE CASCADE, note TEXT);
CREATE TABLE cn(id INTEGER PRIMARY KEY, pc TEXT REFERENCES p(code) ON DELETE SET NULL ON UPDATE SET NULL);
CREATE TABLE cd(id INTEGER PRIMARY KEY, pid INT DEFAULT 99 REFERENCES p(id) ON DELETE SET DEFAULT);
CREATE TABLE log(n INTEGER PRIMARY KEY AUTOINCREMENT, what TEXT);
CREATE TRIGGER cc_bd BEFORE DELETE ON cc BEGIN INSERT INTO log(what) VALUES ('cc_bd ' || old.id || ' ' || old.pid); END;
CREATE TRIGGER cc_ad AFTER DELETE ON cc BEGIN INSERT INTO log(what) VALUES ('cc_ad ' || old.id); END;
CREATE TRIGGER cc_bu BEFORE UPDATE ON cc BEGIN INSERT INTO log(what) VALUES ('cc_bu ' || old.pid || '->' || new.pid); END;
CREATE TRIGGER cc_au AFTER UPDATE OF pid ON cc BEGIN INSERT INTO log(what) VALUES ('cc_au ' || old.pid || '->' || new.pid); END;
CREATE TRIGGER cc_an AFTER UPDATE OF note ON cc BEGIN INSERT INTO log(what) VALUES ('cc_an'); END;
CREATE TRIGGER cn_au AFTER UPDATE ON cn BEGIN INSERT INTO log(what) VALUES ('cn_au ' || ifnull(old.pc,'null') || '->' || ifnull(new.pc,'null')); END;
CREATE TRIGGER cd_au AFTER UPDATE ON cd BEGIN INSERT INTO log(what) VALUES ('cd_au ' || old.pid || '->' || new.pid); END;
INSERT INTO p VALUES (1,'a',1),(2,'b',2),(3,'c',3),(99,'z',0);
INSERT INTO cc VALUES (1,1,'x'),(2,1,'y'),(3,2,'z');
INSERT INTO cn VALUES (1,'a'),(2,'b');
INSERT INTO cd VALUES (1,3);
SELECT changes(), total_changes();
DELETE FROM p WHERE id = 1;
SELECT changes(), total_changes();
SELECT * FROM log ORDER BY n;
DELETE FROM log;
UPDATE p SET id = 20 WHERE id = 2;
SELECT * FROM cc ORDER BY id;
SELECT * FROM log ORDER BY n;
DELETE FROM log;
UPDATE p SET code = 'bb' WHERE code = 'b';
SELECT * FROM log ORDER BY n;
DELETE FROM log;
DELETE FROM p WHERE id = 3;
SELECT * FROM cd; SELECT * FROM log ORDER BY n;
DELETE FROM log;
-- trigger that blocks the cascade
CREATE TRIGGER cc_stop BEFORE DELETE ON cc WHEN old.note = 'stop' BEGIN SELECT RAISE(ABORT, 'no way'); END;
INSERT INTO p VALUES (7,'g',0);
INSERT INTO cc VALUES (10,7,'stop');
DELETE FROM p WHERE id = 7;
SELECT * FROM p WHERE id = 7; SELECT * FROM cc WHERE id = 10;
-- ON DELETE CASCADE with DROP TABLE: triggers do not fire
DELETE FROM log;
DROP TABLE p;
SELECT * FROM log;
