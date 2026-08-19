-- 103_freelist.sql — canonical trunk/leaf freelist (fileformat2 §1.5).
-- DROP TABLE returns pages to the freelist; page_count stays put while
-- freelist_count grows, and re-creating a table reuses those pages (the
-- engine must not extend the file). PRAGMA freelist_count / page_count /
-- integrity_check are diff-verified against sqlite3.
CREATE TABLE t(a INTEGER PRIMARY KEY, b TEXT);
INSERT INTO t VALUES (1, 'one');
INSERT INTO t VALUES (2, 'two');
INSERT INTO t VALUES (3, 'three');
INSERT INTO t VALUES (4, 'four');
SELECT count(*) FROM t;
PRAGMA page_count;
DROP TABLE t;
PRAGMA freelist_count;
PRAGMA page_count;
CREATE TABLE u(a INTEGER PRIMARY KEY, b TEXT);
INSERT INTO u VALUES (1, 'uno');
INSERT INTO u VALUES (2, 'dos');
INSERT INTO u VALUES (3, 'tres');
SELECT count(*) FROM u;
PRAGMA freelist_count;
PRAGMA page_count;
SELECT a, b FROM u ORDER BY a;
PRAGMA integrity_check;
DROP TABLE u;
PRAGMA freelist_count;
