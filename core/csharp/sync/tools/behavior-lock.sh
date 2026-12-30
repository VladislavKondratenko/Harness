#!/usr/bin/env sh
# Managed Harness file: do not edit in the project.
# Behavior lock for refactoring: takes a snapshot of results before the changes and compares with it after.
# A refactoring must not add build warnings and must not reduce the number of green tests.
#
#   sh tools/behavior-lock.sh snapshot [<folder>]  — take the lock (once, on clean code before the first wave)
#   sh tools/behavior-lock.sh verify [<folder>]    — rebuild, check and compare with the lock (gates of every wave)
#
# <folder> — a part of the repository with its own solution (services/<service>); without it, the solution in the root.
# Layers: build (build warnings), test (dotnet test: all projects green, no fewer passed tests).
# Choosing layers: LAYERS="build" sh tools/behavior-lock.sh verify
# Long tests outside the lock: TEST_FILTER="Category!=Slow" sh tools/behavior-lock.sh verify
#
# Database addresses for tests come from environment variables; variables from `.env` in the root (if any) are loaded.
# The lock is stored in `.behavior-baseline/` (it must be in .gitignore).
# The build goes to a separate artifacts folder outside the repository, so as not to disturb locally running hosts
# (they lock DLLs).

# No -e on purpose: a non-zero grep or find code here is data ("no matches"), not a failure; each step checks itself.
set -u

MODE="${1:-}"
FOLDER="${2:-}"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
LAYERS="${LAYERS:-build test}"
FAILED=""

say() { printf '%s\n' "$*"; }
fail() { FAILED="$FAILED $1"; say "FAIL [$1] $2"; }
has_layer() { case " $LAYERS " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }

# Variables from `.env` (if the file exists): one set in the environment wins, quotes around the value are removed.
load_env_file() {
  [ -f "$ROOT/.env" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    line=$(printf '%s' "$line" | tr -d '\r')
    case "$line" in ''|'#'*) continue ;; *=*) ;; *) continue ;; esac
    name=${line%%=*}
    value=${line#*=}
    case "$name" in ''|[0-9]*|*[!A-Za-z0-9_]*) continue ;; esac
    value=${value#\"}; value=${value%\"}
    eval "current=\${$name:-}"
    if [ -z "$current" ]; then
      export "$name=$value"
    fi
  done < "$ROOT/.env"
}

case "$MODE" in
  snapshot|verify) ;;
  *) say "Usage: sh tools/behavior-lock.sh snapshot|verify [<folder>]   (layers: LAYERS=\"$LAYERS\")"; exit 2 ;;
esac

if [ -n "$FOLDER" ]; then
  if [ ! -d "$FOLDER" ]; then
    say "No folder $FOLDER."
    exit 2
  fi
  SCOPE=$(cd "$FOLDER" && pwd)
  SOLUTION=$(find "$SCOPE" -maxdepth 1 -name '*.slnx' | LC_ALL=C sort | head -n 1)
  BASELINE="$ROOT/.behavior-baseline/${SCOPE##*/}"
else
  SCOPE="$ROOT"
  SOLUTION="$ROOT/@@solution@@"
  BASELINE="$ROOT/.behavior-baseline"
fi
if [ ! -f "$SOLUTION" ]; then
  say "No solution (.slnx) in $SCOPE — cannot take a lock."
  exit 2
fi

# The work folder is separate for each checkout (by path hash), so that parallel sessions in different worktrees
# do not overwrite each other's build artifacts.
SCOPE_KEY=$(printf '%s' "$SCOPE" | cksum | cut -d' ' -f1)
WORK="${TMPDIR:-${TEMP:-/tmp}}/@@prefix@@-behavior-lock-$SCOPE_KEY"
ARTIFACTS="$WORK/artifacts"

# verify without a lock proves nothing: there is nothing to compare with, so it is an error, not a green run.
require_baseline() {
  if [ ! -f "$BASELINE/$2" ]; then
    say "FAIL [$1] no lock ($BASELINE/$2): first run sh tools/behavior-lock.sh snapshot $FOLDER"
    exit 1
  fi
}

