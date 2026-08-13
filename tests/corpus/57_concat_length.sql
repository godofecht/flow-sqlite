-- String concatenation (`||`) must grow to the full text capacity (511 chars)
-- instead of truncating at 127, so recursive text growth terminates correctly.
-- Byte-for-byte vs sqlite3.
SELECT length('a' || 'bb' || 'ccc');
SELECT length('1234567890' || '1234567890' || '1234567890' || '1234567890');
-- NULL operand propagates NULL
SELECT 'a' || NULL;
SELECT NULL || 'b';
SELECT length('' || '');
-- recursive text growth past the old 127-byte cap
WITH RECURSIVE c(x) AS (SELECT 'a' UNION ALL SELECT x || 'b' FROM c WHERE length(x) < 200) SELECT max(length(x)) FROM c;
-- a longer per-iteration step (10 chars) reaching exactly 100
WITH RECURSIVE c(x) AS (SELECT '' UNION ALL SELECT x || '1234567890' FROM c WHERE length(x) < 100) SELECT max(length(x)) FROM c;
-- a number operand renders like the CLI then concatenates
SELECT 'n=' || 42;
SELECT 7 || ' dwarfs';
