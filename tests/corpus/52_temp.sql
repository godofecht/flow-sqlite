-- TEMP tables & schema-qualified names (milestone 22): CREATE TEMP TABLE /
-- CREATE TABLE temp.x, unqualified temp-first resolution, main./temp. pins,
-- same-name coexistence, temp indexes/views/triggers, sqlite_temp_master,
-- IF NOT EXISTS / DROP IF EXISTS, and temp-table transactions —
-- byte-for-byte vs sqlite3.
-- temp tables shadow main tables for unqualified references
CREATE TEMP TABLE t(a INTEGER);
INSERT INTO t VALUES (1), (2);
SELECT * FROM t;
-- a main table may share the name; unqualified still finds temp
CREATE TABLE t(b TEXT);
INSERT INTO t VALUES ('main');
SELECT * FROM t;
SELECT * FROM temp.t;
SELECT * FROM main.t;
-- schema-qualified creation
CREATE TABLE temp.q(x INTEGER);
INSERT INTO temp.q VALUES (9);
SELECT * FROM q;
SELECT * FROM temp.q;
SELECT * FROM main.q;
-- DROP TABLE with a schema pin drops only that schema's table
DROP TABLE temp.t;
SELECT * FROM main.t;
SELECT * FROM t;
DROP TABLE t;
SELECT count(*) FROM sqlite_master WHERE name = 't';
-- TEMPORARY keyword and IF NOT EXISTS
CREATE TEMPORARY TABLE tt(a INTEGER PRIMARY KEY);
INSERT INTO tt VALUES (1), (2);
CREATE TEMP TABLE IF NOT EXISTS tt(b TEXT);
SELECT count(*) FROM sqlite_temp_master WHERE name = 'tt';
CREATE TABLE IF NOT EXISTS tt(c TEXT);
SELECT count(*) FROM sqlite_master WHERE name = 'tt';
-- DROP ... IF EXISTS
DROP TABLE IF EXISTS tt;
DROP TABLE IF EXISTS nope;
DROP VIEW IF EXISTS nope;
DROP INDEX IF EXISTS nope;
SELECT count(*) FROM sqlite_temp_master WHERE name = 'tt';
-- temp indexes: uniqueness enforced, dropable, schema-pinned
CREATE TEMP TABLE k(a INTEGER, b TEXT);
CREATE UNIQUE INDEX ki ON k(a);
INSERT INTO k VALUES (1, 'one');
INSERT INTO k VALUES (1, 'uno');
INSERT INTO k VALUES (2, 'two');
SELECT * FROM k ORDER BY a;
DROP INDEX temp.ki;
INSERT INTO k VALUES (2, 'dos');
SELECT count(*) FROM k;
-- a same-named main index may coexist
CREATE TABLE k2(a INTEGER);
CREATE UNIQUE INDEX ki ON k2(a);
INSERT INTO k2 VALUES (5);
SELECT * FROM k2;
SELECT name FROM sqlite_temp_master WHERE name = 'ki';
SELECT name FROM sqlite_master WHERE name = 'ki';
-- temp views, referenced unqualified and via temp.
CREATE TEMP TABLE v1(a INTEGER, b TEXT);
INSERT INTO v1 VALUES (1, 'one'), (2, 'two'), (3, 'three');
CREATE TEMP VIEW vv AS SELECT a, b || '!' AS bb FROM v1 WHERE a >= 2;
SELECT * FROM vv;
SELECT * FROM temp.vv;
SELECT * FROM main.vv;
CREATE VIEW vv AS SELECT a FROM v1;
SELECT * FROM vv;
SELECT name FROM sqlite_temp_master WHERE type = 'view';
-- temp triggers fire on temp tables and roll back with them
CREATE TEMP TABLE log(x INTEGER);
CREATE TEMP TABLE src(a INTEGER PRIMARY KEY);
CREATE TEMP TRIGGER src_tr AFTER INSERT ON src BEGIN INSERT INTO log VALUES (NEW.a); END;
INSERT INTO src VALUES (10), (20);
SELECT * FROM log;
DELETE FROM log;
BEGIN;
INSERT INTO src VALUES (30);
INSERT INTO log VALUES (99);
ROLLBACK;
SELECT * FROM log;
SELECT * FROM src;
DROP TRIGGER src_tr;
INSERT INTO src VALUES (40);
SELECT count(*) FROM log;
-- sqlite_temp_master vs sqlite_master listings
CREATE TEMP TABLE tm(x INTEGER);
CREATE TABLE m1(y INTEGER);
CREATE TEMP VIEW tm_v AS SELECT 1;
SELECT type, name FROM sqlite_temp_master ORDER BY name;
SELECT type, name FROM sqlite_master ORDER BY name;
-- temp tables are transactional
CREATE TEMP TABLE tx(a INTEGER);
INSERT INTO tx VALUES (1);
BEGIN;
INSERT INTO tx VALUES (2);
ROLLBACK;
SELECT * FROM tx;
BEGIN;
INSERT INTO tx VALUES (3);
COMMIT;
SELECT * FROM tx;
-- a failed statement inside a tx rolls back only itself (temp included)
BEGIN;
INSERT INTO tx VALUES (4);
INSERT INTO tx VALUES (3), (5);
SELECT * FROM tx;
ROLLBACK;
SELECT * FROM tx;
-- ALTER on a temp table
CREATE TEMP TABLE w(x INTEGER);
INSERT INTO w VALUES (1);
ALTER TABLE w ADD COLUMN y TEXT;
UPDATE w SET y = 'zz' WHERE x = 1;
SELECT * FROM w;
ALTER TABLE temp.w RENAME TO w2;
SELECT * FROM w2;
DROP TABLE w2;
-- qualified DML targets
CREATE TEMP TABLE dm(a INTEGER);
CREATE TABLE dm(b TEXT);
INSERT INTO temp.dm VALUES (7);
INSERT INTO main.dm VALUES ('seven');
SELECT * FROM dm;
SELECT * FROM temp.dm;
SELECT * FROM main.dm;
UPDATE temp.dm SET a = 8;
DELETE FROM main.dm;
SELECT * FROM dm;
SELECT * FROM main.dm;
