#!/usr/bin/env bash
# verify_clean.sh — verify a milestone tag from a pristine clone.
#
# Clones the local repo into a temp dir, checks out the given ref (default:
# the newest tag reachable from HEAD), forces a rebuild from that exact tree,
# runs the self-test demo (src/main.flow) and the differential corpus
# (tests/difftest.py), and reports a single PASS/FAIL. Exit code 0 = pass.
#
# This is the automated form of the manual "clean checkout at <tag>"
# verification used for milestones 1-3, so every future milestone can prove
# its committed tree is buildable standalone the same way.
#
# Note: the clone captures only committed state (a dirty working tree is not
# verified), and the default ref is the newest tag reachable from HEAD — so
# committed-but-untagged work past the newest tag is not what gets verified
# unless a ref is passed explicitly.
#
# Usage:
#   tests/verify_clean.sh                    # newest tag reachable from HEAD
#   tests/verify_clean.sh milestone-3        # a specific tag/branch/commit
#   FLOW=/path/to/flow tests/verify_clean.sh # override the flow launcher

set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FLOW_BIN="${FLOW:-$HOME/flow/flow}"
REF="${1:-$(git -C "$ROOT" describe --tags --abbrev=0 2>/dev/null || echo HEAD)}"
# Neutral temp prefix: on shared machines other agents' test suites have been
# seen cleaning dirs matching this repo's name under /tmp. Use an anonymous
# prefix so a concurrent cleanup cannot delete the clone mid-verify.
WORK="$(mktemp -d "${TMPDIR:-/tmp}/fsqverify.XXXXXX")"

# use coreutils timeout when present so a stalled build/corpus can't hang
TIMEOUT=""
if command -v timeout >/dev/null 2>&1; then
    TIMEOUT="timeout 900"
fi

PASS=0
fail() {
    echo "FAIL: $1" >&2
    PASS=1
}

cleanup() {
    rm -rf "$WORK"
}
trap cleanup EXIT

echo "==> cloning $ROOT into $WORK"
if ! git clone -q "$ROOT" "$WORK/flow-sqlite"; then
    echo "FAIL: clone"
    exit 1
fi
cd "$WORK/flow-sqlite" || exit 1

echo "==> checking out $REF"
if ! git checkout -q "$REF"; then
    echo "FAIL: checkout $REF (no such ref)"
    exit 1
fi
HEAD_SHA="$(git rev-parse --short HEAD)"
echo "    at $HEAD_SHA ($(git describe --tags 2>/dev/null || echo untagged))"
if [ -n "$(git status --porcelain)" ]; then
    fail "dirty tree after checkout"
fi

# Force a rebuild from THIS tree: the hermetic build below always compiles,
# but touching keeps every file's mtime newer than any stale cached binary in
# case a later step reverts to the shared ~/flow/build launcher.
find src -name '*.flow' -exec touch {} +

echo "==> self-test demo (src/main.flow)"
# Hermetic build: Python transpiler + clang into build/ (not the shared
# ~/flow/build dir), so a concurrent build elsewhere on the machine cannot
# clobber this run and the binary provably comes from this checkout's tree.
FLOW_SRC="$(dirname "$FLOW_BIN")/src"
mkdir -p build
if ! $TIMEOUT env PYTHONPATH="$FLOW_SRC" python3 -m flow.transpiler src/main.flow --c --lenient -o build/main.c > main.log 2>&1 \
    || ! $TIMEOUT clang -std=c11 -O2 -Wno-everything -lm build/main.c -o build/main >> main.log 2>&1; then
    echo "    self-test build failed"
    tail -5 main.log
    fail "self-test"
else
    $TIMEOUT ./build/main > main.log 2>&1
    MAIN_RC=$?
    RESULT="$(grep -E 'RESULT: [0-9]+/[0-9]+ checks passed' main.log | tail -1)"
    if [ $MAIN_RC -eq 0 ] && [ -n "$RESULT" ]; then
        echo "    $RESULT"
    else
        echo "    self-test failed (rc=$MAIN_RC)"
        tail -5 main.log
        fail "self-test"
    fi
fi

echo "==> differential corpus (tests/difftest.py)"
NSCRIPTS="$(ls tests/corpus/*.sql 2>/dev/null | wc -l | tr -d ' ')"
if [ "${NSCRIPTS:-0}" -lt 1 ]; then
    fail "corpus (no scripts in tests/corpus/)"
else
    $TIMEOUT env FLOW="$FLOW_BIN" python3 tests/difftest.py > diff.log 2>&1
    DIFF_RC=$?
    SUMMARY="$(grep -E '^corpus: ' diff.log | tail -1)"
    if [ $DIFF_RC -eq 0 ]; then
        echo "    $SUMMARY"
    else
        echo "    corpus failed (rc=$DIFF_RC): ${SUMMARY:-no summary}"
        tail -5 diff.log
        fail "corpus"
    fi
    # interference check: if anything external deleted files from the clone
    # during the run (seen on shared machines), fail loudly instead of
    # trusting a truncated corpus
    NSCRIPTS2="$(ls tests/corpus/*.sql 2>/dev/null | wc -l | tr -d ' ')"
    if [ "${NSCRIPTS2:-0}" -lt "$NSCRIPTS" ]; then
        fail "interference detected: corpus scripts vanished during difftest ($NSCRIPTS -> ${NSCRIPTS2:-0})"
    fi
fi

if [ $PASS -eq 0 ]; then
    echo "VERIFY PASS: $REF ($HEAD_SHA) — self-test + corpus green"
    exit 0
fi
echo "VERIFY FAIL: $REF"
exit 1
