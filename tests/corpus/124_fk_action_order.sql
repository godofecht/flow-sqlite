-- 124_fk_action_order.sql (issue #3): the order of events for statements that
-- touch several parent rows. For each row sqlite deletes or updates it, runs
-- the foreign key actions on the children (newest constraint first, a
-- self-referencing cascade depth first), then fires the AFTER triggers of the
-- parent row. DELETE ... RETURNING and UPDATE of every row follow the same order.
PRAGMA foreign_keys = ON;
CREATE TABLE p(id INTEGER PRIMARY KEY, v INT);
CREATE TABLE c1(id INTEGER PRIMARY KEY, pid INT REFERENCES p(id) ON DELETE CASCADE ON UPDATE CASCADE);
CREATE TABLE c2(id INTEGER PRIMARY KEY, pid INT REFERENCES p(id) ON DELETE SET NULL ON UPDATE SET NULL);
CREATE TABLE tree(id INTEGER PRIMARY KEY, up INT REFERENCES tree(id) ON DELETE CASCADE);
CREATE TABLE log(n INTEGER PRIMARY KEY AUTOINCREMENT, what TEXT);
CREATE TRIGGER p_ad AFTER DELETE ON p BEGIN INSERT INTO log(what) VALUES ('p_ad ' || old.id || ' c1=' || (SELECT count(*) FROM c1 WHERE pid = old.id)); END;
CREATE TRIGGER p_au AFTER UPDATE ON p BEGIN INSERT INTO log(what) VALUES ('p_au ' || old.id || '->' || new.id || ' c1=' || (SELECT count(*) FROM c1 WHERE pid = new.id)); END;
CREATE TRIGGER c1_ad AFTER DELETE ON c1 BEGIN INSERT INTO log(what) VALUES ('c1_ad ' || old.id); END;
CREATE TRIGGER c1_au AFTER UPDATE ON c1 BEGIN INSERT INTO log(what) VALUES ('c1_au ' || old.id || ' ' || old.pid || '->' || new.pid); END;
CREATE TRIGGER c2_au AFTER UPDATE ON c2 BEGIN INSERT INTO log(what) VALUES ('c2_au ' || old.id); END;
CREATE TRIGGER t_ad AFTER DELETE ON tree BEGIN INSERT INTO log(what) VALUES ('t_ad ' || old.id); END;
INSERT INTO p VALUES (1,1),(2,2),(3,3);
INSERT INTO c1 VALUES (11,1),(12,1),(21,2),(31,3);
INSERT INTO c2 VALUES (101,1),(102,2),(103,3);
UPDATE p SET id = id + 10;
SELECT * FROM log ORDER BY n;
SELECT * FROM c1 ORDER BY id; SELECT * FROM c2 ORDER BY id;
DELETE FROM log;
DELETE FROM p WHERE id < 13;
SELECT * FROM log ORDER BY n;
SELECT * FROM c1 ORDER BY id; SELECT * FROM c2 ORDER BY id;
DELETE FROM log;
INSERT INTO tree VALUES (1,NULL),(2,1),(3,1),(4,2),(5,4);
DELETE FROM tree WHERE id = 1;
SELECT * FROM log ORDER BY n;
SELECT count(*) FROM tree;
DELETE FROM log;
INSERT INTO p VALUES (50,5),(51,5);
INSERT INTO c1 VALUES (500,50),(510,51);
DELETE FROM p WHERE v = 5 RETURNING id;
SELECT * FROM log ORDER BY n;
SELECT total_changes() > 0, changes();
