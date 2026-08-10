-- 38_alter.sql — ALTER TABLE (milestone 11)
-- RENAME TO (index retargeting, autoindex rename, target collision), ADD
-- COLUMN (literal/expr defaults, NOT NULL rules, CHECK, PK/UNIQUE rejection),
-- RENAME COLUMN (index refs stay valid), DROP COLUMN (row rewrite, PK/UNIQUE/
-- only-column rejection). Non-indexed columns only for DROP (sqlite leaves a
-- dangling broken index when an indexed column is dropped; this engine drops
-- the index instead — a documented divergence).
CREATE TABLE t(a INTEGER PRIMARY KEY, b TEXT UNIQUE, c REAL);
CREATE INDEX t_c ON t(c);
INSERT INTO t VALUES (1, 'x', 1.5);
INSERT INTO t VALUES (2, 'y', 2.5);
ALTER TABLE t RENAME TO u;
SELECT * FROM u;
SELECT name, tbl_name FROM sqlite_master WHERE type='index' ORDER BY name;
ALTER TABLE u ADD COLUMN d TEXT DEFAULT 'hi';
SELECT * FROM u;
ALTER TABLE u ADD COLUMN e INTEGER DEFAULT (2+3);
ALTER TABLE u ADD COLUMN e2 INTEGER DEFAULT (1+1);
SELECT * FROM u;
ALTER TABLE u RENAME COLUMN b TO bb;
SELECT * FROM u;
INSERT INTO u VALUES (3, 'z', 3.5, 'q');
SELECT * FROM u;
INSERT INTO u VALUES (4, 'z', 4.5, 'q');
INSERT INTO u VALUES (5, 'w', 5.5, 'q');
SELECT * FROM u;
ALTER TABLE u DROP COLUMN d;
SELECT * FROM u;
SELECT name, tbl_name FROM sqlite_master WHERE type='index' ORDER BY name;
-- error paths (canonicalized on both sides)
ALTER TABLE missing RENAME TO m;
CREATE TABLE v(a);
ALTER TABLE u RENAME TO v;
ALTER TABLE u RENAME TO u;
ALTER TABLE u ADD COLUMN pk INTEGER PRIMARY KEY;
ALTER TABLE u ADD COLUMN uq INTEGER UNIQUE;
ALTER TABLE u ADD COLUMN nn INTEGER NOT NULL;
ALTER TABLE u ADD COLUMN d2 TEXT;
ALTER TABLE u RENAME COLUMN zz TO qq;
ALTER TABLE u RENAME COLUMN a TO bb;
ALTER TABLE u DROP COLUMN a;
ALTER TABLE u DROP COLUMN bb;
ALTER TABLE u DROP COLUMN zz;
ALTER TABLE u ADD COLUMN bad INTEGER DEFAULT (a+1);
SELECT * FROM u;
