#!/usr/bin/env sh
# Керований файл Harness: у проєкті не правити.
# Ворота Python (docs/engineering/code-style-python.md, «Ворота якості») — по черзі в кожному пакеті з pyproject.toml.
#
#   sh tools/python-gates.sh                — усі пакети, які бачить git
#   sh tools/python-gates.sh orders tools/importer — лише названі: тека від кореня або назва в py/
#
# Вихід 0 — усе запущене зелене або пакетів немає; 1 — якась перевірка червона; 3 — пропущено: немає uv.
# Пропущено лише mypy — код той самий, а рядок про це йде ще й у файл @@PREFIX@@_SKIPPED_FILE
# (домовленість — у tools/gates.sh).
set -u

root_dir=$(cd "$(dirname "$0")/.." && pwd)
# uv на Windows — звичайна програма, тож шлях до перевіряльника їй потрібен із літерою диска.
native_root=$(cd "$root_dir" && (pwd -W 2>/dev/null || pwd))
cd "$root_dir" || exit 1

if [ "$#" -gt 0 ]; then
  packages=$*
else
  packages=$(git ls-files --cached --others --exclude-standard -- 'pyproject.toml' '*/pyproject.toml' |
    while IFS= read -r file; do dirname "$file"; done | LC_ALL=C sort -u)
fi
if [ -z "$packages" ]; then
  echo "Пакетів із pyproject.toml немає — ворота Python не застосовні."
  exit 0
fi
if ! command -v uv >/dev/null 2>&1; then
  echo "uv не знайдено: потрібен для воріт Python." >&2
  exit 3
fi

log=$(mktemp)
trap 'rm -f "$log"' EXIT
failed=0

# $1 — пакет, решта — аргументи uv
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
    echo "[$name] немає pyproject.toml"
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
    echo "[$name] mypy ПРОПУЩЕНО: у pyproject.toml немає [tool.mypy] (P7)"
    echo "$name — mypy: немає [tool.mypy]" >>"${@@PREFIX@@_SKIPPED_FILE:-/dev/null}"
  fi
  run_gate "$name" run --locked pytest -q
done
exit "$failed"
