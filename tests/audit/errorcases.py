"""Error-order cases. Each case is a setup list and a list of statements. The
statements run in order in one session and every statement's outcome (rows or
error token) is compared. They cover prepare-time versus execution-time
errors, statement atomicity and what an error does to an open transaction.
"""

SETUP = [
    "CREATE TABLE t(a INTEGER PRIMARY KEY, b TEXT NOT NULL, c REAL)",
    "INSERT INTO t VALUES(1,'x',1.5),(2,'y',2.5)",
]

CASES = [
    ("unknown table and unknown column", ["SELECT nosuchcol FROM nosuchtab"]),
    ("unknown column in INSERT list", ["INSERT INTO t(nosuch) VALUES(1)"]),
    ("too many values", ["INSERT INTO t VALUES(5,'q',1.0,9)"]),
    ("too few values", ["INSERT INTO t VALUES(5)"]),
    ("syntax error after FROM", ["SELECT a FROM t WHERE"]),
    ("UPDATE unknown table and column", ["UPDATE nosuch SET a=1 WHERE bogus=1"]),
    ("table exists", ["CREATE TABLE t(a)"]),
    ("duplicate column in CREATE", ["CREATE TABLE d(a, a)"]),
    ("scalar subquery with two columns", ["SELECT * FROM t WHERE a = (SELECT 1,2)"]),
    ("compound column count", ["SELECT 1 UNION SELECT 1,2"]),
    ("ORDER BY term out of range", ["SELECT a FROM t ORDER BY 5"]),
    ("aggregate in WHERE", ["SELECT * FROM t WHERE sum(a)>1"]),
    ("function arity", ["SELECT abs()"]),
    ("unknown function", ["SELECT nosuchfn(1)"]),
    ("unknown function in untouched trigger", [
        "CREATE TRIGGER g AFTER INSERT ON t BEGIN SELECT nosuchfn(); END",
        "INSERT INTO t VALUES(5,'q',1.0)",
        "SELECT count(*) FROM t"]),
    ("view over a missing table", [
        "CREATE VIEW v AS SELECT * FROM nosuch",
        "SELECT * FROM v"]),
    ("drop missing table", ["DROP TABLE nosuch", "DROP TABLE IF EXISTS nosuch"]),
    ("alter missing table", ["ALTER TABLE nosuch RENAME TO x"]),
    ("index on missing table", ["CREATE INDEX i ON nosuch(a)"]),
    ("index on missing column", ["CREATE INDEX i ON t(nosuch)"]),
    ("USING a missing column", ["SELECT * FROM t JOIN t t2 USING(zzz)"]),
    ("LIMIT with text", ["SELECT a FROM t LIMIT 'x'"]),
    ("NOT NULL violation", ["INSERT INTO t(a) VALUES(7)"]),
    ("multi-row insert fails in the middle", [
        "INSERT INTO t VALUES(10,'q',1.0),(1,'dup',1.0),(11,'q',1.0)",
        "SELECT count(*) FROM t"]),
    ("error inside a transaction keeps it open", [
        "BEGIN",
        "INSERT INTO t VALUES(1,'dup',1.0)",
        "INSERT INTO t VALUES(20,'ok',1.0)",
        "COMMIT",
        "SELECT count(*) FROM t"]),
    ("OR FAIL keeps earlier rows", [
        "INSERT OR FAIL INTO t VALUES(30,'a',1.0),(1,'dup',1.0),(31,'b',1.0)",
        "SELECT count(*) FROM t"]),
    ("RAISE(ABORT) rolls back the statement", [
        "CREATE TRIGGER g BEFORE INSERT ON t BEGIN SELECT RAISE(ABORT,'no'); END",
        "INSERT INTO t VALUES(40,'q',1.0)",
        "SELECT count(*) FROM t"]),
    ("syntax error in a later statement", ["SELECT 1", "SELEC 2", "SELECT 3"]),
    ("unknown pragma", ["PRAGMA nosuchpragma"]),
    ("commit without transaction", ["COMMIT"]),
    ("rollback without transaction", ["ROLLBACK"]),
    ("nested BEGIN", ["BEGIN", "BEGIN", "COMMIT"]),
    ("release unknown savepoint", ["RELEASE nosuch"]),
    ("rename column that is missing", ["ALTER TABLE t RENAME COLUMN nosuch TO z"]),
    ("drop column that is indexed or keyed", ["ALTER TABLE t DROP COLUMN a"]),
    ("CHECK violation on UPDATE", [
        "CREATE TABLE ck(a CHECK(a>0))",
        "INSERT INTO ck VALUES(1)",
        "UPDATE ck SET a=-1"]),
    ("integer overflow in arithmetic", ["SELECT 9223372036854775807 + 1"]),
    ("division by zero", ["SELECT 1/0"]),
    ("abs of the smallest integer", ["SELECT abs(-9223372036854775808)"]),
    ("unrecognized token", ["SELECT #"]),
]
