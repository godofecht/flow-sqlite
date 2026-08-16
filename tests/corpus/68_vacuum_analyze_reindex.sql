-- 68_vacuum_analyze_reindex.sql — VACUUM / ANALYZE / REINDEX (milestone 30)
-- Both engines must produce identical results. sqlite's stat1 numbers are
-- page-sampled estimates, so the corpus asserts the stat rows' shape (which
-- tables/indexes appear) and normalized counts rather than exact values.

CREATE TABLE t(a INTEGER PRIMARY KEY, b TEXT);
CREATE INDEX t_b ON t(b);
INSERT INTO t VALUES (1, 'x'), (2, 'x'), (3, 'x');
CREATE INDEX t_ab ON t(a, b);
-- ANALYZE fills sqlite_stat1 with (tbl, idx) rows for every non-temp index
ANALYZE;
SELECT tbl, idx FROM sqlite_stat1 ORDER BY idx;
SELECT count(*) FROM sqlite_stat1;
-- stat rows survive ANALYZE table-name (re-run only rewrites that table)
CREATE TABLE u(c INTEGER);
INSERT INTO u VALUES (5);
ANALYZE t;
SELECT tbl, idx FROM sqlite_stat1 ORDER BY idx;
-- ANALYZE index-name analyzes just that index
ANALYZE t_b;
SELECT tbl, idx FROM sqlite_stat1 ORDER BY idx;
-- VACUUM keeps data and the file consistent
VACUUM;
SELECT count(*) FROM t;
SELECT count(*) FROM u;
PRAGMA integrity_check;
-- REINDEX bare, table, index, and collation forms all succeed and keep
-- indexed lookups correct
REINDEX;
SELECT b FROM t WHERE a = 2;
REINDEX t;
SELECT b FROM t WHERE a = 3;
REINDEX t_b;
SELECT b FROM t WHERE a = 1;
REINDEX BINARY;
SELECT count(*) FROM t WHERE b = 'x';
-- VACUUM INTO a fresh file
VACUUM INTO 'a68_aux.db';
SELECT count(*) FROM t;
-- errors: VACUUM inside a transaction
BEGIN;
INSERT INTO t VALUES (9, 'z');
VACUUM;
-- errors: VACUUM INTO an existing file
VACUUM INTO 'a68_aux.db';
-- errors: unknown REINDEX target
REINDEX nope;
-- a failed statement does not poison the transaction: roll back cleanly
ROLLBACK;
SELECT count(*) FROM t;
