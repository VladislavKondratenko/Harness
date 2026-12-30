#!/usr/bin/env sh
# Перевірка підсумку tools/gates.sh у тимчасовому репозиторії з підставним скриптом частини: пропущене не називається
# зеленим. Заготовка Harness: файл належить проєктові, як і сам gates.sh.
# Запуск: sh tools/gates-test.sh (@@PREFIX@@_TEST_SH=dash — іншим shell).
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

# $1 — назва, $2 — очікуваний код, $3 — текст, який має бути у виводі, $4 — текст, якого там немає
check() {
  code=0
  output=$("$RUN_SH" "$work/tools/gates.sh" --full 2>&1) || code=$?
  verdict=ok
  case $output in *"$3"*) ;; *) verdict="немає «$3»" ;; esac
  case $output in *"$4"*) verdict="є зайве «$4»" ;; esac
  if [ "$verdict" = ok ] && [ "$code" -eq "$2" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: код $code (очікувався $2), $verdict; вивід: $output"
    failures=$((failures + 1))
  fi
}

GREEN="Усі ворота зелені"
check "усе перевірено" 0 "$GREEN" "але пропущено"
export FAKE_SKIP="orders — mypy: немає [tool.mypy]"
check "частина пропустила перевірку" 0 "зелені, але пропущено: python (orders — mypy: немає [tool.mypy])." "$GREEN"
export FAKE_CODE=1
check "червоне важливіше за пропуск" 1 "Червоні кроки: python" "зелені, але"
export FAKE_SKIP= FAKE_CODE=3
check "частину перевірити нічим" 0 "зелені, але пропущено: python." "$GREEN"

[ "$failures" -eq 0 ] || exit 1
