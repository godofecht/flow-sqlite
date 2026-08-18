-- PRAGMA set-forms, echo rules, query_only enforcement, and header-backed
-- pragmas (71_pragma_sets.sql)
-- The set form of busy_timeout / mmap_size / threads / journal_size_limit /
-- soft_heap_limit / max_page_count / wal_autocheckpoint / secure_delete /
-- journal_mode RETURNS the new value as a row (sqlite's echo set); the other
-- flag pragmas store silently. query_only blocks every write; user_version /
-- schema_version / application_id persist in the file header (journaled).
CREATE TABLE t(a INTEGER, b TEXT);
INSERT INTO t VALUES (1, 'one'), (2, 'two');
-- echo set-forms
PRAGMA busy_timeout = 1000;
PRAGMA busy_timeout;
PRAGMA mmap_size = 400;
PRAGMA mmap_size;
PRAGMA threads = 2;
PRAGMA threads;
PRAGMA journal_size_limit = 500;
PRAGMA journal_size_limit;
PRAGMA soft_heap_limit = 300;
PRAGMA soft_heap_limit;
PRAGMA max_page_count = 100;
PRAGMA max_page_count;
PRAGMA wal_autocheckpoint = 500;
PRAGMA wal_autocheckpoint;
PRAGMA secure_delete = 1;
PRAGMA secure_delete;
-- silent set-forms
PRAGMA synchronous = 1;
PRAGMA synchronous;
PRAGMA synchronous = 3;
PRAGMA synchronous;
PRAGMA temp_store = 2;
PRAGMA temp_store;
PRAGMA cache_spill = 5000;
PRAGMA cache_spill;
PRAGMA writable_schema = 1;
PRAGMA writable_schema;
PRAGMA cell_size_check = 1;
PRAGMA cell_size_check;
PRAGMA trusted_schema = 0;
PRAGMA trusted_schema;
PRAGMA reverse_unordered_selects = 1;
PRAGMA reverse_unordered_selects;
PRAGMA read_uncommitted = 1;
PRAGMA read_uncommitted;
PRAGMA defer_foreign_keys = 1;
PRAGMA defer_foreign_keys;
PRAGMA count_changes = 1;
PRAGMA count_changes;
PRAGMA full_column_names = 1;
PRAGMA full_column_names;
PRAGMA short_column_names = 0;
PRAGMA short_column_names;
PRAGMA legacy_alter_table = 0;
PRAGMA legacy_alter_table;
PRAGMA recursive_triggers = 1;
PRAGMA recursive_triggers;
-- keyword set-forms
PRAGMA synchronous = EXTRA;
PRAGMA synchronous;
PRAGMA temp_store = MEMORY;
PRAGMA temp_store;
PRAGMA secure_delete = FAST;
PRAGMA secure_delete;
-- header-backed pragmas: set + get, then verify they survive a commit
PRAGMA user_version;
PRAGMA user_version = 42;
PRAGMA user_version;
PRAGMA application_id;
PRAGMA application_id = 99;
PRAGMA application_id;
-- schema_version bumps once per schema-changing statement
PRAGMA schema_version;
CREATE TABLE t2(x);
PRAGMA schema_version;
CREATE INDEX i1 ON t2(x);
PRAGMA schema_version;
DROP TABLE t2;
PRAGMA schema_version;
PRAGMA schema_version = 7;
PRAGMA schema_version;
-- schema_version rolls back with a transaction
BEGIN;
CREATE TABLE t3(y);
PRAGMA schema_version;
ROLLBACK;
PRAGMA schema_version;
-- query_only: every write fails with a readonly error, reads still work
PRAGMA query_only;
PRAGMA query_only = 1;
PRAGMA query_only;
SELECT count(*) FROM t;
INSERT INTO t VALUES (3, 'three');
UPDATE t SET b = 'x';
DELETE FROM t;
CREATE TABLE t4(z);
DROP TABLE t;
ANALYZE;
VACUUM;
PRAGMA schema_version = 9;
PRAGMA user_version = 3;
PRAGMA journal_mode = WAL;
PRAGMA journal_mode;
PRAGMA cache_size = 100;
PRAGMA cache_size;
PRAGMA foreign_keys = 1;
PRAGMA foreign_keys;
PRAGMA query_only = 0;
INSERT INTO t VALUES (3, 'three');
SELECT count(*) FROM t;
PRAGMA journal_mode = delete;
-- REINDEX is only blocked when an index actually gets rebuilt
CREATE INDEX i2 ON t(b);
REINDEX i2;
PRAGMA query_only = 1;
REINDEX;
PRAGMA query_only = 0;
-- auto_vacuum: the set sticks only on an empty database
PRAGMA auto_vacuum;
PRAGMA auto_vacuum = 1;
PRAGMA auto_vacuum;
PRAGMA user_version;
PRAGMA application_id;
PRAGMA schema_version;
