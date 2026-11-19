-- 113_autoinc_constraints.sql (issue #4): failed and skipped inserts on an
-- AUTOINCREMENT table when the constraint is NOT NULL or CHECK. OR IGNORE
-- skips the row after its rowid was allocated, so the rowid is consumed.
-- OR REPLACE stores the DEFAULT of a NOT NULL column and still fails a
-- CHECK. OR FAIL keeps the earlier rows and leaves seq. A CHECK whose
-- result is NULL passes. BEFORE INSERT triggers run ahead of the checks.
CREATE TABLE t(id INTEGER PRIMARY KEY AUTOINCREMENT, v TEXT, n INT NOT NULL DEFAULT 7, c INT CHECK (c < 10), m INT NOT NULL);
INSERT OR IGNORE INTO t(v, n, m) VALUES ('a', NULL, 1);
INSERT OR IGNORE INTO t(v, c, m) VALUES ('b', 50, 1);
INSERT OR IGNORE INTO t(v, m) VALUES ('c', 1), ('d', NULL), ('e', 1);
SELECT * FROM t;
SELECT * FROM sqlite_sequence;
INSERT OR REPLACE INTO t(v, n, m) VALUES ('f', NULL, 1);
INSERT OR REPLACE INTO t(v, m) VALUES ('g', NULL);
INSERT OR REPLACE INTO t(v, c, m) VALUES ('h', 50, 1);
SELECT * FROM t;
SELECT * FROM sqlite_sequence;
INSERT OR FAIL INTO t(v, m) VALUES ('i', 1), ('j', NULL), ('k', 1);
SELECT * FROM t;
SELECT * FROM sqlite_sequence;
INSERT INTO t(v, m) VALUES ('l', 1);
SELECT max(id) FROM t;
CREATE TABLE p(id INTEGER PRIMARY KEY, n INT NOT NULL DEFAULT 3, m INT NOT NULL);
INSERT OR IGNORE INTO p(n, m) VALUES (NULL, 1), (1, 1), (1, NULL);
INSERT OR REPLACE INTO p(n, m) VALUES (NULL, 2);
INSERT OR REPLACE INTO p(n, m) VALUES (2, NULL);
SELECT * FROM p;
SELECT * FROM p;
SELECT * FROM p;
CREATE TABLE q(id INTEGER PRIMARY KEY AUTOINCREMENT, v TEXT NOT NULL, c INT CHECK (c > 0));
CREATE TABLE qlog(m);
CREATE TRIGGER q_bi BEFORE INSERT ON q BEGIN INSERT INTO qlog VALUES ('before ' || coalesce(new.v, 'NULL')); END;
INSERT OR IGNORE INTO q(v, c) VALUES ('a', 1), (NULL, 1), ('b', -1), ('c', NULL), ('d', 2);
SELECT * FROM q;
SELECT * FROM qlog;
SELECT * FROM sqlite_sequence WHERE name = 'q';
INSERT INTO q(v, c) VALUES ('e', 1), (NULL, 1);
SELECT count(*) FROM qlog;
SELECT * FROM sqlite_sequence WHERE name = 'q';
INSERT OR FAIL INTO q(v, c) VALUES ('f', 1), ('g', 0), ('h', 1);
SELECT id, v FROM q ORDER BY id;
SELECT * FROM sqlite_sequence WHERE name = 'q';
BEGIN;
INSERT INTO q(v, c) VALUES ('i', 1);
INSERT OR ROLLBACK INTO q(v, c) VALUES ('j', 1), (NULL, 1);
SELECT id, v FROM q ORDER BY id;
INSERT INTO q(v) VALUES ('k');
SELECT id, v, c FROM q ORDER BY id;
