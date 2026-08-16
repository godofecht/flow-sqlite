-- 66_explain_bytecode.sql — EXPLAIN reports the compiled VDBE program in
-- sqlite3's 8-column format (addr opcode p1 p2 p3 p4 p5 comment). The
-- FORMAT and column semantics match; the opcode names are flow-sqlite's own
-- VDBE (Init/Next/Column/Literal/Gt/IfNot/ResultRow/Halt), so the text can
-- never be byte-identical to sqlite3's program.
-- KNOWN: bytecode opcodes are flow's VDBE, not sqlite3's
CREATE TABLE t(a INTEGER, b TEXT);
CREATE INDEX t_a ON t(a);
INSERT INTO t VALUES (1,'one'),(2,'two');
EXPLAIN SELECT * FROM t;
EXPLAIN SELECT a FROM t WHERE a = 2;
EXPLAIN SELECT a, b FROM t ORDER BY b;
EXPLAIN SELECT b, count(*) FROM t GROUP BY b;
EXPLAIN SELECT DISTINCT a FROM t;
EXPLAIN SELECT a FROM t UNION ALL SELECT a FROM t;
EXPLAIN SELECT 1;
EXPLAIN SELECT a FROM t WHERE a > 1 AND b = 'x';
EXPLAIN UPDATE t SET b = 'z';
EXPLAIN CREATE TABLE w(x INTEGER);
EXPLAIN;
