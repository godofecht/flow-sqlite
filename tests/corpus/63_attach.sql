-- ATTACH / multi-database support with schema-qualified name resolution.
-- Cross-database references, per-schema catalogs, view/trigger schema
-- pinning (DbFixer semantics), and DETACH. PRAGMA database_list is excluded:
-- sqlite resolves file paths to absolute while flow keeps the open path, and
-- the harness runs sqlite on :memory: (empty main path) vs flow on repl.db.
ATTACH 'a63_aux.db' AS aux;
CREATE TABLE main.t(a INTEGER);
CREATE TABLE aux.u(b TEXT);
INSERT INTO t VALUES (1);
INSERT INTO aux.u VALUES ('x'), ('y');
SELECT * FROM t;
SELECT * FROM aux.u;
SELECT * FROM main.t, aux.u ORDER BY a, b;
SELECT t.a, u.b FROM t, u WHERE t.a = 1;
SELECT aux.u.b FROM aux.u ORDER BY b DESC;
SELECT count(*) FROM aux.u;
UPDATE aux.u SET b = 'z' WHERE b = 'x';
SELECT * FROM aux.u ORDER BY b;
DELETE FROM aux.u WHERE b = 'y';
SELECT * FROM aux.u;
INSERT INTO main.t SELECT 2;
SELECT * FROM t ORDER BY a;
-- schema-qualified DDL
CREATE TABLE aux.p(id INTEGER PRIMARY KEY, v TEXT);
CREATE INDEX aux.pv ON p(v);
INSERT INTO aux.p VALUES (1, 'one'), (2, 'two');
PRAGMA aux.table_info(p);
PRAGMA aux.index_list(p);
SELECT id, v FROM aux.p WHERE v = 'two';
SELECT name, type FROM aux.sqlite_schema ORDER BY name;
SELECT name FROM main.sqlite_master ORDER BY name;
-- unqualified sqlite_master resolves to main
SELECT name FROM sqlite_master ORDER BY name;
-- views: unqualified refs pin to the view's own schema
CREATE VIEW aux.av AS SELECT * FROM p WHERE id > 1;
SELECT * FROM aux.av;
CREATE VIEW main.mv AS SELECT * FROM t WHERE a = 1;
SELECT * FROM mv;
-- views may not cross databases (explicit qualifier mismatch)
CREATE VIEW bad1 AS SELECT * FROM aux.u;
CREATE VIEW bad2 AS SELECT * FROM aux.nosuch;
SELECT * FROM bad2;
-- temp views may reference anything
CREATE TEMP VIEW tv AS SELECT * FROM aux.u;
SELECT * FROM tv;
-- triggers: ON table resolves within the trigger's schema
CREATE TRIGGER aux.atr AFTER INSERT ON p BEGIN SELECT 1; END;
CREATE TRIGGER aux.atr2 AFTER INSERT ON aux.p BEGIN SELECT 1; END;
SELECT name FROM aux.sqlite_schema WHERE type = 'trigger' ORDER BY name;
-- triggers may not reference other databases in ON or body
CREATE TRIGGER bad_tr AFTER INSERT ON aux.u BEGIN SELECT 1; END;
CREATE TRIGGER bad_tr2 AFTER INSERT ON p BEGIN SELECT * FROM t; END;
-- DETACH
DETACH aux;
SELECT * FROM aux.u;
PRAGMA aux.table_info(p);
SELECT * FROM t;
