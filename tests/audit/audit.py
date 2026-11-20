#!/usr/bin/env python3
"""audit.py: audit flow-sqlite against the pinned sqlite3 for four surfaces.

  pragmas      every name in pragma_pragma_list
  functions    every row of pragma_function_list
  keywords     the 147 SQLite keywords, one grammar use each (keywords.py)
  error order  curated statements whose errors arrive at prepare time or at
               run time (errorcases.py)

Each item runs through both engines with the record runner in
tests/parity/parity.py. sqlite3 is the oracle. Item status:

  supported    flow-sqlite output equals sqlite3 output on every probe
  divergent    both ran and the outputs differ (or flow crashed)
  unsupported  sqlite3 ran a probe and flow-sqlite refused it with a parse
               error or an unsupported-function error
  unprobed     sqlite3 itself rejects every probe, so nothing was compared

Items can carry a category: core (default), shell-extension (functions that
exist only in the sqlite3 CLI), optional-extension, compile-option,
intentional (a divergence kept on purpose, with a reason) or
nondeterministic (output cannot be compared, only acceptance).

Usage:
  python3 tests/audit/audit.py            run and write compat/audit.{json,md}
  python3 tests/audit/audit.py --check    run and fail when the inventory or any
                                          status differs from the committed json
"""
import concurrent.futures
import json
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "tests", "parity"))
sys.path.insert(0, HERE)
import parity  # noqa: E402
import keywords  # noqa: E402
import errorcases  # noqa: E402

parity.FLOW_TIMEOUT = 30
OUT_JSON = os.path.join(ROOT, "compat", "audit.json")
OUT_MD = os.path.join(ROOT, "compat", "audit.md")
SQLITE3 = parity.SQLITE3
WORKERS = int(os.environ.get("PARITY_WORKERS", "4"))

# Categories that are not decided by output. Reasons are plain text.
NOTES = {
    ("pragma", "activate_extensions"): ("optional-extension", "SEE and CEROD only; a no-op in a stock build"),
    ("pragma", "key"): ("optional-extension", "SEE only"),
    ("pragma", "rekey"): ("optional-extension", "SEE only"),
    ("pragma", "hexkey"): ("optional-extension", "SEE only"),
    ("pragma", "hexrekey"): ("optional-extension", "SEE only"),
    ("pragma", "textkey"): ("optional-extension", "SEE only"),
    ("pragma", "textrekey"): ("optional-extension", "SEE only"),
    ("pragma", "lock_proxy_file"): ("compile-option", "only meaningful with proxy locking on macOS builds"),
    ("pragma", "compile_options"): ("intentional", "lists the options of the sqlite3 build; flow-sqlite has its own build"),
    ("pragma", "hard_heap_limit"): ("compile-option", "depends on SQLITE_ENABLE_MEMORY_MANAGEMENT"),
    ("pragma", "soft_heap_limit"): ("compile-option", "depends on SQLITE_ENABLE_MEMORY_MANAGEMENT"),
    ("function", "sqlite_version"): ("intentional", "reports the library version string"),
    ("function", "sqlite_source_id"): ("intentional", "reports the library source id"),
    ("function", "sqlite_compileoption_get"): ("intentional", "lists the compile options of the sqlite3 build; flow-sqlite has no option list and returns NULL"),
    ("function", "sqlite_compileoption_used"): ("intentional", "tests the compile options of the sqlite3 build; flow-sqlite has none and returns 0"),
    ("pragma", "data_version"): ("nondeterministic", "the value depends on the write history of the connection"),
    ("function", "random"): ("nondeterministic", "random output"),
    ("function", "randomblob"): ("nondeterministic", "random output"),
}


# ---------------------------------------------------------------------------
# Running probes
# ---------------------------------------------------------------------------
def rec(sql):
    return {"kind": "query", "sort": "", "sql": sql, "skip": False}


