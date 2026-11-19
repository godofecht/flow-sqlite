# flow-sqlite

**SQLite rewritten in Flow.** A pure-Flow SQL database engine with an SQLite-compatible on-disk format, SQL surface, transaction model, and differential test suite.

Flow: https://github.com/flooooooooooow/flow

## Current status

flow-sqlite is well past the proof-of-concept stage. The current tree includes:

- SQLite-format 4096-byte pages, table and index b-trees, record serialization, persistence, page caching, freelist reuse, integrity checking, VACUUM, ANALYZE and REINDEX.
- Rollback-journal transactions, statement savepoints, named SAVEPOINT / RELEASE / ROLLBACK TO, hot-journal recovery, WAL mode, checkpoints and crash recovery.
- CREATE / ALTER / DROP, INSERT / UPDATE / DELETE / RETURNING, UPSERT, INSERT ... SELECT, UPDATE ... FROM, CTAS, TEMP objects and attached databases.
- INNER / CROSS / LEFT / RIGHT / FULL joins, correlated subqueries, scalar / IN / EXISTS subqueries, compound SELECTs, recursive CTEs and views.
- GROUP BY / HAVING, DISTINCT, FILTER, named windows, ROWS / RANGE frames, ranking/value/aggregate window functions, ORDER BY / LIMIT / OFFSET and row-value comparisons.
- PRIMARY KEY, UNIQUE, NOT NULL, CHECK, conflict-resolution modes, STRICT tables, COLLATE BINARY / NOCASE / RTRIM, rowid / _rowid_ / oid semantics, and true AUTOINCREMENT with a persisted `sqlite_sequence` counter table (monotonic never-reused rowids, explicit-rowid bumps, direct-write visibility, DROP cleanup).
- Triggers including BEFORE / AFTER / INSTEAD OF, NEW / OLD, WHEN, UPDATE OF and RAISE().
- Date/time functions, common scalar and aggregate functions, VALUES, EXPLAIN, EXPLAIN QUERY PLAN and a broad PRAGMA surface.
- A VDBE-style bytecode executor for the supported SELECT fast path plus specialized execution paths where SQLite semantics require them.

At milestone 42 the self-check suite is **978/978**, the differential corpus is **112 scripts** (1 documented known divergence: plain `EXPLAIN` opcode names), and the suite plus the planner workloads are ASan-clean. The differential harness compares output against the system `sqlite3` CLI; focused file-format and stress tests cover persistence, b-tree churn, VACUUM/REINDEX, WAL behavior, and a dedicated file-format interop suite (`tests/interop_test.py`) that proves databases written by flow-sqlite pass `PRAGMA integrity_check` and VACUUM in real sqlite3 — and vice versa.

This is **not yet a claim of complete SQLite 1:1 parity**. The remaining core gaps are tracked explicitly below rather than hidden behind a percentage.

## Remaining path to core SQLite parity

