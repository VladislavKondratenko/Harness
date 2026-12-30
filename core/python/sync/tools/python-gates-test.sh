#!/usr/bin/env sh
# Керований файл Harness: у проєкті не правити.
# Перевірка tools/python-gates.sh з підставним uv: пропущений mypy записано у файл пропусків.
# Запуск: sh tools/python-gates-test.sh (@@PREFIX@@_TEST_SH=dash — іншим shell).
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

# $1 — назва, $2 — вміст pyproject.toml, $3 — скільки пропусків має бути записано
check() {
  code=0
  : > "$work/skipped"
  echo "$2" > "$work/repo/py/orders/pyproject.toml"
  output=$(PATH="$work/bin:$PATH" "$RUN_SH" "$work/repo/tools/python-gates.sh" orders 2>&1) || code=$?
  count=$(wc -l < "$work/skipped" | tr -d ' ')
  if [ "$code" -eq 0 ] && [ "$count" = "$3" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: код $code, пропусків $count (очікувалось $3); вивід: $output"
    failures=$((failures + 1))
  fi
}

check "mypy без конфігурації" "[project]" 1
check "mypy налаштовано" "[tool.mypy]" 0

[ "$failures" -eq 0 ] || exit 1