def run_records(records):
    """Run records in one fresh session per engine. Returns (flow, sqlite)
    chunk lists."""
    script = parity.build_script(records)
    with tempfile.TemporaryDirectory(prefix="audit.") as wd:
        fdir, sdir = os.path.join(wd, "f"), os.path.join(wd, "s")
        os.makedirs(fdir)
        os.makedirs(sdir)
        sch = parity.run_sqlite(script, sdir, len(records))
        fout, _rc = parity.run_flow(script, fdir)
    return parity.split_chunks(fout, len(records)), sch


def sqlite_errored(chunk):
    return any(x.startswith("ERR ") for x in parity.normalize(chunk or "", False, "query", ""))


def judge(records, fch, sch, first):
    """Judge records[first:] against each other. Returns (status, detail list).
    A record whose sqlite3 side is an error is only compared when `errors` of
    sqlite3 are part of the probe (error-order cases)."""
    details = []
    for i in range(first, len(records)):
        st = parity.classify(records[i], fch[i], sch[i])
        details.append({
            "sql": records[i]["sql"][:160], "result": st,
            "sqlite3": parity.normalize(sch[i] or "", False, "query", "")[:3],
            "flow": parity.normalize(fch[i] or "", True, "query", "")[:3],
        })
    return details


def worst(results):
    order = ["not_run", "mismatch", "unsupported", "match"]
    for o in order:
        if o in results:
            return o
    return "match"


TO_STATUS = {"match": "supported", "mismatch": "divergent", "unsupported": "unsupported", "not_run": "divergent"}


# ---------------------------------------------------------------------------
# Inventories from the pinned sqlite3
# ---------------------------------------------------------------------------
def sq(sql):
    p = subprocess.run([SQLITE3, ":memory:", "-separator", "\t", sql], capture_output=True, text=True)
    return [l.split("\t") for l in p.stdout.splitlines() if l]


def pragma_inventory():
    return [r[0] for r in sq("SELECT name FROM pragma_pragma_list ORDER BY name")]


def function_inventory():
    rows = sq("SELECT name, builtin, type, narg FROM pragma_function_list ORDER BY name, narg, type")
    return [{"name": r[0], "builtin": int(r[1]), "type": r[2], "narg": int(r[3])} for r in rows]


# ---------------------------------------------------------------------------
# Functions
# ---------------------------------------------------------------------------
ARGSETS = {
    0: [[]],
    1: [["1"], ["-2.5"], ["'abc'"], ["NULL"], ["x'4142'"], ["'2024-03-05 06:07:08'"], ["'{\"a\":[1,2]}'"], ["'[1,2,3]'"]],
    2: [["1", "2"], ["'abc'", "'b'"], ["2.5", "1"], ["'2024-03-05'", "'+1 day'"], ["'{\"a\":1}'", "'$.a'"], ["'abc'", "1"], ["x'4142'", "'abc'"]],
    3: [["1", "2", "3"], ["'abc'", "1", "2"], ["'abcabc'", "'b'", "'x'"], ["'{\"a\":1}'", "'$.a'", "2"]],
    4: [["1", "2", "3", "4"], ["'abc'", "1", "2", "3"]],
}


def arg_candidates(narg):
    if narg >= 0:
        return ARGSETS.get(narg, [[str(i + 1) for i in range(narg)]])
    out = []
    for n in (1, 2, 3):
        out.extend(ARGSETS[n])
    return out


def probe_sql(fn, args, ftype):
    call = "%s(%s)" % (fn["name"], ", ".join(args))
    cols = ", ".join(["a", "c", "b"][:max(len(args), 1)])
    if ftype == "scalar":
        return "SELECT %s" % call
    if ftype == "aggregate":
        # arguments are columns so the aggregate sees three rows
        cargs = ", ".join(["a", "b", "c", "a"][:len(args)]) if args else ""
        return "SELECT %s(%s) FROM tt" % (fn["name"], ("DISTINCT " if False else "") + cargs)
    cargs = ", ".join(["a", "b", "c", "a"][:len(args)]) if args else ""
    return "SELECT %s(%s) OVER (ORDER BY a) FROM tt" % (fn["name"], cargs)


FUNC_SETUP = [
    "CREATE TABLE tt(a INTEGER, b TEXT, c REAL)",
    "INSERT INTO tt VALUES(1,'abc',1.5),(2,'abd',-2.5),(3,'xyz',3.0)",
]