layer_build() {
  if ! dotnet build "$SOLUTION" --no-incremental --artifacts-path "$ARTIFACTS" > "$WORK/build.log" 2>&1; then
    fail build "the build failed, see $WORK/build.log"
    grep -E ' error ' "$WORK/build.log" | sort -u | head -20
    return
  fi
  grep -E ' warning ' "$WORK/build.log" | grep -v 'NU19' | sed -E 's/\([0-9]+,[0-9]+\)//' \
    | LC_ALL=C sort -u > "$WORK/warnings.txt"
  now=$(wc -l < "$WORK/warnings.txt" | tr -d ' ')
  if [ "$MODE" = "snapshot" ]; then
    printf '%s\n' "$now" > "$BASELINE/warning-count.txt"
    say "saved [build] warnings: $now"
    return
  fi
  before=$(cat "$BASELINE/warning-count.txt")
  if [ "$now" -gt "$before" ]; then
    fail build "more warnings than before: $before → $now, see $WORK/warnings.txt"
  else
    say "ok   [build] warnings: $before → $now"
  fi
}

# Sum of "Passed: N" from the summary lines of all test projects (`Passed!  - Failed: 0, Passed: 12, …`).
count_passed_tests() {
  grep -E 'Passed!|Пройдено' "$WORK/test.log" | sed -nE 's/.*(Passed|Пройдено): *([0-9]+).*/\2/p' \
    | awk '{ sum += $1 } END { print sum + 0 }'
}

run_tests() {
  if [ -n "${TEST_FILTER:-}" ]; then
    set -- --filter "$TEST_FILTER"
  else
    set --
  fi
  dotnet test "$SOLUTION" --artifacts-path "$ARTIFACTS" --logger "console;verbosity=minimal" "$@" > "$WORK/test.log" 2>&1
}

layer_test() {
  if ! run_tests; then
    fail test "tests are red, see $WORK/test.log"
    tail -30 "$WORK/test.log"
    return
  fi
  now=$(count_passed_tests)
  # Zero tests found means another output format or broken counting: a "0 → 0" lock would prove nothing.
  if [ "$now" -eq 0 ]; then
    fail test "no passed test in the output, see $WORK/test.log (no tests yet — LAYERS=\"build\")"
    return
  fi
  if [ "$MODE" = "snapshot" ]; then
    printf '%s\n' "$now" > "$BASELINE/passed-count.txt"
    say "saved [test] tests passed: $now"
    return
  fi
  before=$(cat "$BASELINE/passed-count.txt")
  if [ "$now" -lt "$before" ]; then
    fail test "fewer green tests than before: $before → $now, see $WORK/test.log"
  else
    say "ok   [test] tests are green, passed: $before → $now"
  fi
}

if [ "$MODE" = "verify" ]; then
  if has_layer build; then require_baseline build warning-count.txt; fi
  if has_layer test; then require_baseline test passed-count.txt; fi
fi

load_env_file
mkdir -p "$WORK"
[ "$MODE" = "snapshot" ] && mkdir -p "$BASELINE"
trap 'exit 130' INT TERM HUP
say "Mode: $MODE; solution: ${SOLUTION##*/}; layers: $LAYERS; lock: $BASELINE"

if has_layer build; then layer_build; fi
if has_layer test; then layer_test; fi

if [ "$MODE" = "snapshot" ]; then
  git -C "$ROOT" rev-parse HEAD > "$BASELINE/commit.txt" 2>/dev/null || say "no git commit yet — commit.txt not written"
  say "Lock taken from commit $(cat "$BASELINE/commit.txt" 2>/dev/null || echo '?')"
fi

if [ -n "$FAILED" ]; then
  say "SUMMARY: failed —$FAILED"
  exit 1
fi
say "SUMMARY: all layers passed"
exit 0
