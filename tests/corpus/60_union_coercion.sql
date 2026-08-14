-- Compound UNION type coercion (milestone 22): when UNION dedups rows that
-- are numerically equal but differ in storage class (INT 1 == REAL 1.0), the
-- surviving value is the rightmost arm's — SQLite's sorter emits the LAST of
-- each equal run. INTERSECT/EXCEPT keep the left operand's value, and
-- UNION ALL never merges. Byte-for-byte vs sqlite3.
SELECT 1 UNION SELECT 1.0;
SELECT 1.0 UNION SELECT 1;
SELECT 1 UNION SELECT 1.0 UNION SELECT 2;
SELECT 1 UNION SELECT 1.0 UNION SELECT 1;
SELECT 1.0 UNION SELECT 1 UNION SELECT 1.0;
SELECT typeof(c) FROM (SELECT 1 AS c UNION SELECT 1.0);
SELECT typeof(c) FROM (SELECT 1.0 AS c UNION SELECT 1);
SELECT c, typeof(c) FROM (SELECT 1 AS c UNION SELECT 1.0 UNION SELECT 2);
SELECT c, typeof(c) FROM (SELECT 1 AS c UNION ALL SELECT 1.0 UNION SELECT 1);
SELECT c, typeof(c) FROM (SELECT 1 AS c UNION SELECT 1.0 UNION ALL SELECT 1);
SELECT c, typeof(c) FROM (SELECT 1.0 AS c UNION ALL SELECT 1 UNION SELECT 1.0);
SELECT c, typeof(c) FROM (SELECT 1 AS c INTERSECT SELECT 1.0);
SELECT c, typeof(c) FROM (SELECT 1.0 AS c INTERSECT SELECT 1);
SELECT count(*) FROM (SELECT 1 AS c EXCEPT SELECT 1.0);
SELECT c, typeof(c) FROM (SELECT 1 AS c EXCEPT SELECT 2);
SELECT c, typeof(c) FROM (SELECT 1 AS c UNION SELECT 1.0 ORDER BY c ASC);
SELECT c, typeof(c) FROM (SELECT 1 AS c UNION SELECT 1.0 ORDER BY c DESC);
-- left-assoc: each fold merges two operands, so the survivor type tracks the
-- rightmost row of the flattened input at every step
SELECT c, typeof(c) FROM (SELECT 2 AS c UNION SELECT 2.0 UNION SELECT 2);
SELECT 2.0 UNION SELECT 2 UNION SELECT 2.0;
