-- 73_blob_nul.sql — blobs containing NUL bytes must round-trip intact.
-- Regression: record_encode's payload-length test (st >= 13) caught even
-- blob serial types and computed (st-13)/2 — one byte short — so the last
-- byte of every blob was dropped on disk (x'00' stored zero bytes, x'0001'
-- stored only x'00'). The disk record must match sqlite3 byte-for-byte and
-- survive a reopen.
CREATE TABLE t(a INTEGER PRIMARY KEY, b BLOB);
INSERT INTO t VALUES (1, x'00');
INSERT INTO t VALUES (2, x'0001');
INSERT INTO t VALUES (3, x'deadbeef');
INSERT INTO t VALUES (4, x'000102030405060708090a0b0c0d0e0f');
INSERT INTO t VALUES (5, x'ff00ff');
SELECT a, hex(b), length(b) FROM t;
SELECT length(b) FROM t WHERE a = 1;
SELECT hex(b) FROM t WHERE a = 4;
UPDATE t SET b = x'0011' WHERE a = 1;
SELECT a, hex(b) FROM t ORDER BY a;
DELETE FROM t WHERE a = 5;
SELECT a, hex(b) FROM t ORDER BY a;
CREATE TABLE u(b BLOB);
INSERT INTO u VALUES (x'00'), (x'0000'), (x'000000');
SELECT hex(b), length(b) FROM u;
-- blob comparison with NUL bytes
SELECT a FROM t WHERE b = x'00';
SELECT a FROM t WHERE b = x'0011';
