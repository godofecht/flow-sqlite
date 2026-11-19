#!/usr/bin/env python3
"""parity.py: run a defined slice of the upstream sqllogictest corpus through
flow-sqlite and the system sqlite3 and report how often they agree.

The slice and the pinned upstream commit are in tests/parity/slice.json. Files
are fetched into .upstream/ (git-ignored) and checked against the sha256 sums
in tests/parity/slice.sha256. Nothing upstream is committed.

Each record of a .test file (a "statement" or a "query") runs in one session
per engine, in file order, followed by a marker SELECT. The output between two
markers belongs to one record. Both engines see the same SQL. sqlite3 is the
oracle: the upstream expected results are not used.

A record is classified as one of:
  match        both engines produce the same normalized output
  mismatch     the outputs differ
  unsupported  sqlite3 ran the record and flow-sqlite refused it with a
               parse, syntax or unsupported-feature error
  not_run      flow-sqlite crashed or timed out before reaching the record
  skipped      the record is gated off for sqlite by skipif / onlyif

The pass rate is match / (match + mismatch + unsupported + not_run). Skipped
records are left out of the denominator. Nothing is tuned: a record whose
earlier setup statement was unsupported usually shows up as a mismatch too.

Usage:
  python3 tests/parity/parity.py                 fetch, run, write compat/parity_dashboard.{json,md}
  python3 tests/parity/parity.py --check         run and fail if a record that matched in the committed
                                                 dashboard no longer matches (does not rewrite files)
  python3 tests/parity/parity.py --pin           print sha256 sums for the slice (after fetching)
  python3 tests/parity/parity.py --only NAME     run files whose path contains NAME
"""
import concurrent.futures
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "tests"))
import difftest  # noqa: E402  (canonical error mapping and output normalizers)

SLICE = os.path.join(HERE, "slice.json")
SUMS = os.path.join(HERE, "slice.sha256")
UPSTREAM_DIR = os.path.join(ROOT, ".upstream")
OUT_JSON = os.path.join(ROOT, "compat", "parity_dashboard.json")
OUT_MD = os.path.join(ROOT, "compat", "parity_dashboard.md")
REPL = difftest.BUILD
SQLITE3 = difftest.SQLITE3
FLOW_TIMEOUT = int(os.environ.get("PARITY_FLOW_TIMEOUT", "600"))
WORKERS = int(os.environ.get("PARITY_WORKERS", "4"))

STATUS_CODE = {"match": "m", "mismatch": "x", "unsupported": "u", "not_run": "n", "skipped": "s"}
# flow-sqlite error tokens (see difftest.canon_error) that mean "the engine
# refused to parse or run the construct"
UNSUPPORTED_TOKENS = ("parse error", "unsupported function")


# ---------------------------------------------------------------------------
# Fetch
# ---------------------------------------------------------------------------
def load_slice():
    return json.load(open(SLICE))


def local_path(spec, rel):
    return os.path.join(UPSTREAM_DIR, spec["upstream"]["commit"], rel)


def load_sums():
    sums = {}
    if os.path.exists(SUMS):
        for line in open(SUMS):
            parts = line.split()
            if len(parts) == 2:
                sums[parts[1]] = parts[0]
    return sums


def fetch(spec, pin=False):
    sums = load_sums()
    for rel in spec["files"]:
        path = local_path(spec, rel)
        if not os.path.exists(path):
            url = spec["upstream"]["url"].format(commit=spec["upstream"]["commit"], path=rel)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            print("fetch", rel)
            with urllib.request.urlopen(url, timeout=120) as r:
                data = r.read()
            open(path, "wb").write(data)
        digest = hashlib.sha256(open(path, "rb").read()).hexdigest()
        if pin:
            print("%s  %s" % (digest, rel))
        elif sums.get(rel) != digest:
            sys.exit("checksum mismatch for %s: expected %s, got %s" % (rel, sums.get(rel), digest))


# ---------------------------------------------------------------------------
# Parse a sqllogictest file into records
# ---------------------------------------------------------------------------
def gated_off(conds):
    """True when the record must not run on sqlite."""
    for kind, engine in conds:
        if kind == "skipif" and engine == "sqlite":
            return True
        if kind == "onlyif" and engine != "sqlite":
            return True
    return False


