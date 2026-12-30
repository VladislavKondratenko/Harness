#!/usr/bin/env sh
# Managed Harness file: do not edit in the project.
# Test of tools/python-gates.sh with a fake uv: a skipped mypy is recorded in the skip file.
# Run: sh tools/python-gates-test.sh (@@PREFIX@@_TEST_SH=dash — with another shell).
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
RUN_SH=${@@PREFIX@@_TEST_SH:-sh}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM
failures=0

mkdir -p "$work/bin" "$work/repo/tools" "$work/repo/py/orders"
cp "$ROOT/tools/python-gates.sh" "$work/repo/tools/"
printf '#!/usr/bin/env sh\nexit 0\n' > "$work/bin/uv"
chmod +x "$work/bin/uv"
export @@PREFIX@@_SKIPPED_FILE="$work/skipped"

# $1 — name, $2 — contents of pyproject.toml, $3 — how many skips must be recorded
check() {
  code=0
  : > "$work/skipped"
  echo "$2" > "$work/repo/py/orders/pyproject.toml"
  output=$(PATH="$work/bin:$PATH" "$RUN_SH" "$work/repo/tools/python-gates.sh" orders 2>&1) || code=$?
  count=$(wc -l < "$work/skipped" | tr -d ' ')
  if [ "$code" -eq 0 ] && [ "$count" = "$3" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: code $code, skips $count (expected $3); output: $output"
    failures=$((failures + 1))
  fi
}

check "mypy without configuration" "[project]" 1
check "mypy configured" "[tool.mypy]" 0

[ "$failures" -eq 0 ] || exit 1
