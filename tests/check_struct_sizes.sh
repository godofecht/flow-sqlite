#!/bin/bash
# check_struct_sizes.sh — verify the SZ_* byte-size constants in src/dynarr.flow
# against the transpiled C struct layouts. The constants are hand-maintained
# mirrors of the generated C; when a struct grows (new fields), the constant
# MUST be updated or every array allocation of that struct under-allocates
# (heap corruption that surfaces later as a malloc crash). Run after any
# struct change, before committing.
#
# Usage: bash tests/check_struct_sizes.sh [repl.c]   (defaults to build/repl.c;
# pass a path if the C is elsewhere, e.g. main.c)
set -u
C="${1:-build/repl.c}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
C="$ROOT/${C#./}"
DYNARR="$ROOT/src/dynarr.flow"

if [ ! -f "$C" ]; then
  echo "Missing $C. Run 'flow compile src/repl.flow --lenient' first." >&2
  exit 2
fi

python3 - "$C" "$DYNARR" <<'EOF'
import re, subprocess, sys, os

c_path, dyn_path = sys.argv[1], sys.argv[2]
src = open(c_path).read()

def extract(name):
    m = re.search(r'\bstruct %s \{' % name, src)
    if not m:
        return None
    i = src.index('{', m.start())
    depth, j = 0, i
    while j < len(src):
        if src[j] == '{':
            depth += 1
        elif src[j] == '}':
            depth -= 1
            if depth == 0:
                return src[i + 1:j]
        j += 1
    return None

# structs that have SZ_ constants
consts = {}
for m in re.finditer(r'SZ_(\w+): i64 = (\d+)', open(dyn_path).read()):
    consts[m.group(1)] = int(m.group(2))

names = []
for m in re.finditer(r'struct (\w+) \{', src):
    n = m.group(1)
    if n.upper() in consts and n not in names and n[0].isupper():
        names.append(n)

header = '''#include <stdio.h>
#include <stdint.h>
#include <stddef.h>
typedef int8_t i8; typedef int16_t i16; typedef int32_t i32; typedef int64_t i64;
typedef uint8_t u8; typedef uint16_t u16; typedef uint32_t u32; typedef uint64_t u64;
'''
c = header
defs = {}
for n in names:
    b = extract(n)
    if b and len(b) < 6000:
        defs[n] = b
        c += '\nstruct %s {\n%s\n};\ntypedef struct %s %s;\n' % (n, b, n, n)
c += 'int main(void){\n'
for n in defs:
    c += '  printf("%s=%%lld\\n", (long long)sizeof(struct %s));\n' % (n, n)
c += '  return 0;\n}\n'

probe = os.path.join(os.path.dirname(c_path), '.szprobe.c')
open(probe, 'w').write(c)
out = subprocess.run(['clang', probe, '-o', probe + 'bin'],
                     capture_output=True, text=True)
if out.returncode != 0:
    print('probe build failed (struct extraction incomplete?):')
    print(out.stderr[:2000])
    sys.exit(2)
sizes = {}
for line in subprocess.run([probe + 'bin'], capture_output=True, text=True).stdout.splitlines():
    k, _, v = line.partition('=')
    sizes[k] = int(v)
os.unlink(probe)
os.unlink(probe + 'bin')

bad = 0
for n in names:
    if n not in sizes:
        continue
    want = consts[n.upper()]
    if sizes[n] != want:
        print("MISMATCH: %-11s sizeof=%d  SZ_%s=%d" % (n, sizes[n], n.upper(), want))
        bad += 1
for n in sizes:
    if n.upper() not in consts:
        print("no SZ_ constant for struct %s" % n)
        bad += 1
if bad:
    print("\n%d mismatch(es) — update src/dynarr.flow before committing" % bad)
    sys.exit(1)
print("all %d SZ_* struct sizes match the generated C (%s)" % (len(names), os.path.basename(c_path)))
EOF
