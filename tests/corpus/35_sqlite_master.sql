-- 35_sqlite_master.sql — catalog introspection (milestone 9)
-- The sqlite_master pseudo-table exposes tables, views, and indexes with
-- type/name/tbl_name. Queries use explicit ORDER BY so both engines agree
-- on row order; the sql column is engine-specific (sqlite keeps the CREATE
-- text, this engine does not), so it is never selected. sqlite_master
-- itself is reserved and cannot be created or dropped.
CREATE TABLE t(a INTEGER, b TEXT UNIQUE);
CREATE TABLE u(x INTEGER PRIMARY KEY, y TEXT);
CREATE VIEW v1 AS SELECT a, b FROM t;
CREATE INDEX i1 ON t(a);
SELECT type, name, tbl_name FROM sqlite_master ORDER BY type, name;
SELECT name FROM sqlite_master WHERE type = 'index' ORDER BY name;
SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name;
SELECT name FROM sqlite_master WHERE type = 'view' ORDER BY name;
SELECT COUNT(*) FROM sqlite_master;
CREATE TABLE sqlite_master(x);
DROP TABLE sqlite_master;
DROP TABLE t;
SELECT name FROM sqlite_master WHERE type = 'index' ORDER BY name;
SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name;