def parse_records(text):
    lines = text.splitlines()
    i, n = 0, len(lines)
    conds = []
    while i < n:
        line = lines[i].strip()
        if not line or line.startswith("#") or line.startswith("hash-threshold"):
            i += 1
            continue
        m = re.match(r"(skipif|onlyif)\s+(\w+)", line)
        if m:
            conds.append((m.group(1), m.group(2)))
            i += 1
            continue
        if line == "halt":
            if gated_off(conds):
                conds = []
                i += 1
                continue
            return
        m = re.match(r"statement\s+(\w+)", line)
        if m:
            i += 1
            buf = []
            while i < n and lines[i].strip():
                buf.append(lines[i])
                i += 1
            yield {"kind": "statement", "sort": "", "sql": "\n".join(buf), "skip": gated_off(conds)}
            conds = []
            continue
        m = re.match(r"query\s+([A-Z]+)\s*(\w*)", line)
        if m:
            sort = m.group(2)
            i += 1
            buf = []
            while i < n and lines[i].strip() != "----":
                buf.append(lines[i])
                i += 1
            if i < n:
                i += 1
                while i < n and lines[i].strip():
                    i += 1
            yield {"kind": "query", "sort": sort, "sql": "\n".join(buf).strip(), "skip": gated_off(conds)}
            conds = []
            continue
        i += 1


def one_line(sql):
    s = " ".join(sql.split())
    return s if s.endswith(";") else s + ";"


# ---------------------------------------------------------------------------
# Engines
# ---------------------------------------------------------------------------
def build_script(records):
    # exactly two lines per record: the statement (blank when the record is
    # gated off) and a marker. sqlite3 reports errors on stderr as "near line
    # N", and N maps back to the record, so the two streams need no ordering.
    out = []
    for i, r in enumerate(records):
        out.append("" if r["skip"] else one_line(r["sql"]))
        out.append("SELECT 1 AS __pm_%d;" % i)
    return "\n".join(out) + "\n"


def run_flow(sql, workdir):
    for f in os.listdir(workdir):
        os.remove(os.path.join(workdir, f))
    try:
        p = subprocess.run([REPL], input=sql.encode(), capture_output=True, cwd=workdir, timeout=FLOW_TIMEOUT)
        return (p.stdout or b"").decode(errors="replace") + (p.stderr or b"").decode(errors="replace"), p.returncode
    except subprocess.TimeoutExpired as e:
        return (e.stdout or b"").decode(errors="replace"), "timeout"


def run_sqlite(sql, workdir, nrec):
    """Run the script in sqlite3. Returns one text chunk per record: the rows
    from stdout followed by that record's error lines from stderr."""
    db = os.path.join(workdir, "oracle.db")
    p = subprocess.run([SQLITE3, "-escape", "off", "-header", db], input=sql.encode(), capture_output=True, timeout=FLOW_TIMEOUT, cwd=workdir)
    out = p.stdout.decode(errors="replace").replace("\r\n", "\n")
    chunks = split_chunks(out, nrec)
    errs = {}
    cur = None
    for line in p.stderr.decode(errors="replace").replace("\r\n", "\n").splitlines():
        m = re.match(r"(?:Parse|Runtime) error near line (\d+):", line)
        if m:
            cur = (int(m.group(1)) - 1) // 2
        if cur is not None:
            errs.setdefault(cur, []).append(line)
    for i in range(nrec):
        if chunks[i] is None:
            chunks[i] = ""
        if i in errs:
            chunks[i] += "\n".join(errs[i]) + "\n"
    return chunks


def split_chunks(text, n):
    """Return a list of n chunks (None for a record that was never reached)."""
    text = text.replace("\r\n", "\n")
    parts = re.split(r"(?:sqlite> )*__pm_(\d+)\n1\n(?:\(1 rows\)\n)?", text)
    chunks = [None] * n
    # parts = [chunk0, idx0, chunk1, idx1, ...]
    for k in range(0, len(parts) - 1, 2):
        idx = int(parts[k + 1])
        if 0 <= idx < n:
            chunks[idx] = parts[k]
    return chunks


# ---------------------------------------------------------------------------
# Compare
# ---------------------------------------------------------------------------
def normalize(chunk, is_flow, kind, sort):
    lines = difftest.canon_flow(chunk) if is_flow else difftest.canon_sqlite(chunk)
    if kind == "query" and lines and not lines[0].startswith("ERR "):
        lines = lines[1:]  # the column header line is not part of the result
    if kind == "query" and sort in ("rowsort", "valuesort"):
        lines = sorted(lines)
    return lines


def classify(rec, fchunk, schunk):
    if rec["skip"]:
        return "skipped"
    if fchunk is None:
        return "not_run"
    f = normalize(fchunk, True, rec["kind"], rec["sort"])
    s = normalize(schunk or "", False, rec["kind"], rec["sort"])
    if f == s:
        return "match"
    flow_err = re.search(r"Error: (.*)", fchunk)
    sqlite_err = any(x.startswith("ERR ") for x in s)
    if flow_err and not sqlite_err and difftest.canon_error(flow_err.group(1)) in UNSUPPORTED_TOKENS:
        return "unsupported"
    return "mismatch"


