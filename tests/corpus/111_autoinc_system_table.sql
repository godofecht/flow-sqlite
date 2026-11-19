-- 111_autoinc_system_table.sql (issue #4): sqlite_sequence is a system
-- table. It can be read and written with DML and seen through a view, and
-- it cannot be indexed, altered, dropped, re-created or given a trigger.
-- The same restrictions hold for sqlite_master and sqlite_stat1.
CREATE TABLE t(id INTEGER PRIMARY KEY AUTOINCREMENT, v);
INSERT INTO t(v) VALUES (1);
CREATE INDEX sx ON sqlite_sequence(name);
CREATE UNIQUE INDEX sx2 ON sqlite_master(name);
CREATE TRIGGER strg AFTER INSERT ON sqlite_sequence BEGIN SELECT 1; END;
CREATE TRIGGER strg2 AFTER INSERT ON sqlite_master BEGIN SELECT 1; END;
ALTER TABLE sqlite_sequence RENAME TO foo;
ALTER TABLE sqlite_sequence ADD COLUMN extra;
ALTER TABLE sqlite_sequence RENAME COLUMN seq TO s2;
ALTER TABLE sqlite_sequence DROP COLUMN seq;
ALTER TABLE sqlite_master RENAME TO foo;
ALTER TABLE t RENAME TO sqlite_foo;
DROP TABLE sqlite_sequence;
DROP TABLE sqlite_master;
CREATE TABLE sqlite_sequence(a,b);
CREATE VIEW vs AS SELECT * FROM sqlite_sequence;
SELECT * FROM vs;
ANALYZE;
CREATE INDEX sx3 ON sqlite_stat1(tbl);
ALTER TABLE sqlite_stat1 RENAME TO foo;
CREATE TRIGGER strg3 AFTER INSERT ON sqlite_stat1 BEGIN SELECT 1; END;
SELECT type, name, tbl_name FROM sqlite_master ORDER BY name;
PRAGMA table_info(sqlite_sequence);
