-- Constant-fold audit (milestone 22): sqlite3ExprAnd / sqlite3ExprOr / CASE.
-- The ONLY prepare-time fold that drops a subquery is `0 AND x` / `x AND 0`
-- -> integer 0. `1 AND x` and `0 OR x` are NOT identity-folded (the result
-- stays a boolean, not the operand), `1 OR x` / `x OR 1` never fold, and
-- CASE resolves every branch regardless of constant guards. NULL operands
-- never fold (NULL is not "always false"). Byte-for-byte vs sqlite3.
-- value-level identity checks: AND/OR stay boolean, they do NOT return the
-- non-constant operand
SELECT 1 AND 5;
SELECT 5 AND 1;
SELECT 0 OR 5;
SELECT 5 OR 0;
SELECT 1 OR 5;
SELECT 2 AND 5;
SELECT 0 OR 0;
SELECT 1 AND 1;
SELECT typeof(1 AND 5);
SELECT typeof(0 OR 5);
-- NULL operands: only the literal-0-in-AND fold absorbs them, and then only
-- when the 0 is the always-false operand
SELECT NULL AND 0;
SELECT 0 AND NULL;
SELECT NULL AND 1;
SELECT NULL OR 1;
SELECT NULL OR 0;
-- only literal-integer 0 (in AND) eliminates the subquery; every other
-- operand still resolves it
WITH c AS (SELECT * FROM nope) SELECT 0 AND (SELECT count(*) FROM c);
WITH c AS (SELECT * FROM nope) SELECT (SELECT count(*) FROM c) AND 0;
WITH c AS (SELECT * FROM nope) SELECT 1 AND (SELECT count(*) FROM c);
WITH c AS (SELECT * FROM nope) SELECT (SELECT count(*) FROM c) AND 1;
WITH c AS (SELECT * FROM nope) SELECT 1 OR (SELECT count(*) FROM c);
WITH c AS (SELECT * FROM nope) SELECT (SELECT count(*) FROM c) OR 1;
WITH c AS (SELECT * FROM nope) SELECT 0 OR (SELECT count(*) FROM c);
WITH c AS (SELECT * FROM nope) SELECT (SELECT count(*) FROM c) OR 0;
WITH c AS (SELECT * FROM nope) SELECT 2 AND (SELECT count(*) FROM c);
WITH c AS (SELECT * FROM nope) SELECT -1 AND (SELECT count(*) FROM c);
WITH c AS (SELECT * FROM nope) SELECT 0.0 AND (SELECT count(*) FROM c);
WITH c AS (SELECT * FROM nope) SELECT NULL AND (SELECT count(*) FROM c);
WITH c AS (SELECT * FROM nope) SELECT NULL OR (SELECT count(*) FROM c);
-- CASE never folds: every branch resolves even with a constant guard
WITH c AS (SELECT * FROM nope) SELECT CASE WHEN 0 THEN (SELECT count(*) FROM c) ELSE 5 END;
WITH c AS (SELECT * FROM nope) SELECT CASE WHEN 1 THEN 5 ELSE (SELECT count(*) FROM c) END;
WITH c AS (SELECT * FROM nope) SELECT CASE WHEN 0 THEN (SELECT count(*) FROM c) WHEN 1 THEN 5 ELSE 7 END;
WITH c AS (SELECT * FROM nope) SELECT CASE (SELECT count(*) FROM c) WHEN 1 THEN 5 ELSE 7 END;
WITH c AS (SELECT * FROM nope) SELECT CASE WHEN 0 THEN (SELECT count(*) FROM c) END;
