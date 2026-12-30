#!/usr/bin/env sh
# Test of tools/rust-gates.sh with a fake docker: a skipped container step (code 4) is recorded in the skip file, not
# called red. Harness seed: the file belongs to the project, like rust-gates.sh itself.
# Run: sh tools/rust-gates-test.sh (@@PREFIX@@_TEST_SH=dash — with another shell).
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
RUN_SH=${@@PREFIX@@_TEST_SH:-sh}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM
failures=0

mkdir -p "$work/bin" "$work/repo/tools" "$work/repo/orders"
cp "$ROOT/tools/rust-gates.sh" "$work/repo/tools/"
echo '[package]' > "$work/repo/orders/Cargo.toml"
echo 'channel = "1.90.0"' > "$work/repo/orders/rust-toolchain.toml"
printf '#!/usr/bin/env sh\n[ "$1" != run ] || exit "$FAKE_RUN"\n' > "$work/bin/docker"
chmod +x "$work/bin/docker"
export @@PREFIX@@_SKIPPED_FILE="$work/skipped"

# $1 — name, $2 — container code, $3 — expected gate code, $4 — how many skips must be recorded
check() {
  code=0
  : > "$work/skipped"
  output=$(FAKE_RUN=$2 PATH="$work/bin:$PATH" "$RUN_SH" "$work/repo/tools/rust-gates.sh" orders 2>&1) || code=$?
  count=$(wc -l < "$work/skipped" | tr -d ' ')
  if [ "$code" -eq "$3" ] && [ "$count" = "$4" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: code $code (expected $3), skips $count (expected $4); output: $output"
    failures=$((failures + 1))
  fi
}

check "all green" 0 0 0
check "something skipped" 4 0 1
check "red" 1 1 0
check "container did not start" 125 1 0

[ "$failures" -eq 0 ] || exit 1
