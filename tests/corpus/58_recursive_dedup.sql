-- Recursive-CTE UNION dedup correctness (milestone 22): the accumulator is a
-- SET for UNION, so duplicate seed rows are dropped and each iteration's new
-- rows are deduplicated against everything accumulated so far — including
-- cross-type numeric equality (INT 1 == REAL 1.0), NULLs, and text. The
-- dedup is O(n) via a growable hash table (the old full-rescan was O(n^2)).
-- Byte-for-byte vs sqlite3.
CREATE TABLE dsrc(x);
INSERT INTO dsrc VALUES (1);
INSERT INTO dsrc VALUES (1);
INSERT INTO dsrc VALUES (2);
INSERT INTO dsrc VALUES (3);
-- duplicate seed rows collapse before the first recursive step
WITH RECURSIVE c(x) AS (SELECT x FROM dsrc UNION SELECT x+1 FROM c WHERE x < 3) SELECT * FROM c ORDER BY x;
WITH RECURSIVE c(x) AS (SELECT x FROM dsrc UNION SELECT x+1 FROM c WHERE x < 3) SELECT count(*) FROM c;
-- INT vs REAL cross-type dedup (1 and 1.0 are the same set element);
-- count keeps the check stable regardless of which value survives the merge
WITH RECURSIVE c(x) AS (SELECT 1 UNION SELECT 1.0 UNION SELECT x+1 FROM c WHERE x < 2) SELECT count(*) FROM c;
-- NULL dedup: the NULL row is produced once, then recursion stops
WITH RECURSIVE c(x) AS (SELECT NULL UNION SELECT x FROM c) SELECT count(*) FROM c;
-- text dedup
WITH RECURSIVE c(x) AS (SELECT 'a' UNION SELECT 'a' UNION SELECT x || 'b' FROM c WHERE length(x) < 3) SELECT * FROM c ORDER BY x;
-- multi-column dedup (whole-row equality)
WITH RECURSIVE c(a,b) AS (SELECT 1,1 UNION SELECT 1,1 UNION SELECT a+1, b+1 FROM c WHERE a < 3) SELECT * FROM c ORDER BY 1,2;
-- rehash path: enough distinct values to force the hash table past 256 buckets
WITH RECURSIVE c(x) AS (SELECT 1 UNION SELECT x+1 FROM c WHERE x < 1000) SELECT count(*) FROM c;
-- UNION ALL keeps duplicates (dedup must NOT apply)
WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT 1 UNION ALL SELECT x FROM c WHERE x < 1) SELECT count(*) FROM c;
