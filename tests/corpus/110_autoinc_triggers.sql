-- 110_autoinc_triggers.sql (issue #4): the counter registers belong to the
-- top-level statement. An AUTOINCREMENT table that a trigger could insert
-- into gets its sqlite_sequence row (seq 0) even when the trigger never
-- fires, for INSERT, UPDATE and DELETE statements alike; a trigger inserting
-- into its own table shares the counter with the outer INSERT; BEFORE
-- trigger RAISE(IGNORE) consumes nothing; RAISE(ABORT) writes nothing.
-- Ordinary rowid tables keep sqlite's max(rowid)+1 rule, so rowids freed at
-- the top are reused and a negative-only table continues from its largest.
CREATE TABLE a(x);
CREATE TABLE log(id INTEGER PRIMARY KEY AUTOINCREMENT, m);
CREATE TABLE log2(id INTEGER PRIMARY KEY AUTOINCREMENT, m);
CREATE TRIGGER tr1 AFTER INSERT ON a WHEN new.x > 100 BEGIN INSERT INTO log(m) VALUES (new.x); END;
CREATE TRIGGER tr2 AFTER DELETE ON a BEGIN INSERT INTO log2(m) VALUES (old.x); END;
INSERT INTO a VALUES (1);
SELECT 'never-fired', * FROM sqlite_sequence;
UPDATE a SET x = 2;
SELECT 'update', * FROM sqlite_sequence;
DELETE FROM a WHERE x = 77;
SELECT 'delete-none', * FROM sqlite_sequence;
INSERT INTO a VALUES (200),(300);
SELECT 'fired', * FROM sqlite_sequence;
DELETE FROM a;
SELECT 'deleted', * FROM sqlite_sequence ORDER BY name;
SELECT * FROM log2;
CREATE TABLE p(id INTEGER PRIMARY KEY, v);
INSERT INTO p(v) VALUES (1),(2),(3);
INSERT INTO p VALUES (-3, 'n');
DELETE FROM p WHERE id > 0;
INSERT INTO p(v) VALUES (4);
SELECT * FROM p;
DELETE FROM p;
INSERT INTO p(v) VALUES (5);
SELECT * FROM p;
INSERT INTO p VALUES (10, 6);
DELETE FROM p WHERE id = 10;
INSERT INTO p(v) VALUES (7);
SELECT * FROM p;
-- self-insert trigger shares the counter
CREATE TABLE s(id INTEGER PRIMARY KEY AUTOINCREMENT, v);
CREATE TRIGGER s_ai AFTER INSERT ON s WHEN new.v = 'x' BEGIN INSERT INTO s(v) VALUES ('child'); END;
INSERT INTO s(v) VALUES ('x');
SELECT * FROM s;
SELECT 'self', * FROM sqlite_sequence WHERE name = 's';
INSERT INTO s(v) VALUES ('x'),('y'),('x');
SELECT * FROM s;
SELECT 'self2', * FROM sqlite_sequence WHERE name = 's';
CREATE TRIGGER s_bi BEFORE INSERT ON s WHEN new.v = 'b' BEGIN INSERT INTO s(v) VALUES ('before-child'); END;
INSERT INTO s(v) VALUES ('b');
SELECT * FROM s;
SELECT 'self3', * FROM sqlite_sequence WHERE name = 's';
CREATE TRIGGER s_ig BEFORE INSERT ON s WHEN new.v = 'skip' BEGIN SELECT RAISE(IGNORE); END;
INSERT INTO s(v) VALUES ('skip'),('keep');
SELECT id, v FROM s WHERE v = 'keep';
SELECT 'self4', * FROM sqlite_sequence WHERE name = 's';
CREATE TRIGGER s_ab AFTER INSERT ON s WHEN new.v = 'boom' BEGIN SELECT RAISE(ABORT, 'boom'); END;
INSERT INTO s(v) VALUES ('ok1'),('boom');
SELECT 'self5', * FROM sqlite_sequence WHERE name = 's';
INSERT INTO s(v) VALUES ('ok2');
SELECT id, v FROM s WHERE v LIKE 'ok%';