def run_file(spec, rel):
    with open(local_path(spec, rel), encoding="utf-8", errors="replace") as fh:
        records = list(parse_records(fh.read()))
    script = build_script(records)
    with tempfile.TemporaryDirectory(prefix="parity.") as wd:
        fdir = os.path.join(wd, "flow")
        sdir = os.path.join(wd, "sqlite")
        os.makedirs(fdir)
        os.makedirs(sdir)
        sch = run_sqlite(script, sdir, len(records))
        fout, rc = run_flow(script, fdir)
    fch = split_chunks(fout, len(records))
    counts = {k: 0 for k in STATUS_CODE}
    codes = []
    samples = []
    by_kind = {"statement": {k: 0 for k in STATUS_CODE}, "query": {k: 0 for k in STATUS_CODE}}
    for i, rec in enumerate(records):
        st = classify(rec, fch[i], sch[i])
        counts[st] += 1
        by_kind[rec["kind"]][st] += 1
        codes.append(STATUS_CODE[st])
        if st in ("mismatch", "unsupported") and len(samples) < 8:
            samples.append({
                "record": i, "status": st, "sql": one_line(rec["sql"])[:200],
                "sqlite3": normalize(sch[i] or "", False, rec["kind"], rec["sort"])[:3],
                "flow": normalize(fch[i] or "", True, rec["kind"], rec["sort"])[:3],
            })
    return {"path": rel, "records": len(records), "counts": counts, "by_kind": by_kind,
            "flow_exit": rc if rc == "timeout" else (None if rc == 0 else rc),
            "results": "".join(codes), "samples": samples}


# ---------------------------------------------------------------------------
# Dashboard
# ---------------------------------------------------------------------------
def reference_info():
    ver = subprocess.run([SQLITE3, "--version"], capture_output=True, text=True).stdout.strip()
    opts = subprocess.run([SQLITE3, ":memory:", "PRAGMA compile_options;"], capture_output=True, text=True).stdout.split()
    return {"engine": "sqlite3 CLI", "version": ver, "compile_options": opts}


def git_rev():
    r = subprocess.run(["git", "rev-parse", "HEAD"], cwd=ROOT, capture_output=True, text=True)
    return r.stdout.strip()


def rate(c):
    den = sum(c[k] for k in ("match", "mismatch", "unsupported", "not_run"))
    return round(100.0 * c["match"] / den, 2) if den else 0.0


def build_dashboard(spec, results):
    total = {k: 0 for k in STATUS_CODE}
    for r in results:
        for k in total:
            total[k] += r["counts"][k]
    return {
        "schema_version": 1,
        "generated_by": "python3 tests/parity/parity.py",
        "flow_sqlite_commit": git_rev(),
        "reference": reference_info(),
        "upstream": {"repo": spec["upstream"]["repo"], "commit": spec["upstream"]["commit"], "name": spec["upstream"]["name"]},
        "classification": {
            "match": "both engines give the same normalized output",
            "mismatch": "the outputs differ",
            "unsupported": "sqlite3 ran the record and flow-sqlite refused it with a parse error or an unsupported-function error",
            "not_run": "flow-sqlite crashed or timed out before the record",
            "skipped": "gated off for sqlite by skipif or onlyif",
            "code": STATUS_CODE,
        },
        "totals": dict(total, pass_rate_percent=rate(total)),
        "files": [dict(r, pass_rate_percent=rate(r["counts"])) for r in results],
    }


