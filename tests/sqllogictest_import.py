#!/usr/bin/env python3
"""sqllogictest_import.py — port sqllogictest records into differential corpus
scripts.

The sqllogictest suite (github.com/gregrahn/sqllogictest) is a collection of
"statement" / "query" records with baked-in expected results. Our harness does
not need the expected values: it diffs flow-sqlite against the system sqlite3
CLI directly, so this converter keeps only the SQL and lets the differential
runner judge correctness.

Unsupported-syntax filter
-------------------------
flow-sqlite implements a deliberate subset of SQL: CREATE/DROP TABLE,
INSERT/UPDATE/DELETE, SELECT with WHERE / GROUP BY / HAVING / ORDER BY /
LIMIT (incl. the OFFSET forms), compound SELECTs (UNION/INTERSECT/EXCEPT),
CREATE/DROP VIEW, table aliases (AS and implicit), COLLATE, the aggregates
(COUNT/SUM/AVG/MIN/MAX/GROUP_CONCAT), and the operators
+ - * / = != < <= > >= AND OR << >> & |. Records that use anything else
(REGEXP, TOTAL, ZEROBLEN, RANDOM, FOREIGN KEY/REFERENCES, parenthesized
FROM join groups, ...) are skipped so the corpus exercises only semantics
the engine can express — every remaining record is expected to match
sqlite3 exactly.

Usage: python3 tests/sqllogictest_import.py FILE.test > out.sql
"""

import re
import sys

# ---------------------------------------------------------------------------
# Record grammar (subset used by the classic select*/aggregates tests)
# ---------------------------------------------------------------------------

# sql features flow-sqlite does not implement; a record mentioning any of them
# is dropped. Applied case-insensitively to the whole SQL text.
UNSUPPORTED = [
    # CASE / BETWEEN / LIKE / GLOB / IS [NOT] NULL / IN (list) / DISTINCT /
    # CAST / scalar functions / subqueries / CTEs / EXISTS are all implemented
    # since milestone 7 — only the constructs below remain unsupported.
    # (Correlated subqueries — an outer column referenced inside the nested
    # SELECT — are not yet supported but cannot be detected textually, so
    # regenerated records may need manual pruning for those.)
    # UNION / INTERSECT / EXCEPT / CREATE VIEW since milestone 8;
    # COUNT(DISTINCT x) since milestone 6; DEFAULT / AUTOINCREMENT / CHECK
    # constraints since milestone 9 — no longer filtered. Table aliases
    # (FROM t AS a and implicit FROM t a) since milestone 11, COLLATE since
    # milestone 29, GROUP_CONCAT / QUOTE / the LIMIT offset forms
    # (LIMIT m, n and LIMIT n OFFSET m) since milestone 36 — no longer
    # filtered either.
    # REGEXP: not implemented (the CLI ships it via the shell-only
    # extension). TOTAL / ZEROBLEN: not implemented.
    r"\bREGEXP\b",
    r"\bTOTAL\s*\(", r"\bZEROBLEN\s*\(",
    # FOREIGN KEY / REFERENCES: flow-sqlite still rejects REFERENCES clauses
    # at parse time, so records that declare them would error where sqlite3
    # (foreign_keys=OFF by default) accepts them
    r"\bFOREIGN\s+KEY\b", r"\bREFERENCES\b",
    # RANDOM / RANDOMBLOB: nondeterministic — the values cannot diff
    r"\bRANDOM\s*\(", r"\bRANDOMBLOB\s*\(",
    # parenthesized FROM *join groups* (`FROM (t1 JOIN t2)`) are not
    # supported; a parenthesized subquery (`FROM (SELECT ...)`) IS, so only
    # the non-SELECT form is dropped
    r"\bFROM\s*\(\s*(?!SELECT|WITH)",
    # (unary plus IS supported: the parser treats `+ x` as identity, matching
    # SQLite, so those queries are kept and diffed rather than filtered)
]
UNSUPPORTED_RX = re.compile("|".join(UNSUPPORTED), re.IGNORECASE)

# The projection header for an unaliased expression is its raw SQL text, and
# flow-sqlite's header buffer holds 127 chars (NameBuf). sqlite3 prints the
# full expression, so a longer header would mismatch. Drop such statements.
MAX_HEADER = 127


