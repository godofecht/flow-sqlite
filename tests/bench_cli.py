#!/usr/bin/env python3
"""bench_cli.py — differential latency micro-benchmark: flow-sqlite vs sqlite3.

Runs every SQL script in tests/corpus/ through both engines (fresh database
per script, disk-backed for both) and times each one. Reports per-script and
per-statement latencies after subtracting process-startup overhead, and the
flow/sqlite ratio for both, aggregated with a geometric mean.

Run counts are configurable (default: 1 warm-up + 9 timed, taking the
median — the median is robust to scheduler stalls without being biased by
startup variance).

Usage:
    python3 tests/bench_cli.py [--reps N] [--quick] [script.sql ...]
"""
import argparse
import glob
import math
import os
import statistics
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORPUS = os.path.join(ROOT, "tests", "corpus")
REPL_SRC = os.path.join(ROOT, "src", "repl.flow")
FLOW = os.environ.get("FLOW", os.path.expanduser("~/flow/flow"))
BUILD = os.path.join(os.path.expanduser("~/flow"), "build", "repl")
SQLITE3 = os.environ.get("SQLITE3", "sqlite3")
TIMEOUT = 300


def stale() -> bool:
    """True when any src/*.flow is newer than the built REPL binary."""
    if not os.path.exists(BUILD):
        return True
    bt = os.path.getmtime(BUILD)
    return any(os.path.getmtime(p) > bt for p in glob.glob(os.path.join(ROOT, "src", "*.flow")))


def ensure_built():
    if not stale():
        return
    print("rebuilding flow REPL binary (src changed)...", flush=True)
    env = dict(os.environ, FLOW_HOST="python")
    subprocess.run([FLOW, "run", REPL_SRC], cwd=ROOT, env=env,
                   stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                   stderr=subprocess.DEVNULL, timeout=TIMEOUT, check=True)


def run_flow(sql: bytes, cwd: str) -> float:
    """Wall time for one flow REPL run over `sql` in a fresh db state.
    The REPL always uses repl.db in its cwd, so delete it first — otherwise
    a second rep of a CREATE-heavy script would hit "already exists" error
    paths and under-report latency. The exit code is ignored: scripts may
    contain expected errors (the corpus exercises error paths), and we are
    timing, not validating."""
    db = os.path.join(cwd, "repl.db")
    for side in ("repl.db-journal", "repl.db"):
        p = os.path.join(cwd, side)
        if os.path.exists(p):
            os.remove(p)
    t0 = time.perf_counter()
    subprocess.run([BUILD], cwd=cwd, input=sql, stdout=subprocess.DEVNULL,
                   stderr=subprocess.DEVNULL, timeout=TIMEOUT)
    return (time.perf_counter() - t0) * 1000.0


def run_sqlite(sql: bytes, db: str) -> float:
    """Wall time for one sqlite3 CLI run over `sql` on a fresh disk-backed
    db (deleted first, same reasoning as run_flow)."""
    for side in (db + "-journal", db + "-wal", db):
        if os.path.exists(side):
            os.remove(side)
    t0 = time.perf_counter()
    subprocess.run([SQLITE3, db], input=sql, stdout=subprocess.DEVNULL,
                   stderr=subprocess.DEVNULL, timeout=TIMEOUT)
    return (time.perf_counter() - t0) * 1000.0


def timed(fn, *args, reps: int) -> float:
    """One warm-up run, then reps timed runs; return the median (ms).
    The median is robust to the occasional scheduler stall; the min is
    biased low for the engine with the higher startup (its added work is a
    smaller fraction of the total, so min-of-total collapses toward startup)."""
    fn(*args)  # warm-up
    samples = [fn(*args) for _ in range(reps)]
    return statistics.median(samples)


def nstatements(sql: str) -> int:
    """Statements = non-comment, non-blank lines (the REPL is line-based)."""
    n = 0
    for line in sql.splitlines():
        s = line.strip()
        if s and not s.startswith("--"):
            n += 1
    return n


