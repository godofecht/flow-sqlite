-- 114_schema_sql_canonical.sql (issue #6): sqlite_schema.sql holds the text
-- sqlite stores. That is "CREATE <kind> " plus the source text from the
-- object's name to the end of the statement: TEMP, IF NOT EXISTS, a schema
-- qualifier and the spelling of the leading keywords are dropped, while
-- spacing, comments and quoted names after that point are kept. Rows come
-- back in creation order, an index made by a UNIQUE or PRIMARY KEY
-- constraint follows its table with sql NULL, and a typeless column takes
-- its constraints.
CREATE TABLE t1(a INTEGER PRIMARY KEY, b TEXT UNIQUE, c);
CREATE   TABLE  "t 2" ( x  ,  y /* c */ , z );
CREATE TABLE IF NOT EXISTS t3(a, b, PRIMARY KEY(a, b)) WITHOUT ROWID;
CREATE TABLE t5(a PRIMARY KEY, b UNIQUE, c, UNIQUE(b, c));
CREATE TEMP TABLE tt(a);
CREATE TEMPORARY TABLE tt2(a UNIQUE);
CREATE TABLE main.t4(a);
CREATE INDEX i1 ON t1(c);
CREATE UNIQUE INDEX IF NOT EXISTS main.i2 ON t1 ( c , b );
create unique index i3 on t5(a,b);
CREATE VIEW v1 AS SELECT a, b FROM t1;
CREATE VIEW IF NOT EXISTS main.v2 AS   SELECT a,   b FROM t1 WHERE c IS NOT NULL ;
CREATE TEMP VIEW tv AS SELECT 1;
CREATE TRIGGER tr1 AFTER INSERT ON t1 BEGIN SELECT 1; END;
CREATE TRIGGER IF NOT EXISTS main.tr2 BEFORE UPDATE OF b ON t1 FOR EACH ROW WHEN new.b IS NULL BEGIN SELECT RAISE(ABORT, 'x');  UPDATE t1 SET c = 1 WHERE a = old.a; END ;
CREATE TEMP TRIGGER ttr AFTER DELETE ON t1 BEGIN SELECT 1; END;
create table lower_kw(a integer primary key autoincrement, b text default 'x' check (b <> ''));
create temp table lower_tmp(a);
CREATE TABLE [br ack](`tick col`, "dq col" INT);
SELECT type, name, tbl_name, rootpage > 0, sql FROM sqlite_master;
SELECT type, name, tbl_name, sql FROM sqlite_temp_master ORDER BY name;
SELECT type, name, tbl_name, sql FROM sqlite_schema ORDER BY name;
SELECT type, name, tbl_name FROM main.sqlite_master WHERE sql IS NULL;
SELECT count(*), typeof(sql), typeof(rootpage), typeof(type) FROM sqlite_master GROUP BY 2,3,4 ORDER BY 2;
-- the objects work under their stored definitions
INSERT INTO t1(b, c) VALUES ('x', 1);
INSERT INTO t1(b, c) VALUES ('x', 2);
INSERT INTO "t 2" VALUES (1, 2, 3);
SELECT x, y, z FROM "t 2";
INSERT INTO [br ack] VALUES ('a', 5);
SELECT `tick col`, "dq col" FROM "br ack";
INSERT INTO tt2 VALUES (1);
INSERT INTO tt2 VALUES (1);
INSERT INTO t5 VALUES (1, 2, 3);
INSERT INTO t5 VALUES (1, 9, 9);
INSERT INTO t5 VALUES (2, 2, 9);
SELECT * FROM v2;
-- a failed statement leaves the temp schema text in place
INSERT INTO nosuch VALUES (1);
SELECT name, sql FROM sqlite_temp_master WHERE type = 'table' ORDER BY name;
-- drops remove rows, later creates append
DROP INDEX i1;
DROP TABLE t5;
SELECT name FROM sqlite_master;
CREATE TABLE t6(a UNIQUE, b NOT NULL DEFAULT 3);
SELECT name, sql FROM sqlite_master;
INSERT INTO t6(a) VALUES (1);
INSERT INTO t6(a) VALUES (1);
SELECT * FROM t6;
ANALYZE;
SELECT name, sql FROM sqlite_master WHERE name LIKE 'sqlite_stat%';
