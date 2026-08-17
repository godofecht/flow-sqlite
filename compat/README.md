# SQLite compatibility contract

flow-sqlite does not treat “SQLite parity” as one boolean.

The compatibility surface is tracked in `parity_matrix.json` across five distinct categories:

- **Semantic parity** — SQL syntax, expressions, functions, constraints, DDL/DML behavior, error ordering, schemas and pragmas.
- **File-format parity** — database pages, records, b-trees, overflow chains, freelists, journals/WAL and schema persistence.
- **Planner parity** — index selection, join ordering, ORDER/GROUP/DISTINCT planning and `EXPLAIN QUERY PLAN` behavior.
- **Concurrency parity** — locking, busy handling, multi-connection visibility, WAL snapshots and checkpoints.
- **Verification parity** — how much of the declared surface is actually differential-tested against the pinned sqlite3 reference build.

The current implementation is already broad: 879 self-checks and 70 differential corpus scripts cover persistent b-trees, rollback journal + WAL, indexes, all outer joins, recursive and correlated queries, windows/FILTER, triggers, UPSERT/RETURNING, ATTACH/TEMP, STRICT/COLLATE, VACUUM/ANALYZE/REINDEX and rowid aliases.

Full core parity is **not** claimed yet. Remaining core blockers are deliberately explicit and linked from the matrix: #3 foreign keys, #4 AUTOINCREMENT/sqlite_sequence, #5 overflow/freelist format, #6 canonical schema SQL fidelity, #7 planner parity, #8 concurrency/locking, #9 broad upstream differential coverage, and #10 the residual SQL/function/pragma/error-order audit.

Plain `EXPLAIN` bytecode is intentionally not an opcode-for-opcode target because flow-sqlite has its own VDBE instruction set. `EXPLAIN QUERY PLAN` is the planner-visible compatibility target.

Optional SQLite extensions such as FTS, RTREE and JSON are separate from core parity unless the pinned reference configuration explicitly includes them in scope.