def gen_deepsplit(rows: int = 100_000, batch: int = 200,
                  per_line: int = 8) -> (str, int):
    """Synthetic deep-split workload: one table, `rows` padded rows inserted
    in rowid order, then VACUUM. Ascending INTEGER PRIMARY KEY inserts always
    land on the right-most leaf, so a tree this size (with a ~40-byte text
    column forcing many rows per page) grows deep enough to split the root
    several times — the workload the corpus scripts never reach.

    The inserts are wrapped in BEGIN/COMMIT so both engines pay one journal
    transaction instead of a per-statement fsync (how a real bulk load
    drives the engine), and several INSERT statements are packed per line:
    the REPL's line buffer is 4 MiB and db_exec_p runs every statement in a
    string, so line-loop overhead is amortized away and the benchmark times
    engine work. Rows go in as multi-row VALUES INSERTs of `batch` tuples
    each (200 = ~9 KB/statement; the engine's per-statement journal flush is
    the pageio hot spot, so larger batches amortize it — the phase probe
    measured 43 ms -> 20 ms pageio going 40 -> 200 tuples/statement).
    Returns (sql, nstatements)."""
    pad = "'abcdefghijklmnopqrstuvwxyz0123456789'"
    ninsert = rows // batch + (1 if rows % batch else 0)
    lines = ["CREATE TABLE big(n INTEGER PRIMARY KEY, pad TEXT);", "BEGIN;"]
    stmts = []
    for start in range(0, rows, batch):
        end = min(start + batch, rows)
        tuples = ",".join(
            "(%d, %s)" % (n, pad) for n in range(start, end))
        stmts.append("INSERT INTO big VALUES %s;" % tuples)
        if len(stmts) == per_line:
            lines.append(" ".join(stmts))
            stmts = []
    if stmts:
        lines.append(" ".join(stmts))
    # COMMIT and VACUUM must be separate: sqlite forbids VACUUM inside a
    # transaction, and the commit is what flushes the journal
    lines.append("COMMIT;")
    lines.append("VACUUM;")
    nstmt = 1 + 1 + ninsert + 1 + 1  # CREATE + BEGIN + inserts + COMMIT + VACUUM
    return "\n".join(lines) + "\n", nstmt


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--reps", type=int, default=9, help="timed runs per engine per script")
    ap.add_argument("--quick", action="store_true", help="only scripts under 200 statements")
    ap.add_argument("--workload", choices=["deepsplit"],
                    help="synthetic workload instead of the corpus")
    ap.add_argument("--rows", type=int, default=100_000,
                    help="rows for --workload deepsplit")
    ap.add_argument("scripts", nargs="*")
    args = ap.parse_args(argv)

    ensure_built()
    if args.workload == "deepsplit":
        sql, ns = gen_deepsplit(args.rows)
        name = "deepsplit_%dk" % (args.rows // 1000)
        nlines = len(sql.splitlines())
        print("workload %s: %d statements (%d rows + VACUUM) in %d lines, "
              "BEGIN/COMMIT batched" % (name, ns, args.rows, nlines))
        print("-" * 92)
        print("%-30s %8s %8s %7s | %8s %8s %7s" % (
            "script", "flow ms", "sqlite ms", "ratio",
            "f/stmt", "s/stmt", "ratio"))
        print("-" * 92)
        sq_dir = tempfile.mkdtemp(prefix="sqbm-")
        s0 = timed(run_sqlite, b"", os.path.join(sq_dir, "b.db"), reps=args.reps)
        f0 = timed(run_flow, b"", tempfile.mkdtemp(prefix="flowbm-"), reps=args.reps)
        wd = tempfile.mkdtemp(prefix="flowbm-")
        flow = timed(run_flow, sql.encode(), wd, reps=args.reps)
        sq = timed(run_sqlite, sql.encode(), os.path.join(sq_dir, "s.db"), reps=args.reps)
        s1 = timed(run_sqlite, b"", os.path.join(sq_dir, "b.db"), reps=args.reps)
        f1 = timed(run_flow, b"", tempfile.mkdtemp(prefix="flowbm-"), reps=args.reps)
        flow = max(flow - (f0 + f1) / 2.0, 0.0)
        sq = max(sq - (s0 + s1) / 2.0, 0.0)
        ratio = flow / sq if sq > 0 else float("inf")
        f_s = flow / ns
        s_s = sq / ns
        print("%s%-29s %8.2f %8.2f %7.1fx | %8.3f %8.3f %7.1fx" % (
            "", name, flow, sq, ratio, f_s, s_s, f_s / s_s if s_s > 0 else float("inf")))
        print("-" * 92)
        print("deep-split workload: flow %.1fx slower than sqlite3 (net work, startup removed)"
              % ratio)
        return 0

    scripts = sorted(glob.glob(os.path.join(CORPUS, "*.sql")))
    if args.scripts:
        scripts = [s for s in scripts if os.path.basename(s) in args.scripts]
    if args.quick:
        scripts = [s for s in scripts if nstatements(open(s).read()) <= 200]

    # startup baseline: one bracketing pair per script (measured immediately
    # before and after its timed runs) so background load is shared between
    # the baseline and the work — a single global baseline drifts with the
    # machine and makes small scripts look negative/zero.
    def measure_startup():
        return timed(run_flow, b"", tempfile.mkdtemp(prefix="flowbm-"), reps=args.reps)

    sq_dir = tempfile.mkdtemp(prefix="sqbm-")
    sq_start = 0.0
    sq_start = timed(run_sqlite, b"", os.path.join(sq_dir, "b.db"), reps=args.reps)

    print("%-30s %8s %8s %7s | %8s %8s %7s" % (
        "script", "flow ms", "sqlite ms", "ratio",
        "f/stmt", "s/stmt", "ratio"))
    print("-" * 92)
    ratios, stmt_ratios = [], []
    tflow = tsqlite = 0.0
    nstmt_total = 0
    nreliable = 0
    for path in scripts:
        name = os.path.basename(path)
        sql = open(path).read()
        ns = nstatements(sql)
        if ns < 1:
            continue
        # bracketed baselines: before + after the work, averaged
        f0 = measure_startup()
        s0 = timed(run_sqlite, b"", os.path.join(sq_dir, "b.db"), reps=args.reps)
        wd = tempfile.mkdtemp(prefix="flowbm-")
        flow = timed(run_flow, sql.encode(), wd, reps=args.reps)
        sq = timed(run_sqlite, sql.encode(), os.path.join(sq_dir, "s.db"), reps=args.reps)
        f1 = measure_startup()
        s1 = timed(run_sqlite, b"", os.path.join(sq_dir, "b.db"), reps=args.reps)
        flow = max(flow - (f0 + f1) / 2.0, 0.0)
        sq = max(sq - (s0 + s1) / 2.0, 0.0)
        ratio = flow / sq if sq > 0 else float("inf")
        f_s = flow / ns
        s_s = sq / ns
        s_ratio = f_s / s_s if s_s > 0 else float("inf")
        # ratios on sub-millisecond work are dominated by timer/startup noise
        # (the subtracted baseline is itself ~10 ms): mark and exclude them
        reliable = flow >= 2.0 and sq >= 0.5
        if math.isfinite(ratio) and ratio > 0 and reliable:
            ratios.append(ratio)
            stmt_ratios.append(s_ratio)
            nreliable += 1
        tflow += flow
        tsqlite += sq
        nstmt_total += ns
        mark = " " if reliable else "~"
        print("%s%-29s %8.2f %8.2f %7.1fx | %8.3f %8.3f %7.1fx" % (
            mark, name, flow, sq, ratio, f_s, s_s, s_ratio), flush=True)

    def gmean(vals):
        if not vals:
            return float("inf")
        return math.exp(sum(math.log(v) for v in vals) / len(vals))

    print("-" * 92)
    print("total work (ms, net):    flow %.1f   sqlite %.1f" % (tflow, tsqlite))
    print("total statements:        %d" % nstmt_total)
    print("overall ratio (wall):    %.1fx slower than sqlite3" % (tflow / tsqlite if tsqlite else float("inf")))
    print("geomean per-script:      %.1fx  (%d/%d scripts reliable)" % (gmean(ratios), nreliable, len(scripts)))
    print("geomean per-statement:   %.1fx" % gmean(stmt_ratios))
    print("('~' marks scripts whose net time is below the noise floor;")
    print(" they are excluded from the geomeans, not from the totals)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
