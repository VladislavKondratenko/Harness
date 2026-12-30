#!/usr/bin/env sh
# Test of the tools/gates.sh summary in a temporary repository with a fake part script: skipped is never called
# green. Harness seed: the file belongs to the project, like gates.sh itself.
# Run: sh tools/gates-test.sh (@@PREFIX@@_TEST_SH=dash — with another shell).
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
RUN_SH=${@@PREFIX@@_TEST_SH:-sh}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM
failures=0

mkdir -p "$work/tools" "$work/py/orders"
cp "$ROOT/tools/gates.sh" "$work/tools/"
echo > "$work/py/orders/pyproject.toml"
echo 'import sys; sys.exit(0)' > "$work/tools/check_markdown.py"
cat > "$work/tools/python-gates.sh" <<'PART'
if [ -n "${FAKE_SKIP:-}" ]; then echo "$FAKE_SKIP" >>"$@@PREFIX@@_SKIPPED_FILE"; fi
exit "${FAKE_CODE:-0}"
PART
git -C "$work" init -q

# $1 — name, $2 — expected code, $3 — text that must be in the output, $4 — text that must not be there
check() {
  code=0
  output=$("$RUN_SH" "$work/tools/gates.sh" --full 2>&1) || code=$?
  verdict=ok
  case $output in *"$3"*) ;; *) verdict="missing \"$3\"" ;; esac
  case $output in *"$4"*) verdict="unwanted \"$4\"" ;; esac
  if [ "$verdict" = ok ] && [ "$code" -eq "$2" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: code $code (expected $2), $verdict; output: $output"
    failures=$((failures + 1))
  fi
}

GREEN="Full gates are green"
check "everything checked" 0 "$GREEN" "but skipped"
export FAKE_SKIP="orders — mypy: no [tool.mypy]"
check "a part skipped a check" 0 "green, but skipped: python (orders — mypy: no [tool.mypy])." "$GREEN."
export FAKE_CODE=1
check "red is more important than skipped" 1 "Red steps: python" "green, but"
export FAKE_SKIP= FAKE_CODE=3
check "nothing to check the part with" 0 "green, but skipped: python." "$GREEN."

[ "$failures" -eq 0 ] || exit 1
