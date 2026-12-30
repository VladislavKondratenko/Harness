#!/usr/bin/env sh
# Managed Harness file: do not edit in the project.
# Python gates (docs/engineering/code-style-python.md, "Quality gates") — in turn in every package with pyproject.toml.
#
#   sh tools/python-gates.sh                — all packages git sees
#   sh tools/python-gates.sh orders tools/importer — only the named ones: folder from the root or a name in py/
#
# Exit 0 — everything run is green or there are no packages; 1 — a check is red; 3 — skipped: no uv.
# Only mypy skipped — the code is the same, and a line about it also goes to the file @@PREFIX@@_SKIPPED_FILE
# (the convention is in tools/gates.sh).
set -u

root_dir=$(cd "$(dirname "$0")/.." && pwd)
# uv on Windows is a native program, so it needs the checker path with a drive letter.
native_root=$(cd "$root_dir" && (pwd -W 2>/dev/null || pwd))
cd "$root_dir" || exit 1

if [ "$#" -gt 0 ]; then
  packages=$*
else
  packages=$(git ls-files --cached --others --exclude-standard -- 'pyproject.toml' '*/pyproject.toml' |
    while IFS= read -r file; do dirname "$file"; done | LC_ALL=C sort -u)
fi
if [ -z "$packages" ]; then
  echo "No packages with pyproject.toml — Python gates do not apply."
  exit 0
fi
if ! command -v uv >/dev/null 2>&1; then
  echo "uv not found: it is required for the Python gates." >&2
  exit 3
fi

log=$(mktemp)
trap 'rm -f "$log"' EXIT
failed=0

# $1 — package, the rest are uv arguments
run_gate() {
  package=$1
  shift
  if (cd "$dir" && uv "$@") >"$log" 2>&1; then
    echo "[$package] uv $* OK"
  else
    echo "[$package] uv $* FAIL"
    tail -n 25 "$log"
    failed=1
  fi
}

has_mypy_config() {
  [ -f "$dir/mypy.ini" ] || [ -f "$dir/.mypy.ini" ] || grep -q '^\[tool\.mypy\]' "$dir/pyproject.toml"
}

for name in $packages; do
  dir=$name
  [ -f "$dir/pyproject.toml" ] || dir="py/$name"
  if [ ! -f "$dir/pyproject.toml" ]; then
    echo "[$name] no pyproject.toml"
    failed=1
    continue
  fi
  run_gate "$name" sync --locked
  run_gate "$name" run --locked ruff format --check .
  run_gate "$name" run --locked ruff check .
  run_gate "$name" run --locked python "$native_root/tools/check_python_style.py" --summary
  if has_mypy_config; then
    run_gate "$name" run --locked mypy
  else
    echo "[$name] mypy SKIPPED: no [tool.mypy] in pyproject.toml (P7)"
    echo "$name — mypy: no [tool.mypy]" >>"${@@PREFIX@@_SKIPPED_FILE:-/dev/null}"
  fi
  run_gate "$name" run --locked pytest -q
done
exit "$failed"