def _select_parts(sql):
    """Yield the comma-separated projection expressions of a SELECT statement."""
    m = re.match(r"SELECT\s+(.*)$", sql, re.IGNORECASE | re.DOTALL)
    if not m:
        return []
    rest = m.group(1)
    # cut at the first top-level clause keyword
    for kw in (" FROM ", " WHERE ", " GROUP ", " HAVING ", " ORDER ", " LIMIT "):
        m2 = re.search(r"\s" + kw.strip() + r"\s", rest, re.IGNORECASE)
        if m2:
            rest = rest[:m2.start()]
            break
    parts, depth, cur = [], 0, ""
    for ch in rest:
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth = max(0, depth - 1)
        if ch == "," and depth == 0:
            parts.append(cur)
            cur = ""
        else:
            cur += ch
    parts.append(cur)
    return [p.strip() for p in parts]


# sort modes whose row order is unspecified without an explicit ORDER BY
UNORDERED = ("rowsort", "valuesort")


def parse(path):
    """Yield (kind, status, sql) records: kind in {statement, query}."""
    lines = open(path, encoding="utf-8", errors="replace").read().splitlines()
    i = 0
    n = len(lines)
    gated = False  # a skipif/onlyif line gates the next record
    while i < n:
        line = lines[i].strip()
        if not line or line.startswith("#"):
            i += 1
            continue
        if line.startswith("hash-threshold"):
            i += 1  # global directive, not a gate on the next record
            continue
        if line.startswith("skipif") or line.startswith("onlyif") \
                or line.startswith("loop"):
            gated = True
            i += 1
            continue
        if line == "halt":
            # `onlyif <engine>` followed by `halt` skips the rest of the file
            # for THAT engine only. The reference engine here is sqlite3, and
            # the gated engine (mssql/oracle) is never the reference, so the
            # halt must clear the gate — otherwise the first real record
            # (often the CREATE TABLE setup) would be wrongly dropped.
            gated = False
            i += 1
            continue
        m = re.match(r"statement\s+(\w+)", line)
        if m:
            status = m.group(1)
            i += 1
            buf = []
            while i < n and lines[i].strip():
                buf.append(lines[i])
                i += 1
            yield ("statement", status, "\n".join(buf), gated)
            gated = False
            continue
        m = re.match(r"query\s+([A-Z]+)\s+(\w+)", line)
        if m:
            typecols, sortmode = m.group(1), m.group(2)
            i += 1
            buf = []
            while i < n and lines[i].strip() != "----":
                buf.append(lines[i])
                i += 1
            sql = "\n".join(buf).strip()
            # skip the expected-result block (until the next blank line)
            if i < n and lines[i].strip() == "----":
                i += 1
                while i < n and lines[i].strip():
                    i += 1
            # keep every query: sqlite3 and flow-sqlite both scan plain tables
            # in rowid order, so rowsort/valuesort queries still diff cleanly.
            # Any genuine order divergence shows up as a diff to fix.
            yield ("query", "ok", sql, gated)
            gated = False
            continue
        # unrecognized record line: skip it
        i += 1


def main():
    path = sys.argv[1]
    kept = 0
    skipped = 0
    for kind, status, sql, gated in parse(path):
        if gated:
            skipped += 1
            continue
        if UNSUPPORTED_RX.search(sql):
            skipped += 1
            continue
        if kind == "query":
            # an aliased projection (`<long expr> AS x`) has a short header
            # (the alias), so only unaliased parts constrain the header length
            too_long = 0
            for part in _select_parts(sql):
                part = re.sub(r"\s+AS\s+\w+\s*$", "", part).strip()
                if len(part) > MAX_HEADER:
                    too_long = 1
                    break
            if too_long == 1:
                skipped += 1  # header longer than NameBuf's 127 chars
                continue
        # keep error statements: both engines must fail, and the diff normalizes
        # error wording to canonical tokens. The REPL is line-oriented, so each
        # statement must fit on one line: collapse the record's newlines.
        one = re.sub(r"\s+", " ", sql).strip()
        print(one + ";")
        kept += 1
    print("-- sqllogictest import: kept=%d skipped=%d (source: %s)"
          % (kept, skipped, path), file=sys.stderr)


if __name__ == "__main__":
    main()
