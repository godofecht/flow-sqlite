-- Constant folding of `0 AND x` / `x AND 0` (sqlite3ExprAnd): the AND folds
-- to the integer 0 and the other operand — including any subquery — is never
-- compiled or run. A CTE referenced only inside such a folded-away subquery
-- is therefore never materialized (cursor-open-level laziness). Only a
-- literal integer 0 folds; a real 0.0, a computed 0, or FALSE do not, and OR
-- never folds this way. Byte-for-byte vs sqlite3.
-- fold: 0 AND (subquery referencing an invalid CTE) is empty, not an error
WITH c AS (SELECT * FROM nope) SELECT 1 WHERE 0 AND (SELECT count(*) FROM c);
WITH c AS (SELECT * FROM nope) SELECT 1 WHERE (SELECT count(*) FROM c) AND 0;
-- fold in the projection
WITH c AS (SELECT * FROM nope) SELECT 0 AND (SELECT count(*) FROM c) AS x;
-- nested fold propagates
WITH c AS (SELECT * FROM nope) SELECT 1 WHERE 0 AND (0 AND (SELECT count(*) FROM c));
WITH c AS (SELECT * FROM nope) SELECT 1 WHERE (0 AND (SELECT count(*) FROM c)) AND (SELECT count(*) FROM c);
-- OR and non-literal-0 operands do NOT fold: the CTE is materialized, so its
-- invalid body errors
WITH c AS (SELECT * FROM nope) SELECT 1 WHERE 1 OR (SELECT count(*) FROM c);
WITH c AS (SELECT * FROM nope) SELECT 1 WHERE 0 OR (SELECT count(*) FROM c);
WITH c AS (SELECT * FROM nope) SELECT 1 WHERE 1 AND (SELECT count(*) FROM c);
WITH c AS (SELECT * FROM nope) SELECT 1 WHERE 0.0 AND (SELECT count(*) FROM c);
WITH c AS (SELECT * FROM nope) SELECT 1 WHERE (1-1) AND (SELECT count(*) FROM c);
-- a valid CTE still works when the subquery is NOT folded away
WITH c AS (SELECT 1 AS z) SELECT 1 WHERE 1 AND (SELECT count(*) FROM c) > 0;