def audit_functions():
    inv = function_inventory()
    records = [rec(s) for s in FUNC_SETUP]
    index = []  # (inv_i, form, sql, rec_i)
    for k, fn in enumerate(inv):
        if not fn["builtin"]:
            continue
        forms = ["scalar", "aggregate", "window"]
        for form in forms:
            for args in arg_candidates(fn["narg"]):
                if form != "scalar" and not args and fn["narg"] != 0:
                    continue
                sql = probe_sql(fn, args, form)
                index.append((k, form, sql, len(records)))
                records.append(rec(sql))
    fch, sch = run_records(records)
    if any(c is None for c in fch):
        sys.exit("flow-sqlite stopped before the end of the function probes (crash or timeout); audit aborted")
    per = {k: [] for k in range(len(inv))}
    for k, form, sql, ri in index:
        if sqlite_errored(sch[ri]):
            continue  # sqlite3 rejects this probe, nothing to compare
        st = parity.classify(records[ri], fch[ri], sch[ri])
        per[k].append((form, sql, st, sch[ri], fch[ri]))
    rows = []
    for k, fn in enumerate(inv):
        results = per[k]
        key = ("function", fn["name"])
        cat, reason = NOTES.get(key, (None, None))
        if cat is None:
            cat = "core" if fn["builtin"] else "shell-extension"
        if not fn["builtin"]:
            # CLI-only functions can touch files and the network, so they are not run
            status, probe, detail = "unprobed", "", {"reason_unprobed": "sqlite3 CLI extension, not run"}
        elif not results:
            status, probe = "unprobed", ""
            detail = {}
        else:
            if cat == "nondeterministic":
                sts = ["supported" if r[2] != "unsupported" else "unsupported" for r in results]
                status = "unsupported" if "unsupported" in sts and "supported" not in sts else "supported"
                bad = results[0]
            else:
                sts = [TO_STATUS[r[2]] for r in results]
                status = "supported"
                for w in ("divergent", "unsupported"):
                    if w in sts:
                        status = w
                        break
                bad = results[sts.index(status)] if status != "supported" else results[0]
            probe = bad[1]
            detail = {"sqlite3": parity.normalize(bad[3], False, "query", "")[:2],
                      "flow": parity.normalize(bad[4] or "", True, "query", "")[:2],
                      "probes_run": len(results)}
        row = {"area": "function", "name": fn["name"], "narg": fn["narg"],
               "kind": {"s": "scalar", "a": "aggregate", "w": "window"}.get(fn["type"], fn["type"]),
               "category": cat, "status": status, "probe": probe}
        row.update(detail)
        if reason:
            row["reason"] = reason
        rows.append(row)
    return rows


# ---------------------------------------------------------------------------
# Isolated probes (pragmas, keywords)
# ---------------------------------------------------------------------------
PRAGMA_SETUP = [
    "CREATE TABLE t(a INTEGER PRIMARY KEY, b TEXT, c REAL)",
    "CREATE INDEX ix ON t(b)",
    "INSERT INTO t VALUES(1,'x',1.5),(2,'y',2.5)",
]


def run_isolated(setup, stmts):
    records = [rec(s) for s in setup] + [rec(s) for s in stmts]
    fch, sch = run_records(records)
    return judge(records, fch, sch, len(setup))


def pragma_forms(name):
    return ["PRAGMA %s" % name, "PRAGMA %s(t)" % name, "PRAGMA %s=1" % name, "PRAGMA main.%s" % name]


def audit_one_pragma(name):
    results = []
    for form in pragma_forms(name):
        d = run_isolated(PRAGMA_SETUP, [form])[0]
        if any(x.startswith("ERR ") for x in d["sqlite3"]):
            continue
        results.append(d)
    cat, reason = NOTES.get(("pragma", name), ("core", None))
    if not results:
        status, probe, detail = "unprobed", "", {}
    else:
        sts = [TO_STATUS[r["result"]] for r in results]
        status = "supported"
        for w in ("divergent", "unsupported"):
            if w in sts:
                status = w
                break
        bad = results[sts.index(status)] if status != "supported" else results[0]
        probe = bad["sql"]
        detail = {"sqlite3": bad["sqlite3"][:2], "flow": bad["flow"][:2], "probes_run": len(results)}
    row = {"area": "pragma", "name": name, "category": cat, "status": status, "probe": probe}
    row.update(detail)
    if reason:
        row["reason"] = reason
    return row


