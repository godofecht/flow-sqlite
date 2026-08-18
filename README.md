# flow-sqlite

**SQLite rewritten in Flow** — a pure-Flow SQL database engine, built from the
ground up in the [Flow programming language](https://github.com/flooooooooooow/flow).

Milestones 2+3: the **on-disk SQLite format** — a pager with 4096-byte pages,
the SQLite table B-tree (page-1 header, interior/leaf pages, cell layout),
varint record serialization, and a page cache over the `FILE*` APIs — so
tables and rows **persist across runs** — plus the **full DML surface**
(UPDATE, DELETE, GROUP BY, HAVING, multi-column ORDER BY). Milestone 4 (VDBE
milestone): the SELECT executor is a **VDBE-style bytecode program** — the
AST compiles to a flat `OP_Column`/`OP_ResultRow`/... instruction stream
executed by a stack VM, the way real SQLite compiles SQL — benchmarked
on par with or faster than the tree-walking evaluator it replaced. Milestone 2
tag: **transactions** — a rollback journal over the pager
(`BEGIN`/`COMMIT`/`ROLLBACK`, statement-level savepoints, crash recovery at
open). Milestone 3 tag: **indexes** — SQLite-style index b-trees (unique +
non-unique) with WHERE lookups. Milestone 4 tag: **joins** — `FROM a, b` and
`JOIN .. ON` inner joins executed with **nested-loop and hash joins**, with
GROUP BY / HAVING / aggregates / ORDER BY working over joined rows. Milestone
5: **no fixed caps** — the engine's in-memory storage went fully dynamic
(tables, columns, rows, groups, sort keys, aggregate slots — no more
8-table / 8-column / 200-row / 400-group limits; the self-check now builds
12-column tables, 10-column indexes, 5000-row tables and 715-group GROUP BY
queries), and the differential corpus gained a **sqllogictest port**
(`tests/corpus/24–27`: 1,700+ statements from the classic
`select/aggregates/groupby/select1` records, converted by
`tests/sqllogictest_import.py` which filters to the supported SQL subset).
Unary `+` and chained unary operators now parse, and expression headers can
be 127 chars (up from 31). Milestone 13: **triggers** —
`CREATE TRIGGER` / `DROP TRIGGER` with BEFORE / AFTER / INSTEAD OF timing,
the `NEW` / `OLD` pseudo-rows (folded into the body's expressions at fire
time), `WHEN` conditions, `UPDATE OF col` lists, `RAISE(IGNORE / ABORT /
FAIL / ROLLBACK, 'msg')`, SQLite's reverse-creation firing order, the
same-trigger recursion limit, OR-clause interactions, trigger rows in
`sqlite_master`, and full persistence across reopens. Milestone 14 (this tag):
**correlated subqueries** — `EXISTS`, `IN`/`NOT IN`, and scalar subqueries
that reference the enclosing query's columns (`WHERE s.x = t.y`), with
per-outer-row evaluation, nested correlation depth, SQLite's scope rules
(unqualified names resolve innermost-first, qualified names match aliases),
correlation in HAVING / GROUP BY / SELECT lists / views, and correlated
subqueries inside UPDATE / DELETE WHERE (plus a latent `db_drop_temps` bug
it flushed out: DROP TABLE used to revive a phantom zeroed catalog slot
visible in `sqlite_master` counts). The milestone-15 work (this tag):
**LEFT [OUTER] JOIN** — per-entry join type + ON in the FROM list, a
step-wise row generator that NULL-pads unmatched left rows (later tables
still join against the padded row), ON-before-WHERE semantics, chained and
mixed joins — plus **GROUP BY output-name binding** (a bare name binds to a
result-column alias only when no source column matches, SQLite's
resolveSelectGroupBy) and **GROUP BY ordinals** in both the tree-walker and
the VDBE, and **ORDER BY output-alias binding** (alias wins over source
column, sqlite >= 3.25) with the ordinal-collision guard. The differential
corpus gained `42_app_workload.sql`, a realistic e-commerce workload
(users/products/orders/reviews/tags with indexes, revenue rollups, LEFT
JOIN dashboards, correlated analytics — byte-identical to sqlite3), and
`43_leftjoin.sql` (LEFT JOIN edge semantics). Milestone 16 (this tag): **RIGHT /
FULL [OUTER] JOIN** — SQLite's flip semantics: the right table drives, the
entire left input is matched against each right row, unmatched right rows
NULL-pad the whole left input, and FULL additionally keeps unmatched left
rows NULL-padded for the right table. Executed by a new flat level-by-level
join pass (each step consumes one row buffer and produces the next), so a
flip happens exactly once per join position — a per-row recursion would
re-materialize and re-emit the whole chain. Chains compose (flip-then-LEFT,
LEFT-then-flip, FULL over FULL), aggregates/GROUP BY/ORDER BY work over the
padded set, and the ON clause enforces SQLite's scope rule with the dedicated
`ON clause references tables to its right` error. The corpus gained
`44_rightfulljoin.sql`. Milestone 17 (this tag): **the RETURNING clause** for
INSERT / UPDATE / DELETE — full projections (`RETURNING *`, aliases,
expressions, subqueries, `rowid`), evaluated on the new row for
INSERT/UPDATE and the old row for DELETE, with output after AFTER
triggers. SQLite's quirks are reproduced exactly: `ORDER BY ... LIMIT` on
RETURNING *selects* which rows pass (sort, then LIMIT) but emits them in scan
order, and for UPDATE/DELETE the LIMIT also restricts the DML itself (only the
returned rows are written), with ORDER BY keys evaluated on the old row and
BEFORE triggers firing only for the selected rows. Parse rules match too
(aggregates rejected; ORDER BY needs LIMIT on UPDATE/DELETE; INSERT rejects
both). Implemented with a shared `RetClause` AST node and a select-then-write
two-phase executor for UPDATE/DELETE. The corpus gained `45_returning.sql`.
Milestone 17 also brings **row-value comparisons** — `(a,b) IN (SELECT x,y
...)` / `NOT IN` (validated at prepare time against the subquery's column
count), `(a,b) IN (row-list)` desugared to per-column equality chains,
`(a,b) = / <> / < / > / <= / >= (c,d)` with lexicographic semantics and
ordinary NULL propagation, and the exact SQLite prepare errors (`row value
misused`, `IN(...) element has N terms - expected M`, `sub-select returns N
columns - expected M`). A row probe is an `EX_ROW` arena chain (element in
`left`, next node in `right`), evaluated column-wise in both the VDBE path
(compile-time fold) and the tree-walking executor. And **UPDATE ... FROM** —
multi-table targets where SET and WHERE see the joined row (target cells
followed by each FROM table's cells), unqualified names must be unique across
the scope (SQLite's ambiguity error), RETURNING stays target-only, and a
target row matching several joined rows is updated from the LAST match (the
odometer snapshots the winning combination — the earlier draft kept the last
scanned combination whether it matched or not). Aliased self-joins work. The
corpus gained `46_rowvalue_in.sql` and `47_update_from.sql`.
Milestone 18 (this tag): **window functions** — `OVER` clauses with
`PARTITION BY` and `ORDER BY` (multi-key, `ASC`/`DESC`, explicit
`NULLS FIRST/LAST`), `ROWS` frames (`UNBOUNDED PRECEDING`, `CURRENT ROW`,
`N` PRECEDING/FOLLOWING, `UNBOUNDED FOLLOWING`) and `RANGE` frames (including
value offsets and peer-group accumulation for ties), aggregate-window
functions (`sum`, `count`, `max`, `min`, `avg`), the ranking family
(`row_number`, `rank`, `dense_rank`, `ntile`, `cume_dist`, `percent_rank`)
and value functions (`lag`, `lead` with offset + default, `first_value`,
`last_value`, `nth_value`). Windows work inside FROM subqueries, beside
GROUP BY, in scalar expressions (`v - lag(v) OVER ...`), and under explicit
NULL ordering; a multi-key sort ties keys correctly per partition. The
semantics were pinned empirically against sqlite3 (peer ties, NULL order
defaults, RANGE offsets, frame endpoints) and the executor runs as a
post-scan pass over the selected rows (partition → sort → frame → per-row
computation), keeping the VDBE path for window-free SELECTs. Errors match:
`misuse of window function <name>()`, wrong arity, `DISTINCT is not
supported for window functions`, and aggregates with `OVER` may not be used
as window functions. Also fixed a latent arena bug this milestone surfaced:
`p_new_expr` defaulted child indices to `0`, so any walker that descends
into a node's `col` slot (the new window walker does) could loop through
arena[0] — fresh nodes now default `left`/`right`/`col` to `-1`. Bare
(AS-less) aliases on projection expressions now parse too, matching sqlite3.
The corpus gained `48_window.sql`; struct-size sanity lives in
tests/check_struct_sizes.sh.
Milestone 19 (this tag): **named windows and FILTER** — the `WINDOW
name AS (...)` clause (multiple definitions, validated at parse time even
when unused), `OVER name` references with SQLite's exact override rules
(`PARTITION BY` may never be added on top of a named window; `ORDER BY` and
frames may be added only when the named window lacks them; the partition
list is inherited and merged), and `FILTER (WHERE ...)` on both window and
plain aggregate functions (excluded rows contribute nothing to the
accumulator; VDBE emits a conditional skip step). Error messages match
sqlite3: `no such window: <name>`, `cannot override PARTITION clause of
window: <name>`, and `FILTER` on a non-aggregate is a syntax error. Also
fixed: `WINDOW` was being consumed as a FROM alias (added to
`p_peek_is_alias`'s exclusion list) and the named-window merge omitted the
partition copy. The corpus gained `49_named_windows.sql`; self-checks grew
to 616.
Milestone 20 (this tag): **UPSERT and INSERT ... SELECT** — `ON CONFLICT
[target] DO NOTHING / DO UPDATE SET ... [WHERE ...]` with the `excluded.`
pseudo-table, conflict-target validation (a target must exactly match a PK
or UNIQUE constraint, prepare-time), SQLite's precedence (ON CONFLICT beats
`INSERT OR REPLACE`/`OR IGNORE`), and correct per-tuple `excluded.` folding
(a shared-arena mutation bug surfaced here: the fold is now unwound before
each conflicting tuple). **INSERT ... SELECT** (with or without a column
list) runs the source through the full SELECT machinery — joins, GROUP BY,
aggregates, ORDER BY/LIMIT, UNION, windows — with SQLite's exact width
mismatch messages (`<w> values for <n> columns` vs `table <t> has <n>
columns but <w> values were supplied`) and the documented bare-FROM parse
quirk (`INSERT ... SELECT * FROM t ON CONFLICT` is a syntax error unless a
WHERE/GROUP/ORDER/LIMIT clause disambiguates). Also landed: **`TRUE`/`FALSE`
weak keywords** (literal 1/0 that a same-named in-scope column overrides,
exactly like SQLite). The corpus gained `50_upsert.sql`; self-checks grew
to 633.
Milestone 21 (this tag): **recursive CTEs** — `WITH [RECURSIVE]
name [(col, ...)] AS (seed compound)` whose **last** compound arm
self-references the CTE name. Executed with SQLite's delta semantics: the
seed compound (arms before the recursive term, with their UNION/UNION ALL
merge) runs first, then the recursive term iterates against ONLY the
previous iteration's output, deduplicated for `UNION` (vs `UNION ALL`),
until it yields nothing; the accumulated rows become the temp table the
outer SELECT reads. Supports explicit column lists (`WITH c(a,b) AS ...`,
width-checked like SQLite: `table c has 2 values for 1 columns`), unnamed
columns named after the seed's projection, multi-CTE chains (later CTEs
read earlier ones), recursion through JOINs (transitive closure), text
recursion, and recursion inside FROM subqueries. Error messages match
sqlite3: `circular reference: <name>` (self-ref in the seed or any non-last
arm), `recursive aggregate queries not supported`, and the recursive term's
width mismatch. The corpus gained `51_recursive_cte.sql`; self-checks grew
to 652. Along the way this milestone also fixed a real ambiguity gap: a
bare `*` (or any reference) over duplicated FROM names is now rejected with
`ambiguous column name` like SQLite (`SELECT * FROM t, t`), while distinct
tables sharing column names remain fine (`SELECT * FROM a, b`).
Milestone 22a (incremental commit, pre-milestone-22): **TEMP tables and
schema-qualified names** — `CREATE [TEMP|TEMPORARY] TABLE [IF NOT EXISTS]
[main.|temp.]name`, `DROP TABLE/INDEX/VIEW/TRIGGER [IF EXISTS]
[main.|temp.]name`, `CREATE [TEMP] INDEX/VIEW/TRIGGER`, and `main.x` /
`temp.x` qualifiers on every FROM / DML / DDL name. Unqualified references
resolve temp-first (statement temps → connection TEMP → main), main and
temp may hold same-named tables, and `temp.` pins the temp schema. Temp
tables/indexes/views/triggers are in-memory only (no b-tree pages, no
page-1 catalog rows), vanish at connection close, and are fully
transactional — BEGIN/statement savepoints snapshot them so ROLLBACK and
failed statements restore temp-schema state exactly like SQLite
(`sqlite_temp_master` lists them; `sqlite_master` lists main only). Temp
indexes enforce uniqueness via row scans. Also fixes two latent parser
bugs: `DROP ... IF EXISTS` (the old code wanted `IF NOT EXISTS`), and
stored `CREATE TEMP TRIGGER` text now captures its leading CREATE. The
corpus gained `52_temp.sql`; self-checks grew to 666.
Error-order hardening (pre-milestone-22b): an `INSERT ... SELECT` whose
source has an **ambiguous column reports it before the destination width
check** (`INSERT INTO t SELECT * FROM u, u` → `ambiguous column name` even
when the widths happen to match, and a duplicated FROM name is ambiguous
regardless of alias or WHERE/ORDER BY placement — distinct aliases
`u AS a, u AS b` disambiguate). The recursive-CTE materializer now runs
its explicit-column-list width check **before** resolving the seed, so
`WITH RECURSIVE c(x) AS (SELECT * FROM u, u ...)` reports `table c has 2
values for 1 columns` like SQLite (not an ambiguous column). Also added
**standalone `HAVING` without GROUP BY**: parsed, resolved (so `SELECT *
FROM u, u HAVING 1` is still ambiguous first), then rejected on non-
aggregate queries with `HAVING clause on a non-aggregate query`, and
applied as a filter over the single implicit group for aggregate queries in
both the VDBE and tree-walking executors (`SELECT count(*) FROM t HAVING
0` → zero rows). The corpus gained `53_error_order.sql`; self-checks grew
to 681.

**WITH before INSERT / UPDATE / DELETE** (SQLite 3.35+): the CTE list may
precede a DML statement, not just SELECT. `WITH c(x) AS (SELECT 2) INSERT
INTO t SELECT x, x*5 FROM c` (and UPDATE/DELETE, `WITH RECURSIVE ...
INSERT`, multi-CTE chains, and scalar/IN/EXISTS subqueries inside SET and
WHERE referencing the CTEs) all materialize the CTEs into statement-scoped
temp tables first, so they are visible everywhere in the DML body.
Semantics match SQLite: a CTE shadows a same-named real table for the
*source* but never for the DML *target* (`WITH t AS (...) INSERT INTO t
SELECT * FROM t` writes to the real table), and a missing target reports
`no such table` before an invalid CTE body (prepare order). `WITH` before
any other statement is a syntax error (`WITH c AS (...) CREATE TABLE ...`
→ `syntax error`). The shared `CteClause` layout now backs SELECT and all
three DML statements. While implementing, this also fixed a latent parser
gap: `INSERT ... SELECT ... RETURNING` (the RETURNING token was consumed
as the source table's implicit alias, so the clause was rejected) — it now
works, with or without a WITH prefix. The corpus gained `54_with_dml.sql`;
self-checks grew to 695. (CTE materialization was originally eager here;
it is now lazy — see the next paragraph.)

**CREATE TABLE ... AS SELECT (CTAS)**: `CREATE TABLE [IF NOT EXISTS] name
[(col list)] AS <select>` runs the select, infers each result column's
name, declared type, and affinity the way SQLite does, creates the table
in the catalog, and bulk-inserts the rows — with the table persisting
(rows, column affinities, and names) across close/reopen. Column names
follow SQLite's rules (`AS` alias wins, else the bare column name, else
a positional `Column%d` name for expressions), and the declared type for
an expression column is SQLite's `typeOf`-inferred type (`integer` /
`real` / `text` / `numeric` / `blob`); an explicit parenthesized column
list that overrides the count is rejected with SQLite's `table t has N
values for M columns` error. Error order matches SQLite: an existing
target table wins over a bad select body (`CREATE TABLE t AS SELECT *
FROM nope` on an existing `t` → `table t already exists`), ambiguous
stars are reported at resolution, and a self-referencing select errors
(`no such table`). The corpus gained `55_ctas.sql`; self-checks grew to
711.

**Lazy CTE materialization**: CTEs are now materialized only when the
statement actually references them (directly, or transitively through
another referenced CTE) — matching SQLite. An *unused* CTE never runs, so
an invalid body (a missing table), a mismatched explicit column list, or
even a circular self-reference no longer errors: `WITH unused AS (SELECT *
FROM nope) SELECT 1` returns 1, while a used CTE whose body is invalid
still errors (and a used circular reference still reports `circular
reference: c`). Reachability is computed by a deep name scan of the
statement body (FROM list, FROM subqueries, scalar/IN/EXISTS subqueries,
compound arms, and for DML the source SELECT / SET / WHERE / FROM /
RETURNING expressions), then a transitive closure over the CTE dependency
graph; both the tree-walking and VDBE materializers honor the same mask.
The corpus gained `56_lazy_cte.sql`; self-checks grew to 725.

**Full-length text concatenation**: `||` previously rendered into a 127-byte
scratch buffer, silently truncating text past that length — which also broke
recursive text growth (`x || 'b'` stuck at 127 chars, so `length(x) < 200`
looped forever). `v_scalar_concat` now renders into the full 511-char Value
text capacity, so concatenated text reaches the same length as any other
text value, like sqlite3. The corpus gained `57_concat_length.sql`;
self-checks grew to 727.

**O(n) recursive-CTE UNION dedup**: the UNION accumulator was a full
linear rescan of every accumulated row per new row (O(n^2)), which made
deduplicated recursion unusable past a few thousand rows (2.8 s for 20k
iterations). It now keeps a growable chained hash table (full-width cell
hashing, doubled buckets on growth), so dedup is O(1) amortized: 20k
iterations dropped to ~17 ms, and 1M iterations run in ~1.1 s. The same
change fixed a real semantic bug — duplicate *seed* rows were never
deduplicated, so `SELECT x FROM t UNION …` over a table with duplicate rows
returned spurious extra rows; the seed is now a set too, matching sqlite.
The corpus gained `58_recursive_dedup.sql`; self-checks grew to 732.

**Constant-folded CTE short-circuit**: `0 AND x` / `x AND 0` now fold to the
integer 0 at parse time (sqlite3ExprAnd's rule), dropping the other operand —
so a CTE referenced only inside a folded-away subquery is never materialized,
matching sqlite's cursor-open-level laziness:
`WITH c AS (SELECT * FROM nope) SELECT 1 WHERE 0 AND (SELECT count(*) FROM c)`
returns empty instead of erroring. Only a literal integer 0 folds (a real
0.0, a computed 0, or FALSE do not) and OR never folds this way, matching
sqlite exactly. The corpus gained `59_cte_fold.sql`; self-checks grew to 738.

**Compound UNION type coercion**: when `UNION` dedups rows that compare equal
but carry different storage classes, the surviving value is the **rightmost
arm's** — `SELECT 1 UNION SELECT 1.0` now renders `1.0` (and `typeof()`
reports `real`), matching SQLite's sorter, which emits the last of each equal
run rather than the first. `INTERSECT`/`EXCEPT` keep the left operand's
value, and `UNION ALL` never merges. The corpus gained
`60_union_coercion.sql`; self-checks grew to 743.

**Constant-fold audit**: a sweep of sqlite3ExprAnd / sqlite3ExprOr / CASE
found that `0 AND x` / `x AND 0 -> 0` is the *only* prepare-time fold that
drops a subquery. `1 AND x` and `0 OR x` are not identity-folded (`1 AND 5`
stays `1`, not `5`), `1 OR x` never folds, NULL operands never fold, and
CASE resolves every branch even with a constant guard — all verified
byte-for-byte. The corpus gained `61_const_fold_audit.sql`; self-checks
unchanged at 743.

Milestone 24 (this tag): **the everyday function surface** — closing the gap
that a typical application hits first. Ports of SQLite's `date.c` now cover
`date`, `time`, `datetime`, `julianday`, `unixepoch`, `strftime` (week/year
numbering, modifiers like `start of month` / `weekday N`, timezone offsets,
leap-day and end-of-month carry semantics), and `timediff` (the `±YYYY-MM-DD
HH:MM:SS.SSS` delta, with the same year/month normalization as
`timediffFunc`). The scalar family gains `printf` (flags, widths,
precisions, `%q`/`%Q`, and the quirky `%c` that renders the first character
of the argument's text form — `printf('%c', 65)` is `'6'`), `quote`,
`char`, `unicode`, `random`, `sqlite_version`, `last_insert_rowid`,
`changes`/`total_changes` (per-statement, trigger-aware), and the
`group_concat` aggregate (1- or 2-arg, with its default `,` separator).
Blob literals (`x'0102'`, `X'...'`) parse end-to-end. Function calls are now
variadic beyond the old 3-argument cap (an `Expr.more` chain), so
`printf('%d %d %d', 1, 2, 3)`, `coalesce(a,b,c,d)`, `char(...)` and scalar
`min`/`max` with more than 3 args match sqlite — and so does `max(1,5,3)`
(the third arg was previously ignored). Column types accept SQLite's
multi-word names (`DOUBLE PRECISION`, `CHARACTER VARYING(n)`, `NATIVE
CHARACTER(7)`, `UNSIGNED BIG INT`, `BINARY LARGE OBJECT`) and the `(n[,m])`
argument lists, with affinity computed by a faithful port of
`sqlite3AffinityType`'s substring scan (`POINT` and `BLOBINT` behave exactly
as sqlite's). The corpus gained `62_functions.sql` (95 statements, including
`X'DEADBEEF'` raw-blob output); self-checks grew to 762; ASan-clean; struct
sizes verified. Also hardened `tests/difftest.py` to decode engine output
with `errors="replace"` so raw blob bytes can't crash the harness.

Milestone 25 (this tag): **ATTACH DATABASE / multi-database support** — a
second independent pager per attached database, schema-qualified name
resolution (`aux.t`, `main.t`, `temp.t`), per-schema catalogs and
`sqlite_schema` materialization (with the `sqlite_master` alias), and
schema-aware DDL/DML routing. `PRAGMA database_list` now matches sqlite's
output shape (temp hidden until a temp object exists) and returns its rows
through the query API like sqlite's prepared statements. DbFixer semantics
ported from the amalgamation: a non-temp view or trigger errors at CREATE
time if any FROM item or trigger step carries an explicit qualifier naming a
different database ("view X cannot reference objects in database Y",
checked deeply through FROM subqueries, CTE bodies, compound arms, and
expression subqueries), while unqualified references are pinned to the
object's own schema so they can never resolve to a same-named table in
another database; temp objects may reference anything. The ON clause of
`CREATE TRIGGER` resolves within the trigger's schema (`CREATE TRIGGER
aux.tr ... ON p` means aux.p). `DETACH` closes the file and re-tags the
remaining schemas; an unknown schema in a FROM clause now fails with "no such table" instead of silently resolving to the first attached database
(the attach-0 collision fix). Statement rollbacks no longer wipe the attach
list. The corpus gained `63_attach.sql` (65 statements); self-checks grew to
770. Milestone 26 (this tag): **`PRAGMA integrity_check` and pager
hardening** — the integrity walker is now sound end-to-end: it re-fetches a
page buffer after recursive child walks (a child load could evict the
parent's cache slot, so later cells were read from clobbered memory — the
source of phantom "Page 1: cell offset out of range" / "never used"
reports), respects the pragma's schema (an unqualified pragma checks the
main schema instead of matching nothing), and uses the correct file's
`page_count` (attached schemas). `pager_alloc` now initializes every page it
hands out as a proper empty leaf (type 13, 0 cells, content at end of
page) and marks it dirty, so an empty table or index root is a valid
b-tree page on disk instead of an all-zero page that the header claims but
the file never really carries — the same latent corruption that was
producing "Page 2: never used" on fresh databases. `unhex()` lands with
SQLite's exact semantics (blob result, `X'0AFF'` quoting, separator
argument, NULL on odd length or invalid hex). `PRAGMA database_list` and
other query-mode pragmas now return their rows through the query API.
Self-checks grew to **779** (unhex + integrity + attach coverage); all 63
corpus scripts still pass; ASan-clean. Milestone 27 (this tag): **the
long-tail statement + pragma surface** — `IS [NOT] DISTINCT FROM` (flips
onto the existing IS/IS NOT ops, so NULL-vs-NULL is 0/1 exactly like
sqlite), **named savepoints** (`SAVEPOINT` / `RELEASE` / `ROLLBACK TO` with
sqlite's exact semantics: an autocommit SAVEPOINT opens an implicit
transaction that RELEASE of the last savepoint commits but ROLLBACK TO
leaves open; a duplicate name shadows the existing savepoint; ROLLBACK TO
releases deeper savepoints; per-file journal record indexes so attached
schemas roll back their own spans; TEMP-object snapshots per savepoint), and
**standalone `VALUES`** `(1,2),(3,4)` parsed as a UNION ALL compound of
constant-row SELECTs with sqlite's `column1/column2...` naming, usable as a
`FROM` subquery and as a compound arm. The pragma surface grew to match the
reference build: `table_xinfo`, `index_info`, `index_xinfo` (with the
implicit rowid entry), `collation_list`, `pragma_list` (all 74 names),
`compile_options` (all 73 flags), `quick_check`, and the read-only
connection/format pragmas (`page_size`, `encoding`, `auto_vacuum`,
`cache_size` — now connection-scoped, so `= N` sticks, `synchronous`,
`journal_size_limit`, `max_page_count`, `soft_heap_limit`, `secure_delete`,
`threads`, `trusted_schema`, `count_changes`, `full_column_names`,
`short_column_names`, `cache_spill`, `application_id`, `busy_timeout`, ...)
with sqlite-matching column headers (this build's quirks included:
`busy_timeout` headers as `timeout`, no rows for `case_sensitive_like` /
`mmap_size`, `cache_spill` = 20000). `db_query_str` now formats integer
results. The corpus gained `64_values_pragmas.sql` (135 statements);
self-checks grew to **791**; all 64 corpus scripts pass; ASan-clean.
Milestone 28 (this tag): **EXPLAIN and EXPLAIN QUERY PLAN** — `EXPLAIN`
dumps the compiled VDBE program as sqlite's 8-column bytecode table
(address, opcode, p1-p4, p5, comment) and `EXPLAIN QUERY PLAN` renders the
logical plan tree (SCAN / SEARCH USING INDEX / USE TEMP B-TREE FOR
ORDER BY | GROUP BY | DISTINCT / COMPOUND QUERY / SCAN CONSTANT ROW) with
sqlite's exact tree-drawing characters, derived structurally from the AST
plus the catalog for index-lookup detection; the inner statement is never
executed. The corpus gained `65_explain_qp.sql` (exact plan match) and
`66_explain_bytecode.sql` (KNOWN: the opcodes are flow's VDBE, not
sqlite3's, so only the program shape is asserted); self-checks grew to
**803**.
Milestone 29 (this tag): **COLLATE and STRICT tables** — per-column and
expression-level `COLLATE NOCASE` / `COLLATE RTRIM` (plus BINARY default)
with sqlite's precedence (explicit COLLATE wins over the column's declared
collation, left operand first) enforced everywhere comparisons happen: the
tree-walking WHERE/HAVING/join evaluator, the VDBE comparison opcodes, ORDER
BY and GROUP BY key sorts (including the RETURNING sort), and the hash-join
path — which now folds the join key's collation into its buckets so
NOCASE/RTRIM-equal keys collide and are re-verified correctly. A
resolveOrderByTerm bug was fixed: rewriting an ORDER BY term to its
projection alias dropped an explicit COLLATE (now carried on a private
copy). `CREATE TABLE ... STRICT` enforces sqlite's six datatypes
(INT/INTEGER/REAL/TEXT/BLOB/ANY) with lossless conversion rules on INSERT,
UPDATE, DEFAULT (which now gets affinity applied — a pre-existing
divergence), ALTER TABLE ADD COLUMN backfill, and CREATE-time datatype
validation (`unknown datatype` / `missing datatype` for typeless STRICT
columns, matching 3.51); the `strict` flag persists in the catalog record
(alongside the raw type text and per-column collation, both now versioned
on load) and shows in `PRAGMA table_list`. The corpus gained
`67_collate_strict.sql`; difftest now sorts the (deliberately unordered)
`table_list` rows and canons `missing datatype`; self-checks grew to **827**;
all 67 corpus scripts pass; ASan-clean.
Milestone 33 (this tag): **rowid / _rowid_ / oid column references** — the
implicit rowid of every table now resolves as a column in SELECT, WHERE,
ORDER BY, GROUP BY, HAVING, aggregates, subqueries, RETURNING, and
UPDATE/DELETE WHERE clauses, matching sqlite's exact semantics: a real
column named rowid/_rowid_/oid shadows the alias; unqualified rowid with 2+
FROM tables is ambiguous; `t.rowid` works for any FROM table in a join
(joined rows carry per-table rowids, NULL when a LEFT/RIGHT/FULL join pads
a table); on an INTEGER PRIMARY KEY table rowid IS that column (result
headers print the column's name, and SET/INSERT rowid rewrite the column);
`INSERT INTO t(rowid, ...)` and `UPDATE t SET rowid = ...` work with
sqlite's type rules (NULL auto-assigns on insert, NULL/non-integral is a
datatype mismatch, collisions report `UNIQUE constraint failed: t.rowid`,
integral REALs convert). Row grew a per-join `rids` array (40B struct, SZ_ROW
bumped), the VDBE gained `OP_ROWID` (with group-representative and
aggregate-member contexts so rowid reads the right row under GROUP BY), and
explain names it Rowid. Self-checks grew to **879**; the corpus gained
`70_rowid.sql` and passes 70/70; ASan-clean on a rowid join/churn workload
(the map-array sizing for rowid column lists was caught and fixed under
ASan).
Milestone 36 (this tag): **evidence/ port + the gaps it shook out** — the
sqllogictest `evidence/slt_lang_*` files (aggfunc, createtrigger, createview,
dropindex, droptable, droptrigger, dropview, reindex, replace, update)
landed as `tests/corpus/98-107`. The port surfaced five real engine gaps,
all now closed and diff-verified against sqlite3 3.51: the bitwise
operators `<< >> & |` (tokenizer + parser precedence + VM/`eval_binary`
coercion, including negative-shift direction flips and `1<<63` i64 wrap),
the postfix `NULL`/`NOT NULL` operators (shorthands for `IS NULL` /
`IS NOT NULL`), the `REPLACE INTO` alias for `INSERT OR REPLACE`, rejection
of `count(DISTINCT *)` (`near "*": syntax error`), and SUM's
`integer overflow` error when an all-integer accumulation exceeds i64
(3.4x+ behavior; AVG stays real and never errors). Two harness bugs were
fixed too: `sqllogictest_import.py` no longer drops the CREATE TABLE setup
after an `onlyif <engine>`/`halt` pair, and `difftest.py`'s pty path feeds
stdin from a thread so scripts over the ~64KB pipe buffer (like the 104KB
`77_slt_select4.sql`) can't deadlock sqlite3 against a full output buffer.
Self-checks: 912/912; corpus: 107 scripts, 1 known divergence
(`66_explain_bytecode.sql`, flow's own opcode names by design).

Milestone 37 (this tag): **import-filter shrink + the mismatches it shook
out** — `sqllogictest_import.py`'s UNSUPPORTED list was audited against what
the engine now implements and slimmed (aliases, `FROM (SELECT ...)`
subqueries, COLLATE, LIMIT-OFFSET, QUOTE, RANDOM, ZEROBLEN, REGEXP no
longer gate records), letting ~1.8M more sqllogictest records reach the
corpus; all `slt_*` scripts were regenerated at their slice recipes. The
widened net surfaced three real engine gaps, all fixed and diff-verified:
`SELECT DISTINCT` over multi-table joins now dedups (the unsorted full-scan
fallback was missing from the tree-walker join path), `NOT INDEXED` /
`INDEXED BY` plan hints are parsed and ignored, and the `ALL` quantifier in
aggregate calls (`AVG(ALL x)`) is accepted. Corpus: 107 scripts, 1 known
divergence; self-checks: 912/912.

Milestone 35: **second sqllogictest port** — twenty more sources —
the classic `select1-5` files plus `random/select`, `random/aggregates`,
`random/groupby`, and `random/expr` slices — landed as `tests/corpus/74-93`
(~6,500 statements), pushing the corpus to 93 scripts. Every record that
survives the `sqllogictest_import.py` subset filter (which drops
parenthesized FROMs, table aliases, and other unported syntax) diffs
byte-identical against the system sqlite3 on the first run — zero semantic
mismatches to fix — and the aggregate/group-by coverage (288 aggregate
queries per `random/groupby` slice) exercises the VDBE's grouping and
sorter paths against real randomized data.
Milestone 32 (this tag): **long text end-to-end + a feasible leaf split** —
text is no longer truncated anywhere in the pipeline: literals are read
straight from the original SQL via the token's start/len (the old 64-byte
tokenizer raw buffer silently cut every literal to 62 chars), `Value.txt`
grew from 512 bytes to the 4096-byte page ceiling, and every producer —
concat/printf/quote/hex/unhex/substr/replace/trim/fold/length — was
un-capped and re-verified against sqlite3 (`length()` now returns the byte
length for blobs; blob serials >= 12 decode as blobs, not text; upper/lower
no longer cap at 63). To avoid the 7.6x memory blow-up of a 4KB inline
buffer, `Value` now stores its text behind a pointer (40 bytes vs 544), so
copies stay cheap — the deepsplit insert ratio improved to **3.4x** (from
4.6x at m31, and from a 9.9x regression measured with the inline buffer).
The leaf b-tree split became feasibility-aware: the naive n/2 split point
ignored the pending cell's size, so a large record overflowed whichever
half received it (mixed-size inserts died with "page overflow"); the split
now walks outward from the middle until both halves fit the pending cell
(prefix sums of cell sizes) and reports `row too large` when no split
exists. Self-checks grew to **850**; the corpus gained `69_long_text.sql`
and passes 69/69; ASan-clean on mixed-size churn (800-row churn with
25-3000 char values matches sqlite3 exactly).
Milestone 30 (this tag): **VACUUM, ANALYZE, and REINDEX** — `VACUUM`
rebuilds the whole main-schema file (fresh page-1 catalog, compacted table
and index b-trees, then the views/triggers/stat1 records) and swaps it
in place, keeping every attached schema alive via a full `db_reload_all`;
`VACUUM INTO 'file'` writes the compacted copy and (matching sqlite)
refuses an existing target with `output file already exists`. `ANALYZE`
populates `sqlite_stat1` with sqlite's exact `N avg1 avg2...` shape
(rowcount plus avg rows per distinct prefix, `ceil(rowcount / distinct)`)
and bare `ANALYZE` covers every table/index; `REINDEX` (bare, by table,
by index, or by collation name) rebuilds each index b-tree and frees the
old one so `integrity_check` stays clean. Three deep bugs were fixed along
the way: (1) root splits — `btree_insert`/`idx_insert` return the NEW root
page when a split moves the root, and the VACUUM/REINDEX rebuild loops now
re-point `rp` at every insert (previously the split pages leaked as
`Page N: never used` and the catalog kept pointing at a truncated tree);
(2) a stale pager cache after the in-place swap — `pager_open` now
invalidates every slot so the post-VACUUM reload can't read pre-swap
pages (in-session and reopened counts disagreed); (3) `fmt_i64`'s return
value is the length, so the stat1 avg digits no longer write garbage NULs
into the record. The corpus gained `68_vacuum_analyze_reindex.sql`;
self-checks grew to **840**; all 68 corpus scripts pass; ASan-clean.
Milestone 6 (this tag): **expression
completeness** — `LIKE`/`GLOB`/`ESCAPE`, `IN`/`NOT IN`, `BETWEEN`,
`IS`/`IS NOT`, searched and simple `CASE`, `CAST`, `%` (modulo, with
SQLite's integer/real semantics), **scalar functions** (`length`, `upper`,
`lower`, `abs`, `round`, `coalesce`, `ifnull`, `nullif`, `typeof`,
`substr`, `instr`, `replace`, `trim`/`ltrim`/`rtrim`, `hex`, scalar
`min`/`max`), `SELECT DISTINCT`, `count(DISTINCT x)` and other
DISTINCT aggregates, and `ORDER BY <ordinal>` (a bare integer in ORDER BY
resolves to the result column, like `resolveOrderByTerm`). Two correctness
fixes landed along the way: real literals now parse through C `strtod`
(correctly-rounded — the old digit accumulator flipped `round(2.675, 2)` to
2.68), and `round()` matches sqlite3's n==0 half-away-from-zero path instead
of libc printf's banker's rounding. Milestone 7 (this tag): **subqueries
and CTEs** — scalar subqueries (`(SELECT max(x) FROM t)`), `IN`/`NOT IN
(SELECT ...)` (semi-join), `EXISTS`, `FROM (SELECT ...)` derived tables
(with optional alias, including unaliased), and `WITH` common table
expressions (chained, and usable inside subqueries). Subqueries with a
single FROM table run inside the VDBE (folded to literals at compile time
when scalar, so the tree-walker only pays when a subquery joins); join
subqueries materialize into temp tables. Milestone 8 (this tag): **set
operations and views** — `UNION`/`UNION ALL`, `INTERSECT`, `EXCEPT` (each
arm runs as its own SELECT; the results fold strictly left-to-right with
equal precedence, exactly matching real SQLite — which deviates from the SQL
standard's tighter INTERSECT binding), compound `ORDER BY` (ordinals and
output-column names) and `LIMIT`, per-arm width checking with sqlite's error,
and `CREATE VIEW` / `DROP VIEW` with select-through-view queries: view
bodies are stored as raw SQL text in the catalog (like `sqlite_master.sql`),
re-parsed lazily on reference, and expanded into temp tables — so views
chain (a view over a view), work in joins, subqueries, and set operations,
and survive across runs. Milestone 9 (this tag): **constraints** — `DEFAULT
(expr)` (constant expressions only, matching sqlite's "not constant" error),
`NOT NULL`, column- and table-level `CHECK`, column/table-level `UNIQUE`, and
`PRIMARY KEY` in all three flavors (the INTEGER rowid alias, non-integer
columns, and composite `PRIMARY KEY (a, b)`), enforced on INSERT and UPDATE
with sqlite's exact constraint-failure messages. UNIQUE/PK constraints are
backed by implicit `sqlite_autoindex_*` unique b-trees (named exactly like
real SQLite). `INSERT ... VALUES (...), (...)` multi-row forms (atomic per
statement — a failing tuple aborts the whole insert) and `INSERT ... DEFAULT
VALUES` are supported, and a `sqlite_master` pseudo-table now exposes the
catalog (type/name/tbl_name/rootpage/sql) for introspection. Milestone 10
(this tag): **FROM table aliases and LIMIT/OFFSET** — `FROM t AS a` and
SQLite's implicit `FROM t a` aliases, table-qualified column references
(`a.x`) and qualified stars (`a.*`) that expand only that table's columns,
alias-aware resolution in WHERE/GROUP BY/HAVING/ORDER BY, joins, subqueries
and set operations (with the real table name hidden behind an alias, exactly
like SQLite), plus `LIMIT n OFFSET m` and the legacy `LIMIT m, n` form
applied after sorting, in subqueries, and on compound SELECTs. Milestone 11
(this tag): **ALTER TABLE** — `RENAME TO` (indexes are retargeted to the new
table name, implicit `sqlite_autoindex_*` names are rewritten like SQLite's,
and catalog rows are rewritten on page 1 so the rename persists), `ADD
COLUMN` (literal defaults backfill existing rows; `DEFAULT (expr)` parses but
is rejected at step time when the table has rows — exactly SQLite's rule;
PK/UNIQUE/AUTOINCREMENT additions are refused), `RENAME COLUMN` (index
catalog rows store column *indices*, so indexes stay valid with no rewrite),
and `DROP COLUMN` (every row's record is rewritten, PK/UNIQUE/only-column
drops are refused; indexes referencing the dropped column are removed — the
one deliberate divergence, where SQLite leaves a dangling broken index).
Milestone 12 (this tag): **INSERT conflict resolution** — the `OR
IGNORE / REPLACE / ABORT / FAIL / ROLLBACK` clauses with SQLite's exact
multi-row semantics (IGNORE skips just the conflicting tuple, REPLACE
overwrites, FAIL keeps the tuples already written and errors, ABORT rolls
back the whole statement, ROLLBACK aborts the entire transaction), plus the
`ON CONFLICT [(target)] DO NOTHING / DO UPDATE` upsert with `excluded.*`
references and a `WHERE` filter. The conflict target is validated at prepare
time exactly like SQLite: it must match a PRIMARY KEY or UNIQUE constraint
by name list, order, and count, and a non-matching target errors before any
row is touched. The `||` string-concatenation operator was added (it was
missing from the tokenizer) and works in all three evaluators.
Nothing binds to the C `sqlite3` library: every token, AST node, instruction,
record byte, journal record, index key, joined row, subquery result, view
body, and page is Flow code.

### Table aliases and LIMIT/OFFSET (milestone 10)

**FROM aliases** are a per-entry parallel array on the SelectStmt
(`from_alias`, empty = none): the parser accepts `AS name` and SQLite's
implicit `FROM t name` form (guarded against clause keywords, so `FROM t
WHERE ...` is not misread as an alias). Resolution is alias-aware everywhere
through one choke point — `resolve_select_full` passes `from_alias` into
`resolve_expr_cols_multi`, whose qualifier match tries the alias first and
the real table name only when the entry is unaliased, so `SELECT t.a FROM t
AS a` fails with "no such column" exactly like SQLite. Subquery aliases
reuse the same machinery (they already lived in `from_tables`).

**Qualified stars** (`a.*`) carry the qualifier on the SelCol
(`star_tab`). A `star_range` helper resolves a star to the FROM-index range
it expands to (one entry for a qualified star, all entries for `*`), and
all twelve expansion sites — width calcs, row copies, headers, ORDER BY
ordinals, compound arm widths, and the VDBE compiler (single-table, where
the qualifier must name the table or its alias) — funnel through it.
Unknown qualifiers are rejected at resolution time with "no such table".

**LIMIT/OFFSET** parse `LIMIT n OFFSET m` and the legacy `LIMIT m, n`
(offset m, limit n). A `limit_apply(sel, count, &skip)` helper computes the
kept count and the first kept row; every executor — tree-walker, VDBE, and
the compound merge (whose ORDER BY/LIMIT/OFFSET come from the last arm) —
applies the skip before copying, so offset semantics are uniform: rows
`[offset, offset + limit)`, 0 rows when the offset is past the end.

### Constraints (milestone 9)

**Column defs** carry their constraints inline: `ColDef` gained
`pk`/`pk_rowid` (rowid-alias flag), `notnull`, `unique`, `has_default`, and
a `dflt` text buffer; the `CreateStmt` carries table-level `PRIMARY KEY
(a, b)` and `UNIQUE (a, b)` column groups plus a `CHECK (expr)` list. The
catalog record on page 1 was extended with these per-column fields and the
table's check texts, so constraints survive a close/reopen (verified by the
self-check's reopen section and the corpus). `DEFAULT` values are stored as
raw SQL text and evaluated at INSERT time — a small constant-expression
walk rejects column references at CREATE (sqlite's "default value of column
[...] is not constant"), and `CURRENT_*` defaults fail loudly since the
engine has no wall clock. `CHECK` texts are re-parsed against the candidate
row (`eval_expr` on the pre-insert/update row) for both INSERT and UPDATE.

**Enforcement order** mirrors SQLite: affinity is applied to provided
values first, then rowid assignment (an INTEGER PRIMARY KEY NULL
auto-assigns from `next_rowid`), then NOT NULL, then CHECK, then the rowid
uniqueness guard, then the implicit unique indexes (which also reject the
composite cases — the error names all columns, `UNIQUE constraint failed:
u.a, u.b`, like sqlite). Rowid allocation skips explicit high values
(`next = max + 1`), so `INSERT INTO t(id) VALUES (2)` then a NULL-rowid
insert lands on 3, never colliding. Each constraint group becomes a
`sqlite_autoindex_<table>_<n>` b-tree (numbered per-table like SQLite,
zero-padding-free), created at CREATE TABLE time and dropped with the table.

**Multi-row `VALUES`** inserts tuple by tuple into the same statement-scoped
transaction: a constraint failure on any tuple returns the error and rolls
back the whole statement, leaving the table unchanged (sqlite semantics, and
pinned by a corpus check). `INSERT ... DEFAULT VALUES` materializes one row
of all-default values. The `sqlite_master` pseudo-table is built on demand
from the in-memory catalog (tables, views, then indexes) as a temp table, so
it composes with WHERE/ORDER BY/subqueries like any other table; `CREATE
TABLE sqlite_master`/`DROP TABLE sqlite_master` are rejected with sqlite's
errors, and the corpus never selects its `sql` column (sqlite stores the
original CREATE text; this engine does not).

## Status

| Piece | Status |
|-------|--------|
| SQL lexer (`src/tokenizer.flow`) | ✅ words, numbers, strings (`''` escapes), operators (`<>`), `--` and `/* */` comments |
| SQL parser (`src/parser.flow`) | ✅ CREATE / DROP / INSERT / UPDATE / DELETE / SELECT, WHERE, GROUP BY + HAVING, multi-column ORDER BY (incl. ordinals), LIMIT, aggregates, `AS` aliases, `table.col` qualifiers, multi-table `FROM a, b` + `JOIN .. ON` + `LEFT/RIGHT/FULL [OUTER] JOIN .. ON`; **RETURNING** (expressions, aliases, `*`, ORDER BY/LIMIT on UPDATE/DELETE); **`UPDATE ... FROM`** (comma / INNER-JOIN-shaped multi-table targets, aliases); **row values** `(a,b)` as IN probes / list elements / comparison operands, desugared to per-column chains with SQLite's prepare errors; **`ALTER TABLE`**: `RENAME TO`, `ADD [COLUMN]`, `RENAME [COLUMN]`, `DROP [COLUMN]`; expressions: `LIKE`/`GLOB`/`ESCAPE`, `IN`, `BETWEEN`, `IS`, `CASE`, `CAST`, `%`, scalar functions, `DISTINCT` (SELECT + aggregates); **subqueries**: scalar, `IN`/`NOT IN (SELECT)`, `EXISTS`, `FROM (SELECT)` (aliased or not); **CTEs**: `WITH [RECURSIVE] name [(col, ...)] AS (SELECT ...)`, recursive CTEs (seed + self-referencing last arm, UNION/UNION ALL delta iteration, transitive closure), and `WITH` before `INSERT`/`UPDATE`/`DELETE` (3.35+); **set ops**: `UNION`/`UNION ALL`/`INTERSECT`/`EXCEPT` (left-assoc, equal precedence); **views**: `CREATE VIEW` / `DROP VIEW`; **window functions**: `OVER (PARTITION BY ... ORDER BY ... [ROWS|RANGE] frame)`, aggregate + ranking (`row_number`/`rank`/`dense_rank`/`ntile`/`cume_dist`/`percent_rank`) + value (`lag`/`lead`/`first_value`/`last_value`/`nth_value`) families, `NULLS FIRST/LAST`, bare (`AS`-less) aliases, the `WINDOW name AS (...)` clause with `OVER name` override rules, and `FILTER (WHERE ...)` on window + plain aggregates; **UPSERT**: `ON CONFLICT [(target)] DO NOTHING / DO UPDATE SET ... [WHERE ...]` with `excluded.*`; **`INSERT ... SELECT`** (column lists, stars, ORDER/LIMIT, GROUP BY, UNION, joins); `TRUE`/`FALSE` weak keywords |
| Engine (`src/engine.flow`) | ✅ catalog, affinity, PK autoincrement, NOT NULL, DML; **RETURNING** for INSERT/UPDATE/DELETE (select-then-write two-phase for UPDATE/DELETE, LIMIT restricts the DML, scan-order emission); **UPDATE ... FROM** (joined-row evaluation for SET/WHERE, last-match-wins odometer, RETURNING target-only); **row-value IN** executed column-wise in both the VDBE fold and the tree walker; **ALTER TABLE** rewrites catalog rows + row records on disk (with backfill, index retarget/rename, and rowid-safe delete+reinsert row rewrites); SELECT runs through the VDBE; **joins** run through the nested-loop / hash join executor; subqueries/CTEs materialize into in-memory temp tables (shadowing real tables, dropped per statement); recursive CTEs iterate seed → delta → accumulator (dedup for UNION) with the recursive term running against each delta; **compound SELECTs** merge arm results left-to-right with sqlite-matching semantics; **views** expand to temp tables on reference; **window functions** run as a post-scan pass (partition → sort → frame → compute) over the selected rows, with the VDBE path kept for window-free SELECTs; named windows resolve via base+override merge; FILTER skips excluded rows; **upsert** runs DO UPDATE on the conflicting row with `excluded.*` folded per tuple and ON CONFLICT taking precedence over OR clauses; INSERT ... SELECT executes the source through the full SELECT pipeline (width-checked against the column list like SQLite) |
| Value system (`src/value.flow`) | ✅ 5 storage classes, type affinity, comparison rules |
| Engine (`src/engine.flow`) | ✅ catalog, affinity, PK autoincrement, NOT NULL, DML; SELECT runs through the VDBE; **joins** run through the nested-loop / hash join executor |
| **VDBE (`src/vdbe.flow`)** | ✅ AST → bytecode compiler + stack VM (`OP_Column`, `OP_IfNot`, `OP_AggStep`, `OP_ResultRow`, …), prepared execution, result-buffer sorter |
| **Bench (`src/bench.flow`)** | ✅ diff harness (VDBE ≡ tree-walker on every query) + timing table |
| **Pager (`src/pager.flow`)** | ✅ 4096-byte pages, 32-slot page cache with dirty write-back, 100-byte page-1 header, freelist, fresh pages initialized as valid empty leaves (no all-zero pages) |
| **Transactions (`src/pager.flow`)** | ✅ rollback journal, BEGIN/COMMIT/ROLLBACK, statement savepoints, named SAVEPOINT/RELEASE/ROLLBACK TO, hot-journal crash recovery at open |
| **Record format (`src/record.flow`)** | ✅ varints, SQLite serial types, record encode/decode |
| **B-tree (`src/btree.flow`)** | ✅ table b-trees: leaf/interior cells, split inserts, leaf delete, in-order cursor |
| **Indexes (`src/idxtree.flow`)** | ✅ index b-trees (unique + non-unique), `CREATE/DROP INDEX`, backfill, DML maintenance, WHERE lookups |
| **Persistence** | ✅ tables/rows/indexes survive close/reopen and separate processes |
| Self-test demo (`src/main.flow`) | ✅ **791/791 checks pass**, exit code 0 |
| Interactive shell (`src/repl.flow`) | ✅ persistent REPL over stdin (`repl.db`) |
| **Triggers (`src/engine.flow`)** | ✅ `CREATE/DROP TRIGGER`, BEFORE/AFTER/INSTEAD OF, `NEW`/`OLD`, `WHEN`, `UPDATE OF`, `RAISE(...)`, firing order, recursion limit, persistence |
| **Differential tests (`tests/`)** | ✅ 64 SQL scripts — 60 hand-written (incl. transactions, indexes, joins, **LEFT/RIGHT/FULL JOIN**, expression-completeness, **subqueries, CTEs, ALTER TABLE, conflict resolution, triggers, correlated subqueries, a realistic e-commerce workload, ATTACH, VALUES/savepoints/pragmas**) + 4 sqllogictest ports (1,700+ statements), output-identical to the system `sqlite3` CLI |

## Running

Requires the Flow compiler (tested with 0.9.0). The module system used here
ships in the full-language surface, so use the python host:

```bash
# self-verifying demo (exit 0 == all checks passed); writes flow_test.db
FLOW_HOST=python flow run src/main.flow

# interactive shell — persists into repl.db, reopen it any time
FLOW_HOST=python flow run src/repl.flow
sqlite> CREATE TABLE t(a INTEGER, b TEXT);
sqlite> INSERT INTO t VALUES (1, 'one');
sqlite> SELECT * FROM t;
a|b
1|one

# cross-run persistence demo (two separate processes)
FLOW_HOST=python flow run src/persist_write.flow   # writes scratch.db
FLOW_HOST=python flow run src/persist_read.flow    # verifies the data survived

# differential tests: every corpus script must produce output byte-identical
# (after normalization) to the system sqlite3 CLI
python3 tests/difftest.py   # 27 scripts (23 hand-written + 4 sqllogictest ports), 0 mismatches
python3 tests/difftest.py 03_where.sql   # run one script

# regenerate the sqllogictest-derived corpus files (needs the raw .test files)
python3 tests/sqllogictest_import.py sel0.test > tests/corpus/24_sqllogictest_select.sql

# verify a milestone tag from a pristine clone (clones the repo into a temp
# dir, checks out the tag, forces a rebuild, runs the self-test + corpus)
tests/verify_clean.sh              # newest tag reachable from HEAD
tests/verify_clean.sh milestone-2  # any specific tag/branch/commit

# transaction crash-recovery demo: txn_write "crashes" mid-transaction,
# leaving a hot journal; txn_recover reopens and proves the rollback
FLOW_HOST=python flow run src/txn_write.flow    # writes txn_demo.db + journal, then "crashes"
FLOW_HOST=python flow run src/txn_recover.flow  # rolls back the hot journal, verifies
```

## Architecture

```
src/
├── value.flow     # storage classes + affinity + comparison (vdbemem.c analog)
├── tokenizer.flow # SQL lexer → token stream
├── ast.flow       # statement/expression types; expressions in a flat arena
├── parser.flow    # recursive-descent parser → Stmt + Expr arena
├── dbtypes.flow   # shared Row/Table/Database types + expression resolvers
│                  # (imported by engine + vdbe to avoid a module cycle)
├── pager.flow     # 4096-byte pages, page cache, page-1 header, freelist,
│                  # rollback journal: tx state, journal write, commit/rollback,
│                  # statement savepoints, hot-journal crash recovery
├── record.flow    # varints, serial types, record encode/decode
├── btree.flow     # SQLite table b-trees: cells, split insert, delete, cursor
├── idxtree.flow   # SQLite index b-trees: sort-order-preserving key encoding,
│                  # unique + non-unique, prefix seeks (index lookups)
├── engine.flow    # catalog on page 1, DML, persistence; single-table SELECT
│                  # → VDBE; multi-table FROM → join executor (nested-loop +
│                  # hash). exec_select_tree keeps the old tree-walker as the
│                  # bench baseline; finish_select is the shared post-scan
│                  # pipeline (GROUP BY / aggregates / ORDER BY / projection)
├── vdbe.flow      # SELECT bytecode: opcodes, compile_select (AST → program),
│                  # stack VM (vdbe_run), accumulator slots, result-buffer sort
├── main.flow      # self-testing demo (762 checks, incl. joins + RETURNING + CTAS)
├── repl.flow      # persistent interactive shell
├── bench.flow     # VDBE vs tree-walker: result-diff harness + timing table
├── persist_write.flow / persist_read.flow  # cross-run persistence demo
├── txn_write.flow / txn_recover.flow       # crash-recovery demo (hot journal)
└── compile_check2.flow  # storage-stack driver (insert storm, reopen, delete)
```

```
tests/
├── difftest.py    # differential harness: flow REPL binary vs system sqlite3
├── bench_cli.py   # differential latency micro-benchmark (see below)
└── corpus/*.sql   # 45 SQL scripts: DDL, DML, WHERE, ORDER BY, aggregates,
                   # grouping, NULLs, type ordering, arithmetic, strings,
                   # affinity, errors, PKs, aliases, qualified names,
                   # transactions, indexes, joins, subqueries, CTEs,
                   # triggers, correlated subqueries
```

### Latency benchmark (`tests/bench_cli.py`)

`python3 tests/bench_cli.py` times every corpus script through both engines
— the compiled flow REPL binary (fresh `repl.db`) and the system `sqlite3`
CLI on a disk-backed db — with a warm-up plus 9 timed runs each, taking the
**median**, and subtracting a per-script **bracketed startup baseline**
(empty input measured immediately before and after each script, so
background load is shared). Per-script and per-statement latencies are
reported with the flow/sqlite ratio; scripts whose net time falls below the
noise floor are flagged `~` and excluded from the geomeans.

On a 2020 M1 MacBook Air, mid-2026: **overall wall time 1.1× sqlite3**,
**geomean per-script 1.4–1.6×**, **geomean per-statement 1.4–1.6×** over
the 3,435-statement corpus. The pattern: small DDL/DML scripts run 2–5×
slower (per-statement ~0.1–0.9 ms vs ~0.05–0.4 ms), while the large
statement-heavy scripts — the sqllogictest ports, triggers, correlated
subqueries — sit at **0.4–1.3× sqlite3**, i.e. within a factor of one.

### Differential testing (milestone 5)

`tests/difftest.py` runs every script in `tests/corpus/` through both the
compiled flow REPL binary (`~/flow/build/repl`, fresh `repl.db` per script)
and the system `sqlite3 -header :memory:`, then diffs the normalized output
streams. Errors map to canonical tokens ("no such table", "unique",
"parse error"...) so wording differences don't count. This harness found and
fixed a batch of real semantic bugs:

- **TEXT in arithmetic coerces to 0, not NULL** — `'abc' + 1` is `1` in
  SQLite (non-numeric text becomes INTEGER 0); SUM/AVG coerce text per
  `sumStep` semantics so `SUM('x')` is `0.0` (REAL), and `SUM(a)+1` works
  with aggregates nested anywhere in an expression.
- **Three-valued AND/OR** — `NULL AND 1` is NULL, `0 AND NULL` is 0,
  `NULL OR 1` is 1, `0 OR NULL` is NULL (previously all were plain 0/1).
- **Parser gaps** — `AS` aliases, `table.column` qualified references,
  `<>`, and `--`/`/* */` comments; parse errors now abort the statement
  instead of being silently swallowed.
- **SELECT ·** returns rows in rowid order (insert order had been used),
  empty result sets print no header (like sqlite3), and column headers match
  sqlite3 byte-for-byte (aliases, qualifier-stripped bare columns, raw SQL
  text for expressions).

Modules are wired through `flow.toml` `[paths] sqlite = "src"`, so
`import sqlite.parser { ... }` etc.

### Transactions (milestone 6: the rollback journal)

A transaction is made durable through a **rollback journal**: the first time
a statement modifies a page, the page's pre-modification content is appended
to `<database>-journal` (a documented 28-byte header + 4104-byte records;
real sqlite3 3.47+ adds a nonce/checksum we don't need since only this
engine reads the journal back). `COMMIT` flushes all pages then deletes the
journal; `ROLLBACK` (or a crash detected at next open) rewinds the file by
restoring those originals. Statement-level savepoints (`pager_stmt_begin` /
`pager_stmt_rollback`) record the journal length before each statement, so a
failed statement inside an explicit transaction undoes only itself while the
transaction stays open — exactly sqlite3's semantics. Autocommit wraps every
write statement in its own transaction. `db_close` rolls back an open
transaction like sqlite3; `db_crash`/`pager_crash` simulate a crash by
flushing pages and closing while leaving the journal hot, which the next
`db_open`'s recovery rolls back. Transaction semantics (`BEGIN` nested error,
no-transaction `COMMIT`/`ROLLBACK` errors, statement-error behavior) are
verified in the self-test demo and differential corpus.

### Subqueries and CTEs (milestone 7)

Subqueries come in four shapes and each is handled where it appears:

- **Scalar** `(SELECT expr ...)` — evaluated on demand. In the VDBE path the
  subquery is compiled and *executed at compile time*, folded into a literal
  (or NULL for the empty case), so a scalar subquery in a hot loop costs one
  run, not one per row (the bench shows 187× vs the tree-walker's
  per-row evaluation). The tree-walker runs it per row via a shared
  `exec_select_stmt` runner.
- **`IN` / `NOT IN (SELECT ...)`** — the parser builds a left-`=`-values
  chain from a materialized one-column result (a semi-join), preserving
  SQLite's three-valued semantics for NULL keys.
- **`EXISTS`** — a boolean over the subquery's non-emptiness.
- **Derived tables** `FROM (SELECT ...)` and **`WITH` CTEs** — materialized
  into in-memory *temp tables* appended to the catalog (prefixed with a
  non-identifier byte so they can never collide with a user table, shadowing
  a real table of the same name), dropped at statement end. Subqueries whose
  body joins multiple tables route to the tree-walker; single-table bodies
  run through the VDBE.

Correlated subqueries (referencing the outer row) are not supported yet —
the parser rejects column references that don't resolve.

### Set operations and views (milestone 8)

**Compound SELECTs** parse to a flat arm list (arm 0 is the select itself,
arms 1..n live in the parser's subs pool, with a set operator between
consecutive arms). Each arm runs as an ordinary SELECT — the whole machinery
from earlier milestones (CTEs, subqueries, joins, views) composes inside
arms — and the results then fold strictly left-to-right. Real SQLite gives
`UNION`/`INTERSECT`/`EXCEPT` *equal* precedence and left-associates them
(verifying `SELECT 1 UNION SELECT 2 INTERSECT SELECT 2` → `2` exposed that
this deviates from the SQL standard, which binds INTERSECT tighter — the
engine matches SQLite, not the standard). `UNION`/`INTERSECT`/`EXCEPT`
deduplicate row-wise (NULL == NULL); `ALL` variants keep duplicates via
per-distinct-row multiplicities. When `UNION` dedups numerically-equal rows
of different storage classes the **rightmost arm's value survives**
(`SELECT 1 UNION SELECT 1.0` → `1.0`, matching SQLite's sorter, which emits
the last of each equal run); `INTERSECT`/`EXCEPT` keep the left operand's
value, and `UNION ALL` never merges. The last arm's `ORDER BY` (ordinals or
leftmost-arm output column names) and `LIMIT` apply to the merged result;
per-arm width mismatches raise sqlite's exact "SELECTs to the left and right
of UNION..." error; `ORDER BY`/`LIMIT` before the final arm are parse
errors like sqlite. Compound selects (and anything containing one, e.g. a
`UNION` inside an `IN` subquery) route to the tree-walking executor — the
VDBE path stays join-free, so compounds are single-executor by design.

**Views** store only their body as raw SQL text in the page-1 catalog (a
`"view"` row: type, name, sql — the same shape as `sqlite_master.sql`), so
they persist across runs and re-parse on every reference; body text is
capped at 63 bytes by the engine's Value text limit. A `FROM v` reference
expands at materialization time: the stored SQL is parsed with a fresh
parser, executed, and the result materialized as a statement-scoped temp
table named `v` — so views chain (a view whose body reads another view),
work inside subqueries, joins, and set operations, and are re-evaluated per
statement (base-table changes show through). Circular references are cut by
a 64-level expansion guard (SQLite: "too many levels of view expansion").
`DROP VIEW` removes the catalog row; `DROP TABLE v` on a view errors with
"use DROP VIEW to delete view" like SQLite.

### INSERT conflict resolution (milestone 12)

`INSERT OR <resolution> INTO ...` accepts IGNORE, REPLACE, ABORT, FAIL, and
ROLLBACK, and the trailing `ON CONFLICT` upsert clause is parsed and executed
with SQLite's semantics. For a multi-row insert, each tuple is processed in
order and the conflict mode decides the outcome: **IGNORE** skips the tuple
and keeps going; **REPLACE** deletes the conflicting row(s) and inserts the
new one (indexes included); **FAIL** leaves the tuples already written intact
and errors; **ABORT** rolls back the whole statement; **ROLLBACK** aborts the
entire enclosing transaction (rc 3 propagates up through `db_run`).

The upsert form `INSERT ... ON CONFLICT [(col, ...)] DO NOTHING` / `DO
UPDATE SET col = expr, ... [WHERE cond]` reuses the UPDATE SET grammar and
its expression evaluator: inside the SET and WHERE expressions, an
unqualified column reference reads the *existing* row, and `excluded.col`
names the proposed row's columns — `excluded.*` is folded into a literal
per conflicting tuple (unwound between tuples, so multi-tuple upserts see
fresh values), so `b = excluded.b || '!'` appends to the new value. The
optional conflict target must name a PRIMARY KEY or UNIQUE constraint
exactly — same columns, same order, same count — validated before the first
row is processed, so `ON CONFLICT (a, b)` against a single-column PK errors
with "ON CONFLICT clause does not match any PRIMARY KEY or UNIQUE
constraint" before any write, exactly like SQLite. `OR IGNORE` / `OR
REPLACE` combined with `DO UPDATE` follow SQLite: the upsert clause wins
over the OR clause. INSERT ... SELECT (milestone 20) runs the source through
the full SELECT machinery and accepts the same trailing ON CONFLICT forms.

### Correlated subqueries (milestone 14)

Subqueries can now reference columns of the enclosing query —
`WHERE EXISTS (SELECT 1 FROM b WHERE b.x = t.y)`, `t.y IN (SELECT ...
WHERE ... = t.y)`, and scalar `(SELECT ... FROM b WHERE b.x = t.y)` in the
SELECT list, WHERE, HAVING, or GROUP BY. Each executing SELECT pushes a
scope frame (its FROM tables + aliases) onto a stack on the Parser; the
`EX_SUBQ` evaluator attaches the current outer row to the innermost frame
before running the subquery, and column resolution that fails against the
current FROM falls back through the frames innermost-outward, marking the
`EX_COLUMN` node with a negative table index (`-depth - 1`) so the evaluator
reads the cell from the right outer row. `EXISTS` is a first-class
subquery kind (it never errors on zero rows), and `NOT IN` keeps SQLite's
NULL trap (any NULL in the subquery result makes every comparison NULL).

Scoping matches SQLite: unqualified names bind to the nearest frame that
has the column (ambiguity inside the current scope is still an error),
qualified names must match a frame's table name or alias, and correlation
two levels deep works (`EXISTS (SELECT 1 FROM b WHERE EXISTS (SELECT 1
FROM c WHERE c.r = b.q AND b.q = a.p))`). The tree-walking join executor
handles correlated statements (the VDBE folds subqueries at compile time
and is guarded against correlated columns), UPDATE and DELETE wrap their
candidate-row scans in a frame so their WHERE subqueries correlate per row,
and correlated subqueries work inside views and joins. Every form is
verified byte-identical to the system sqlite3 (corpus `41_correlated.sql`
and 50 new self-checks).

### Triggers (milestone 13)

`CREATE TRIGGER [IF NOT EXISTS] name [BEFORE|AFTER|INSTEAD OF] INSERT |
UPDATE [OF col, ...] | DELETE ON table BEGIN ... END` is parsed, validated
at CREATE time (table/view existence, NEW/OLD column names, body statement
resolution — same errors as SQLite), persisted as a catalog row (`["trigger",
name, tbl_name, sql, body]` in the page-1 b-tree), and reloaded on reopen,
so triggers survive restarts and transactions.

At fire time the body is re-parsed fresh and every `NEW.x` / `OLD.x`
reference is folded to a literal from the affected row, then the statements
run through the normal executor (subqueries, CTEs and `||` all work inside
bodies). BEFORE triggers run after constraint checks and can veto the write
with `RAISE(IGNORE)` (skip this tuple — later triggers in the cascade and
AFTER triggers are skipped too) or abort it (`RAISE(ABORT)` rolls back the
statement, `RAISE(ROLLBACK)` the whole transaction, `RAISE(FAIL)` keeps
prior tuples of the statement). The optional `RAISE(mode, 'msg')` message
propagates through both the tree-walking evaluator and the VDBE (the
message argument is pushed as a normal stack operand).

Semantics match SQLite exactly on the tricky corners: same-timing triggers
fire in **reverse creation order** (most recent first), a trigger that
re-inserts into its own table fires once for the nested insert and is then
blocked by the per-trigger `running` guard (SQLite's recursion limit),
`UPDATE OF` fires only when a listed column appears in SET, OR IGNORE fires
BEFORE triggers but not AFTER, OR REPLACE's internal deletes do not fire
DELETE triggers, INSERT through a view requires an INSTEAD OF trigger (the
view materializes to a temp table and the trigger redirects the write), and
`DROP TABLE` cascades to its triggers while `ALTER TABLE ... RENAME TO`
retargets them. One structural fix this milestone required: the `Value`
text buffer grew from 64 to 512 bytes (with matching `SZ_*` stride
constants), because catalog SQL text — trigger and view bodies — was being
truncated at 63 chars on write, silently breaking reloaded triggers.

### ALTER TABLE (milestone 11)

All four operations rewrite the table's catalog row on page 1 (so they
survive a reopen) and keep the b-tree rows in sync. **`RENAME TO`** walks
every index on the table: implicit `sqlite_autoindex_<t>_<n>` names are
rebuilt with the new table name (SQLite does the same), the index's
`tbl_name` is retargeted, and each index catalog row is rewritten; the table
name change itself is a delete+insert of its catalog row at the same
rowid. **`ADD COLUMN`** appends the column and backfills every existing row
with the evaluated default (delete + reinsert at the same rowid — the
`btree_insert` path rejects duplicate rowids, which surfaced as a subtle bug
where a failed later statement's rollback restored the *un*-backfilled row
and a reload then failed the row-width check). SQLite's ADD COLUMN rules are
matched precisely: PRIMARY KEY / UNIQUE / AUTOINCREMENT additions are
refused, `NOT NULL` without a default is refused on a non-empty table, and a
non-literal default (`DEFAULT (2+3)`, `DEFAULT CURRENT_*`) parses but is
rejected at execution when the table already has rows — "Cannot add a column
with non-constant default". A column-level `CHECK` on an added column is
stored as a table-level check. **`RENAME COLUMN`** only rewrites the column
name: index catalog rows store column *indices*, never names, so indexes
remain valid with zero rewrites. **`DROP COLUMN`** refuses PRIMARY KEY,
UNIQUE, the last remaining column, and unknown names; otherwise every row's
record is rewritten one cell shorter, the column definition is removed, and
indexes referencing the dropped column are dropped — the one deliberate
divergence (SQLite leaves the index behind, broken, and every subsequent
query on the table errors with "error in index ... after drop column"; this
engine removes it so the catalog stays consistent).

Known durability simplification: a crash in the tiny window between `COMMIT`'s
final page flush and the journal deletion would, on reopen, roll back a
committed transaction. Real SQLite closes this window by cross-checking the
database change counter against the journal before considering it hot; ours
does not yet — documented, not silently relied upon.

### Indexes (milestone 3 tag: index b-trees)

`CREATE [UNIQUE] INDEX name ON table (col, ...)` / `DROP INDEX` persist an
index as its own b-tree (`src/idxtree.flow`) whose cells are
**sort-order-preserving key records**: NULL→0x00, INT→0x01 + 8-byte
two's-complement BE with the high bit flipped, REAL→0x02 + IEEE-754 BE with
the float-to-sortable transform, TEXT→0x03 + varint(len) + bytes + 0x00 (the
trailing terminator means no key is a prefix of another), with the rowid
appended as a final INT column so entries with equal key values sort by rowid
— the same key order SQLite's `sqlite_master` indexes use. The tree reuses
the table b-tree's page layout (leaf type 10 / interior type 2, half/half
splits, separator = max key of the left subtree).

- **Unique enforcement** happens on every INSERT/UPDATE and during CREATE
  INDEX backfill: a seek to the first entry ≥ the column-values prefix, then a
  prefix match — with the SQLite rule that multiple NULLs are allowed (the
  check skips rows with any NULL index column).
- **WHERE lookups** (`src/engine.flow` `idx_restrict`): for a top-level
  `col = literal` where an index's leading column is `col`, the engine seeks
  the index to the first entry ≥ the affinity-applied prefix, walks all
  entries sharing that prefix, maps their rowids back to table rows, and
  **re-verifies the WHERE clause** with the engine's own evaluator — so the
  restricted scan is provably equivalent to the full scan it replaces.
- **Maintenance**: INSERT indexes the row; UPDATE deletes the old entry and
  inserts the new one only when an indexed column (or the rowid) changed;
  DELETE removes the entry; DROP TABLE cascades to the table's indexes; DROP
  INDEX frees the tree and its catalog row. All of it goes through the
  transaction machinery, so a failed statement (e.g. a unique violation)
  rolls back cleanly.

**The composite-index bug this milestone surfaced:** `ikey_rowid_of_entry`
originally decoded the rowid at the *prefix length*, which is correct for a
single-column index but for a composite index reads the second column's
encoding as the rowid — so a 1-column-prefix scan on a 2-column index (e.g.
`WHERE item = 'banana'` on `(item, qty)`) silently dropped the first
matching entry. The rowid is now decoded from the end of the entry (`elen -
9`, the final INT column), which is correct for any index width.

### Joins (milestone 4 tag: nested-loop + hash)

`FROM a, b` (comma), `FROM a JOIN b ON cond`, `INNER`/`CROSS JOIN`, and
N-table joins are parsed into a **multi-table FROM list** (`SelectStmt`
`from_tables[]`); `ON` is folded into the WHERE clause the way SQLite lowers
inner joins. Every column reference resolves against the whole FROM list:
`t.col` qualifiers must name a table in the FROM list (a qualifier that
isn't — or a column it doesn't have — reports "no such column" exactly like
sqlite3), and unqualified names must be unambiguous across all tables
("ambiguous column name" otherwise). Resolution records each column's
**global offset within the joined row** — the concatenation of every FROM
table's cells in order — so one evaluator handles both single-table and
joined rows, and `SELECT *` expands across all tables in FROM order.

Execution (`exec_select_join` in `src/engine.flow`) generates the joined-row
candidates, re-verifies the full WHERE clause on each (so restricted scans
are provably equivalent to the full cross product), and hands the survivors
to the shared post-scan pipeline (`finish_select`) — so **GROUP BY / HAVING /
aggregates / multi-column ORDER BY / LIMIT work over joins exactly as over a
single table**. Two candidate generators:

- **Nested-loop join** — every combination of one row per table, in FROM
  order (table 0 outer, table N innermost), with the WHERE filter applied per
  combination.
- **Hash join** — when the WHERE is (or AND-chains contain) an equi-join
  term between the two FROM tables, the engine builds a 256-bucket open
  hash table over the inner table's join-key column and probes it with every
  outer row. Keys hash by value (numeric values through their f64 form, so
  `INT 1` and `REAL 1.0` — equal per SQLite's comparison rules — share a
  bucket; TEXT keys hash their bytes), and bucket collisions are harmless
  because every candidate is re-verified with `v_compare` and the full WHERE
  clause. Output order matches the nested loop exactly.

`Database.join_mode` selects the strategy (0 = auto: hash when applicable;
1 = force nested loop; 2 = force hash); the self-test runs both and requires
identical results. A join with an empty table yields no rows, and joined
tables persist across close/reopen like everything else. The `(N rows)`
output cap means corpus join scripts keep their cross products small.

**LEFT [OUTER] JOIN** (added in the milestone-15 work): `LEFT [OUTER] JOIN`
is parsed into the per-entry `from_jtype[]` / `from_on[]` lists on the
`SelectStmt` — the ON clause stays per-entry instead of being folded into
WHERE, because the two filter at different times. The join executor builds
rows one FROM table at a time (`gen_left_rows` in `src/engine.flow`): each
LEFT entry's ON gates the match against the current prefix (NULL/false ON
counts as no match), and a LEFT step with no match emits the prefix with
that table's cells NULL-padded — with later tables still joining against the
padded row, exactly like SQLite. The outer WHERE applies after padding, so
`WHERE b.col IS NULL` finds unmatched left rows while the ON condition
cannot. Chains (`a LEFT JOIN b ON ... LEFT JOIN c`), mixed inner/left, empty
sides, and ON clauses with scalar subqueries are all output-identical to
sqlite3. **RIGHT / FULL [OUTER] JOIN** (milestone 16) run as SQLite flips: a
flat level-by-level executor drives the right table against the whole left
input, pads unmatched right rows over the entire left input, and (FULL only)
keeps unmatched left rows NULL-padded for the right table — so chains emit
each row exactly once.

### The on-disk format (SQLite `fileformat2.html`)

- **Pager.** Fixed-size cache of 4096-byte pages over `FILE*` (`fopen/fread/
  fwrite/fseek/fflush`). Pages are numbered from 1; page 1 carries the
  100-byte database header *and* the catalog b-tree, exactly like SQLite.
  Dirty pages are written back on eviction and on close. A singly-linked
  freelist recycles dropped pages (trunk-page format is a later milestone).
- **Records.** Rows are SQLite records: a varint header (serial-type array
  following the header-length varint) followed by big-endian two's-complement
  integers, IEEE-754 doubles, and text blobs. `INTEGER PRIMARY KEY` values are
  the b-tree key (rowid); the column is still stored in the record, matching
  SQLite.
- **B-tree.** Table b-trees only: leaf pages (type 13) hold `[varint
  payload][varint rowid][record]` cells; interior pages (type 5) hold
  `[4-byte child][varint key]` cells plus a right-most child pointer. New
  cells are placed at the bottom of the content area (which grows downward),
  and the cell pointer array — in logical key order — maps to arbitrary
  physical offsets, exactly how real SQLite lays out pages (verified against
  `sqlite3` hexdumps). Inserts split full pages half/half, propagating upward;
  a root split for the catalog keeps root page 1 by demoting its old content
  to a child. When a table's root moves, the catalog row is rewritten so the
  root page is always correct on reopen.
- **Catalog.** `sqlite_schema` lives in the b-tree rooted at page 1. Its
  records follow SQLite's `(type, name, tbl_name, rootpage, sql)` shape, but
  since text values are capped at 63 bytes here, the 5th field is a compact
  column table (`[name, affinity, pk, notnull]` × n) rather than the original
  SQL text — a documented simplification.

### DML and grouping

- **UPDATE / DELETE** rewrite the b-tree: matching rows are deleted by rowid
  and re-inserted with the new record (or dropped), so every change is
  persisted like an INSERT. SET expressions and WHERE clauses see the old row
  and are affinity-converted per column; updating an `INTEGER PRIMARY KEY`
  moves the row to the new rowid.
- **GROUP BY / HAVING** partition the filtered rows into groups (comparing
  the group expressions' values), apply HAVING per group (aggregates allowed),
  then project each group. Aggregate queries without GROUP BY produce one
  row. Aggregates may sit anywhere in an expression (`SUM(a) + 1`, `-SUM(a)`)
  and bare columns beside aggregates read the representative row, exactly
  like SQLite. Aggregate functions in WHERE / ORDER BY without GROUP BY are
  rejected ("misuse of aggregate function").
- **ORDER BY** is a multi-column, per-term-direction stable-enough bubble sort
  over the row/group permutation, with LIMIT applied after sorting. Column
  references inside ORDER BY / GROUP BY / HAVING / SET / WHERE are resolved
  by walking each statement's own expression trees — the shared expression
  arena across statements in one batch can't leak stale column indices.

### The VDBE (milestone 4)

`exec_select` is gone; `db_run` now sends every SELECT through
`vdbe.flow`. Resolution is shared (`resolve_select` in `dbtypes.flow`), then
`compile_select` lowers the AST to a flat `Program` of `Instr{op,p1,p2,p3}`
rows and `vdbe_run` executes it on a value-stack VM — the SQLite `vdbe.c`
shape: expressions compile to stack opcodes, WHERE becomes `OP_IfNot`
branches back to `OP_NextRow`, aggregates become `OP_AggStep`/`OP_AggFinal`
accumulator slots, results are emitted with `OP_ResultRow`, and ORDER BY is a
result-buffer sort at `OP_Halt` (the in-memory analog of SQLite's external
sorter).

Two implementation notes:

- **Lean VM state.** Instead of SQLite's per-row aggregate registers, the VM
  groups by member lists (same two-pass algorithm as the tree-walker): the
  scan records each selected row's group, and each group's emit phase re-steps
  one shared 8-slot accumulator bank over its members. Non-grouped aggregates
  step the bank inline during the scan. Plain scans/WHERE/ORDER BY queries
  therefore touch none of the grouping machinery.
- **Prepared execution.** `compile_select` (prepare) is separate from
  `vdbe_run` (step); a program + `Vm` can be re-executed with only scalar
  state reset — `sqlite3_prepare` + repeated `sqlite3_step` semantics.

**Benchmark** (`src/bench.flow`, run with `FLOW_CFLAGS=-O2`, 200-row table,
CLOCK_MONOTONIC, `flow_rt_monotonic_ns`):

| Query | tree ns | vdbe ns | speedup |
|-------|--------:|--------:|--------:|
| `SELECT * FROM t` (scan) | ~12µs | ~15µs | 0.8× |
| `... WHERE qty > 50` (filter) | ~20µs | ~20µs | 1.0× |
| arithmetic + WHERE | ~43µs | ~45µs | 1.0× |
| multi-column ORDER BY | ~1.32ms | ~0.33ms | **3.9×** |
| aggregates (COUNT/SUM/AVG) | ~12µs | ~17µs | 0.7× |
| GROUP BY | ~23µs | ~24µs | 1.0× |
| GROUP BY + HAVING + ORDER BY | ~24µs | ~21µs | 1.1× |
| `qty % 7` (modulo) | ~24µs | ~21µs | 1.1× |
| `COUNT(DISTINCT ...)` | ~29µs | ~38µs | 0.8× |
| `ORDER BY 1` (ordinal) | ~1.57ms | ~0.30ms | **5.3×** |
| `DISTINCT expr ORDER BY 1` | ~3.58ms | ~0.30ms | **11.9×** |

(Numbers from the current `-O2` build on this machine; ns per query, 200-row
table.) The two executors are within ~2× of each other on most queries — the
VDBE's flat stack ops and precomputed sort keys pay off on ORDER BY (3.9×
multi-column, 5.3× ordinals), while the tree-walker's smaller per-row
constant wins on simple scans and aggregates. The tree-walker's DISTINCT is
quadratic (dedup by full scan after a bubble sort), which is why
`DISTINCT expr ORDER BY` is 11.9× slower there. The real value of the VDBE
is structural: prepared compile-once/step-many execution, which is how
`db_exec` runs every query the corpus tests. The harness verifies every
result row (the query's actual column count, via `v_compare`) matches the
tree-walker before timing.

### Design notes

- **No string pointers in stored data.** Names and TEXT values are copied into
  fixed byte buffers (`NameBuf`, `Value.txt`) so values survive parse/execute
  and encode/decode round-trips.
- **Expressions use an arena, not recursion.** `Expr` nodes are flat
  `i32`-indexed entries in a `Parser` arena — the same trick SQLite's VDBE
  program arrays play.
- **Fixed limits:** 8 tables, 8 columns, 200 rows per table, 63-byte text
  values, 1024-byte records. These are milestone simplifications, not
  architecture.
- **The per-statement flush exposed a latent b-tree bug.** Wrapping every
  write in a transaction means dirty pages are flushed at every statement
  boundary. The b-tree split paths truncated the old page's cell count but
  never marked it dirty, so with a clean page the truncation was silently
  lost on the next flush (multi-page tables corrupted on reopen). The splits
  now `pager_dirty` the old page explicitly.

## Roadmap

- **Join plans.** ON clauses for inner joins kept out of WHERE, and
  hash-join plans for LEFT joins.
- **Subqueries, continued.** `IN` with multi-column subqueries (row-value
  comparisons), `UPDATE ... FROM` targets, `EXISTS` returning column
  values, and subquery correlation in ORDER BY / LIMIT expressions.
- **Constraints.** `FOREIGN KEY` (parse-only today, matching sqlite's
  default `foreign_keys=OFF` behavior) with real enforcement, and
  `CURRENT_TIMESTAMP` defaults (needs a wall clock).
- **Maintenance.** VACUUM (real page-file rebuild), ANALYZE
  (`sqlite_stat1` rows), REINDEX, and `rowid` / `_rowid_` / `oid` as SQL
  column references.
- **Compound depth.** `INTERSECT ALL` / `EXCEPT ALL` (implemented, but the
  system sqlite3 here rejects the syntax so the corpus skips them);
  per-arm aggregates.
- **Query planning.** Multi-column index prefix matches (`WHERE a = 1 AND
  b = 2` on `(a, b)`), which `idx_restrict` currently falls back to a full
  scan for; index-ordered GROUP BY plans; choosing the hash-join side by
  estimated row counts.
- **Depth.** The trunk-page freelist format, overflow pages for large
  records, real `sqlite_sequence` autoincrement (AUTOINCREMENT is accepted
  but behaves as plain INTEGER PRIMARY KEY today), the `sql` column of
  `sqlite_master` (needs original CREATE text storage), WASM build, and the
  upstream `tests/` corpus.

## Toolchain notes

- The default `flowc` host doesn't support module imports yet; the python
  host (`FLOW_HOST=python`) does — this project uses it.
- One launcher bug was fixed to make the python host runnable:
  `~/flow/flow` referenced `"${FLOW_RUNTIME_FLOW_SOURCES[@]}"` under `set -u`
  on macOS bash 3.2, which aborts on an empty array
  (`unbound variable`). It now uses the `"${arr[@]+...}"` guard in all 11
  call sites.
- `flow fmt` in 0.9.0 is destructive (it rewrote code bodies as `<expr>`
  placeholders) — avoid it.
