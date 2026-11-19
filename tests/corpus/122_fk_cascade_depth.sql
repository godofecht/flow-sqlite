-- 122_fk_cascade_depth.sql (issue #3): a cascade runs depth first. Each
-- child row's BEFORE trigger, then the rows below it, then its AFTER trigger.
-- The trigger writes and the cascade share the statement's transaction.
PRAGMA foreign_keys = ON;
CREATE TABLE a(id INTEGER PRIMARY KEY);
CREATE TABLE b(id INTEGER PRIMARY KEY, aid INT REFERENCES a(id) ON DELETE CASCADE);
CREATE TABLE c(id INTEGER PRIMARY KEY, bid INT REFERENCES b(id) ON DELETE CASCADE);
CREATE TABLE d(id INTEGER PRIMARY KEY, bid INT REFERENCES b(id) ON DELETE SET NULL);
CREATE TABLE log(n INTEGER PRIMARY KEY AUTOINCREMENT, what TEXT);
CREATE TRIGGER b_bd BEFORE DELETE ON b BEGIN INSERT INTO log(what) VALUES ('b_bd ' || old.id); END;
CREATE TRIGGER b_ad AFTER DELETE ON b BEGIN INSERT INTO log(what) VALUES ('b_ad ' || old.id); END;
CREATE TRIGGER c_bd BEFORE DELETE ON c BEGIN INSERT INTO log(what) VALUES ('c_bd ' || old.id); END;
CREATE TRIGGER c_ad AFTER DELETE ON c BEGIN INSERT INTO log(what) VALUES ('c_ad ' || old.id); END;
CREATE TRIGGER d_au AFTER UPDATE ON d BEGIN INSERT INTO log(what) VALUES ('d_au ' || old.id || ' ' || ifnull(new.bid, 'null')); END;
INSERT INTO a VALUES (1), (2);
INSERT INTO b VALUES (10, 1), (11, 1), (20, 2);
INSERT INTO c VALUES (100, 10), (101, 10), (110, 11), (200, 20);
INSERT INTO d VALUES (1000, 10), (1001, 20);
DELETE FROM a WHERE id = 1;
SELECT * FROM log ORDER BY n;
SELECT count(*) FROM b; SELECT count(*) FROM c; SELECT * FROM d;
SELECT total_changes();
-- the trigger writes land in the same transaction as the cascade
BEGIN;
DELETE FROM a;
SELECT count(*) FROM log;
ROLLBACK;
SELECT count(*) FROM log; SELECT count(*) FROM b;
-- INSTEAD of a cascade, a failing BEFORE trigger undoes the whole statement
CREATE TRIGGER c_stop BEFORE DELETE ON c WHEN old.id = 200 BEGIN SELECT RAISE(FAIL, 'stop'); END;
DELETE FROM a WHERE id = 2;
SELECT count(*) FROM a; SELECT count(*) FROM b; SELECT count(*) FROM c;