def write_md(d):
    t = d["totals"]
    L = []
    L.append("# Parity dashboard")
    L.append("")
    L.append("Generated by `python3 tests/parity/parity.py`. Do not edit by hand.")
    L.append("")
    L.append("- Reference: %s" % d["reference"]["version"])
    L.append("- Upstream corpus: %s at commit `%s`" % (d["upstream"]["repo"], d["upstream"]["commit"]))
    L.append("- flow-sqlite commit: `%s`" % d["flow_sqlite_commit"])
    L.append("")
    L.append("## Result")
    L.append("")
    den = t["match"] + t["mismatch"] + t["unsupported"] + t["not_run"]
    L.append("**%s%%** of %d records match sqlite3 (%d match, %d mismatch, %d unsupported, %d not run; %d skipped by upstream gates and left out of the rate)."
             % (t["pass_rate_percent"], den, t["match"], t["mismatch"], t["unsupported"], t["not_run"], t["skipped"]))
    L.append("")
    L.append("Records run in file order in one session per engine. A failed setup statement usually makes later records in the same file mismatch as well, so one unsupported feature can lower the rate of every record after it.")
    L.append("")
    L.append("## Per file")
    L.append("")
    L.append("| File | Records | Match | Mismatch | Unsupported | Not run | Skipped | Rate |")
    L.append("|---|---:|---:|---:|---:|---:|---:|---:|")
    for f in d["files"]:
        c = f["counts"]
        L.append("| %s | %d | %d | %d | %d | %d | %d | %s%% |" % (
            f["path"], f["records"], c["match"], c["mismatch"], c["unsupported"], c["not_run"], c["skipped"], f["pass_rate_percent"]))
    L.append("")
    L.append("## Statements and queries")
    L.append("")
    L.append("| Kind | Match | Mismatch | Unsupported | Not run |")
    L.append("|---|---:|---:|---:|---:|")
    for kind in ("statement", "query"):
        agg = {k: sum(f["by_kind"][kind][k] for f in d["files"]) for k in STATUS_CODE}
        L.append("| %s | %d | %d | %d | %d |" % (kind, agg["match"], agg["mismatch"], agg["unsupported"], agg["not_run"]))
    L.append("")
    L.append("## First divergences per file")
    L.append("")
    for f in d["files"]:
        if not f["samples"]:
            continue
        L.append("### %s" % f["path"])
        L.append("")
        for s in f["samples"]:
            L.append("- record %d (%s): `%s`" % (s["record"], s["status"], s["sql"].replace("`", "'")))
            L.append("  - sqlite3: `%s`" % " / ".join(s["sqlite3"]).replace("`", "'")[:160])
            L.append("  - flow: `%s`" % " / ".join(s["flow"]).replace("`", "'")[:160])
        L.append("")
    L.append("## Reference build")
    L.append("")
    L.append("Compile options of the sqlite3 used as the oracle:")
    L.append("")
    L.append("`%s`" % " ".join(d["reference"]["compile_options"]))
    L.append("")
    return "\n".join(L)


def check(new, old):
    bad = []
    old_files = {f["path"]: f["results"] for f in old["files"]}
    for f in new["files"]:
        o = old_files.get(f["path"])
        if o is None:
            continue
        n = f["results"]
        if len(n) != len(o):
            bad.append("%s: record count changed %d -> %d" % (f["path"], len(o), len(n)))
            continue
        lost = [i for i in range(len(o)) if o[i] == "m" and n[i] != "m"]
        if lost:
            bad.append("%s: %d record(s) stopped matching, first at record %d" % (f["path"], len(lost), lost[0]))
    return bad


def main(argv):
    spec = load_slice()
    if "--pin" in argv:
        fetch(spec, pin=True)
        return 0
    fetch(spec)
    if not os.path.exists(REPL):
        sys.exit("build/repl not found: build it first (python3 tests/difftest.py builds it)")
    only = argv[argv.index("--only") + 1] if "--only" in argv else None
    files = [f for f in spec["files"] if not only or only in f]
    with concurrent.futures.ThreadPoolExecutor(max_workers=WORKERS) as ex:
        results = list(ex.map(lambda f: run_file(spec, f), files))
    dash = build_dashboard(spec, results)
    t = dash["totals"]
    for r in dash["files"]:
        print("%-46s %6d records  %6.2f%%  (m=%d x=%d u=%d n=%d s=%d)" % (
            r["path"], r["records"], r["pass_rate_percent"], r["counts"]["match"], r["counts"]["mismatch"],
            r["counts"]["unsupported"], r["counts"]["not_run"], r["counts"]["skipped"]))
    print("TOTAL pass rate %.2f%%  (%s)" % (t["pass_rate_percent"], {k: t[k] for k in STATUS_CODE}))
    if "--check" in argv:
        if not os.path.exists(OUT_JSON):
            sys.exit("no committed dashboard to check against")
        bad = check(dash, json.load(open(OUT_JSON)))
        for b in bad:
            print("REGRESSION", b)
        print("parity check:", "FAIL" if bad else "ok")
        return 1 if bad else 0
    if only:
        print("--only given: dashboard not written")
        return 0
    os.makedirs(os.path.dirname(OUT_JSON), exist_ok=True)
    json.dump(dash, open(OUT_JSON, "w"), indent=1)
    open(OUT_JSON, "a").write("\n")
    open(OUT_MD, "w").write(write_md(dash))
    print("wrote", OUT_JSON, OUT_MD)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
