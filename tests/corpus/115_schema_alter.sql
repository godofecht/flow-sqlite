-- 115_schema_alter.sql (issue #6): how ALTER TABLE rewrites the stored text.
-- ADD COLUMN and DROP COLUMN edit the column list in place. RENAME COLUMN
-- replaces the column token. RENAME TO writes the new table name
-- double-quoted in the table's own text, in each index's ON clause and in
-- each trigger's ON clause. With PRAGMA legacy_alter_table = ON, the default
-- of the pinned build, views and trigger bodies keep the old name; with it
-- OFF they follow the rename. VACUUM renumbers the catalog: tables first,
-- each followed by its constraint indexes, then the other objects.
CREATE TABLE t(a INTEGER PRIMARY KEY, b TEXT UNIQUE, c INT DEFAULT 5, d);
CREATE INDEX tc ON t(c);
CREATE INDEX  tc2  ON  t ( c , b ) ;
CREATE TABLE other(x, y, z);
CREATE VIEW v AS SELECT x, y FROM other;
CREATE TRIGGER tr AFTER INSERT ON t BEGIN UPDATE other SET y = new.a WHERE x = new.a; END;
PRAGMA legacy_alter_table;
ALTER TABLE t ADD COLUMN e TEXT DEFAULT 'x';
SELECT type, name, tbl_name, sql FROM sqlite_master;
ALTER TABLE t ADD f;
SELECT sql FROM sqlite_master WHERE name = 't';
ALTER TABLE t RENAME COLUMN d TO dd;
SELECT sql FROM sqlite_master WHERE name = 't';
ALTER TABLE t DROP COLUMN f;
SELECT sql FROM sqlite_master WHERE name = 't';
ALTER TABLE t DROP COLUMN e;
SELECT sql FROM sqlite_master WHERE name = 't';
ALTER TABLE t RENAME TO t2;
SELECT type, name, tbl_name, sql FROM sqlite_master;
INSERT INTO t2(b) VALUES ('one');
SELECT * FROM t2;
ALTER TABLE t2 RENAME TO "t 3";
SELECT type, name, tbl_name, sql FROM sqlite_master;
INSERT INTO "t 3"(b) VALUES ('two');
INSERT INTO "t 3"(b) VALUES ('two');
SELECT * FROM "t 3";
ALTER TABLE other RENAME COLUMN z TO "z z";
SELECT sql FROM sqlite_master WHERE name = 'other';
CREATE TABLE w(x, y);
ALTER TABLE w RENAME TO sqlite_w;
ALTER TABLE w RENAME TO other;
ALTER TABLE w RENAME TO tc;
ALTER TABLE w RENAME TO w2;
SELECT name, sql FROM sqlite_master WHERE type = 'table' ORDER BY name;
VACUUM;
SELECT type, name, tbl_name, sql FROM sqlite_master;
-- legacy_alter_table = OFF: views and trigger bodies follow a table rename
PRAGMA legacy_alter_table = OFF;
CREATE TABLE p(a INTEGER PRIMARY KEY, b);
CREATE TABLE q(x);
CREATE VIEW pv AS SELECT a, b FROM p WHERE a > 0;
CREATE TRIGGER qt AFTER INSERT ON q BEGIN INSERT INTO p(b) VALUES (new.x); UPDATE p SET b = b WHERE a = 0; END;
CREATE TRIGGER pt AFTER DELETE ON p BEGIN DELETE FROM q; END;
ALTER TABLE p RENAME TO p2;
SELECT type, name, tbl_name, sql FROM sqlite_master WHERE name IN ('p2', 'pv', 'qt', 'pt', 'q') ORDER BY name;
INSERT INTO q VALUES (7);
SELECT * FROM pv;