The parity definition and completion tracker is issue [#2](https://github.com/godofecht/flow-sqlite/issues/2). The current workstreams are:

- ~~#3 — real FOREIGN KEY enforcement and FK pragmas~~ (closed at milestone 39: column- and table-level `REFERENCES` with `PRAGMA foreign_keys=ON`, immediate child checks on INSERT/UPDATE/DELETE, parent-side ON DELETE/UPDATE CASCADE / SET NULL / SET DEFAULT / RESTRICT, `DEFERRABLE INITIALLY DEFERRED` checked at COMMIT / the autocommit boundary, composite FKs, partial-NULL MATCH SIMPLE, and self-references — all diff-verified against sqlite3). Milestone 41 closed the deferred-FK tail: `PRAGMA defer_foreign_keys` auto-resets whenever the outermost transaction ends (commit, rollback, or the autocommit statement boundary), deferred RESTRICT fires immediately even on `DEFERRABLE INITIALLY DEFERRED`, deferred NO ACTION fails the COMMIT while leaving the transaction open, and circular / self-referential deferred CASCADE deletes propagate through the whole cycle — the old recursive cascade grew the stack without bound on cycles and segfaulted, now an iterative rowid worklist. Differential coverage: `tests/corpus/104_deferred_fk.sql` (10 pinned scenarios) plus 16 new self-checks (964/964).
- ~~#4 — true AUTOINCREMENT and `sqlite_sequence` semantics~~ (closed at milestone 38: the counter table is created at CREATE time, rows appear at first insert, auto rowids follow SQLite's `max(seq+1, maxRowid)` rule, explicit rowids bump `seq`, direct writes take effect, DROP removes the row, and the counter persists across reloads).
- ~~#5 — overflow pages and canonical SQLite freelist trunk/leaf format~~ (closed at milestone 40: records past the page ceiling spill into sqlite's overflow-page chains (§1.7, byte-verified splits), the freelist is sqlite's exact trunk/leaf layout (§1.5, `freePage2`/`allocateBtreePage` semantics with 1016-leaf trunks), header offset 52 is correctly 0 for non-auto-vacuum, `PRAGMA freelist_count` reports the real count, sqlite-written INTEGER PRIMARY KEY records (NULL + rowid key) read back correctly, and `tests/interop_test.py` proves both directions: sqlite3 opens/reads/integrity-checks/VACUUMs flow-written files with single- and multi-trunk freelists and overflow records, while flow reads sqlite3-written freelists, allocates from them, and survives WAL recovery).
- [#6](https://github.com/godofecht/flow-sqlite/issues/6) — canonical `sqlite_schema.sql` / CREATE SQL fidelity.
- ~~#7 — planner parity~~ (index-backed half closed at milestone 42: a secondary index whose leading columns match the ORDER BY / GROUP BY terms — same direction, BINARY collation, type-safe columns — serves the scan itself: the VDBE visits rows in index-key order and the sort (or group-key sort) is skipped. The planner reproduces sqlite's plan choice where results must agree: covering indexes win over narrower non-covering ones (`SELECT a, b FROM t ORDER BY a` with `t_a` and `t_ab` scans the covering `t_ab`, so ties come out in `b` order), all-DESC ORDER BY uses the reversed walk, the INTEGER PRIMARY KEY alias counts as covered (it is the rowid), and mixed INT/REAL columns, expressions, multi-direction ORDER BY, temp tables and WITHOUT ROWID tables all fall back to the sort. The index text key encoding was switched to a prefix-free order-preserving scheme so index byte order is exactly lexicographic — which also fixed text range scans. `EXPLAIN QUERY PLAN` renders the matching `SCAN ... USING [COVERING ]INDEX ...` and suppresses the temp-b-tree rows, diff-verified against sqlite3. Differential coverage: `tests/corpus/105_index_orderby.sql` plus 14 self-checks (978/978). Compound-index ordering and join-side selection remain).
- [#8](https://github.com/godofecht/flow-sqlite/issues/8) — file locking, busy handling and concurrent WAL visibility.
- [#9](https://github.com/godofecht/flow-sqlite/issues/9) — scale differential validation to the upstream SQLite corpus and publish a generated parity dashboard.
- [#10](https://github.com/godofecht/flow-sqlite/issues/10) — systematic audit of remaining SQL, function, PRAGMA and error-order surface.

Optional extensions such as FTS, RTREE or other separately compiled SQLite modules are not silently included in “core parity”; the pinned reference build in #2 will define that boundary precisely.

## Deliberate distinctions

**Semantic parity** means a query or statement behaves like the pinned SQLite reference: rows, values, storage classes, errors, transaction effects and schema-visible state agree.

**File-format parity** means databases are mutually readable and use SQLite's documented page/record/b-tree structures. The core table/index format, the canonical freelist and overflow pages are implemented and proven by `tests/interop_test.py`; #6 still tracks the remaining exact-format/catalog gaps.

**Planner parity** is separate from semantic parity. flow-sqlite can return identical results while choosing a different plan. #7 tracks places where SQLite-like plan choice matters for performance or `EXPLAIN QUERY PLAN` compatibility.

**VDBE parity** does not mean opcode identity. flow-sqlite has its own VDBE-style instruction set, so plain `EXPLAIN` intentionally displays Flow's bytecode. `EXPLAIN QUERY PLAN`, however, is compared against SQLite's logical plan surface.

**Performance parity** is also separate from correctness. `tests/bench_cli.py` measures the compiled Flow REPL and system sqlite3 on the same disk-backed corpus; performance wins or losses never waive differential correctness requirements.

## Running

Requires the Flow compiler. The project currently uses the Python compiler host for the full module surface.

```bash
FLOW_HOST=python flow run src/main.flow
FLOW_HOST=python flow run src/repl.flow
python3 tests/difftest.py
python3 tests/bench_cli.py
python3 tests/parity/parity.py          # regenerate compat/parity_dashboard.{md,json}
python3 tests/parity/parity.py --check  # fail if a record that matched before no longer matches
python3 tests/audit/audit.py          # regenerate compat/audit.{md,json}: pragmas, functions, keywords, error order
python3 tests/audit/audit.py --check  # fail when the inventory or a status differs from the committed audit
```

`tests/parity/parity.py` fetches a pinned slice of the upstream sqllogictest corpus into `.upstream/`, runs it through flow-sqlite and sqlite3, and writes the parity dashboard in `compat/`. The pass rate there is generated from the run.

The REPL persists to `repl.db`. `tests/difftest.py` builds the tested checkout hermetically and compares every corpus script with `sqlite3`. `tests/verify_clean.sh` verifies a tag/branch/commit from a clean checkout.

## Architecture

```text
src/
├── tokenizer.flow   SQL lexer
├── ast.flow         statement/expression representation
├── parser.flow      recursive-descent parser
├── value.flow       SQLite storage classes, affinity and comparison
├── dbtypes.flow     catalog/row/table types and name resolution
├── pager.flow       pages, cache, rollback journal, WAL and recovery
├── record.flow      SQLite varints and record serial types
├── btree.flow       table b-trees
├── idxtree.flow     index b-trees and seeks
├── engine.flow      DDL/DML, joins, subqueries, CTEs, windows, triggers
├── vdbe.flow        SELECT bytecode compiler and VM
├── perf.flow        execution phase counters
├── main.flow        self-verifying test driver
└── repl.flow        persistent interactive shell
```

The engine does not bind to the C `sqlite3` library. SQL parsing, ASTs, values, records, page management, b-trees, indexes, joins, VDBE instructions, transactions and WAL handling are implemented in Flow, with small C-runtime shims only where the platform interface requires them.

## Verification philosophy

Compatibility claims should be reproducible, not inferred from API resemblance. New features should normally land with a differential corpus case against the pinned `sqlite3` reference, self-check coverage, persistence/reopen coverage when applicable, and sanitizer/stress coverage for page or memory changes.

The next step is not another prose milestone list. Issue #9 will make the compatibility matrix generated from test artifacts so the README can report a defensible parity surface instead of manually maintained claims.

## History

The repository history contains detailed milestone commits for the implementation sequence from the original parser/storage prototype through WAL, VACUUM/ANALYZE/REINDEX, long-text handling and rowid semantics. The current README intentionally summarizes the present architecture rather than duplicating dozens of commit messages.