def split_statements(text):
    """Split on ';' but keep a CREATE TRIGGER ... END body in one piece."""
    out, cur = [], ""
    for part in text.split(";"):
        cur = (cur + ";" + part) if cur else part
        head = cur.strip().upper()
        if head.startswith("CREATE TRIGGER") and not head.endswith("END"):
            continue
        if cur.strip():
            out.append(cur.strip())
        cur = ""
    return out


def audit_one_keyword(kw):
    stmts = split_statements(keywords.EXEMPLAR[kw])
    ds = run_isolated(keywords.SETUP, stmts)
    sts = [TO_STATUS[d["result"]] for d in ds]
    status = "supported"
    for w in ("divergent", "unsupported"):
        if w in sts:
            status = w
            break
    bad = ds[sts.index(status)] if status != "supported" else ds[-1]
    row = {"area": "keyword", "name": kw, "category": "core", "status": status, "probe": keywords.EXEMPLAR[kw]}
    if status != "supported":
        row.update({"failing": bad["sql"], "sqlite3": bad["sqlite3"][:2], "flow": bad["flow"][:2]})
    return row


def audit_error_case(case):
    name, stmts = case
    ds = run_isolated(errorcases.SETUP, stmts)
    sts = [TO_STATUS[d["result"]] for d in ds]
    status = "supported"
    for w in ("divergent", "unsupported"):
        if w in sts:
            status = w
            break
    row = {"area": "error_order", "name": name, "category": "core", "status": status, "probe": "; ".join(stmts)}
    if status != "supported":
        bad = ds[sts.index(status)]
        row.update({"failing": bad["sql"], "sqlite3": bad["sqlite3"][:2], "flow": bad["flow"][:2]})
    return row


# ---------------------------------------------------------------------------
# Issue links. Every unsupported or divergent core row points at the focused
# issue that tracks it.
# ---------------------------------------------------------------------------
MATH = set("acos acosh asin asinh atan atan2 atanh ceil ceiling cos cosh degrees exp floor ln log log10 log2 mod pi pow power "
           "radians sign sin sinh sqrt tan tanh trunc".split())
ISSUE_MATH, ISSUE_JSON, ISSUE_FUNCS, ISSUE_FUNC_DIFF = 23, 24, 25, 26
ISSUE_PRAGMA, ISSUE_GRAMMAR, ISSUE_ERRORS = 27, 28, 29


def issue_for(r):
    if r["status"] not in ("unsupported", "divergent") or r["category"] not in ("core", "compile-option"):
        return None
    if r["area"] == "function":
        if r["name"] in MATH:
            return ISSUE_MATH
        if r["name"].startswith("json"):
            return ISSUE_JSON
        return ISSUE_FUNCS if r["status"] == "unsupported" else ISSUE_FUNC_DIFF
    return {"pragma": ISSUE_PRAGMA, "keyword": ISSUE_GRAMMAR, "error_order": ISSUE_ERRORS}[r["area"]]


# ---------------------------------------------------------------------------
# Output
# ---------------------------------------------------------------------------
def summarize(rows):
    out = {}
    for r in rows:
        a = out.setdefault(r["area"], {})
        a[r["status"]] = a.get(r["status"], 0) + 1
    return out


def write_md(d):
    L = ["# Audit of SQL, function, pragma and error-order surface", "",
         "Generated by `python3 tests/audit/audit.py`. Do not edit by hand.", "",
         "- Reference: %s" % d["reference"]["version"],
         "- Inventories: `pragma_pragma_list`, `pragma_function_list`, the SQLite keyword list (147 words) and a curated error-order list",
         "- flow-sqlite commit: `%s`" % d["flow_sqlite_commit"], "",
         "Status meanings: supported (output equals sqlite3 on every probe), divergent (both ran, outputs differ), unsupported (flow-sqlite refused what sqlite3 ran), unprobed (sqlite3 rejected every probe).",
         "Categories: core, shell-extension (exists only in the sqlite3 CLI), optional-extension, compile-option, intentional, nondeterministic.", "",
         "## Summary", "", "| Area | Supported | Divergent | Unsupported | Unprobed |", "|---|---:|---:|---:|---:|"]
    for area, c in d["summary"].items():
        L.append("| %s | %d | %d | %d | %d |" % (area, c.get("supported", 0), c.get("divergent", 0), c.get("unsupported", 0), c.get("unprobed", 0)))
    L.append("")
    for area in ("pragma", "function", "keyword", "error_order"):
        rows = [r for r in d["rows"] if r["area"] == area]
        L.append("## %s" % {"pragma": "Pragmas", "function": "Functions", "keyword": "Keywords", "error_order": "Error order"}[area])
        L.append("")
        ok = sorted(set(r["name"] for r in rows if r["status"] == "supported"))
        if ok:
            L.append("Supported (%d): %s" % (len(ok), ", ".join("`%s`" % n for n in ok)) if area != "error_order" else "Supported (%d cases)" % len(ok))
            L.append("")
        rest = [r for r in rows if r["status"] != "supported"]
        if rest:
            L.append("| Name | Status | Category | Issue | Probe | sqlite3 | flow-sqlite |")
            L.append("|---|---|---|---|---|---|---|")
            for r in rest:
                probe = (r.get("failing") or r.get("probe") or "").replace("|", "\\|").replace("`", "'")
                s3 = " / ".join(r.get("sqlite3", [])).replace("|", "\\|").replace("`", "'")
                fl = " / ".join(r.get("flow", [])).replace("|", "\\|").replace("`", "'")
                nm = r["name"] + ("/%d" % r["narg"] if area == "function" else "")
                L.append("| %s | %s | %s | %s | `%s` | `%s` | `%s` |" % (nm, r["status"], r["category"], ("#%d" % r["issue"]) if r.get("issue") else "", probe[:90], s3[:60], fl[:60]))
            L.append("")
    return "\n".join(L) + "\n"


def collect():
    with concurrent.futures.ThreadPoolExecutor(max_workers=WORKERS) as ex:
        prag = list(ex.map(audit_one_pragma, pragma_inventory()))
        kws = list(ex.map(audit_one_keyword, keywords.KEYWORDS))
        errs = list(ex.map(audit_error_case, errorcases.CASES))
    funcs = audit_functions()
    rows = prag + funcs + kws + errs
    for r in rows:
        n = issue_for(r)
        if n:
            r["issue"] = n
    return rows


def key_of(r):
    return "%s:%s:%s" % (r["area"], r["name"], r.get("narg", ""))


def main(argv):
    rows = collect()
    d = {"schema_version": 1, "generated_by": "python3 tests/audit/audit.py",
         "flow_sqlite_commit": parity.git_rev(), "reference": parity.reference_info(),
         "summary": summarize(rows), "rows": rows}
    for area, c in d["summary"].items():
        print("%-12s %s" % (area, c))
    if "--check" in argv:
        old = json.load(open(OUT_JSON))
        a = {key_of(r): r["status"] for r in old["rows"]}
        b = {key_of(r): r["status"] for r in rows}
        bad = []
        for k in sorted(set(a) | set(b)):
            if a.get(k) != b.get(k):
                bad.append("%s: %s -> %s" % (k, a.get(k), b.get(k)))
        for x in bad:
            print("DRIFT", x)
        if old["reference"]["version"] != d["reference"]["version"]:
            print("DRIFT sqlite3 version changed")
            bad.append("version")
        print("audit check:", "FAIL" if bad else "ok")
        return 1 if bad else 0
    json.dump(d, open(OUT_JSON, "w"), indent=1)
    open(OUT_JSON, "a").write("\n")
    open(OUT_MD, "w").write(write_md(d))
    print("wrote", OUT_JSON, OUT_MD)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
