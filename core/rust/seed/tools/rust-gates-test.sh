#!/usr/bin/env sh
# Перевірка tools/rust-gates.sh з підставним docker: пропущений крок контейнера (код 4) записано у файл пропусків, а не
# названо червоним. Заготовка Harness: файл належить проєктові, як і сам rust-gates.sh.
# Запуск: sh tools/rust-gates-test.sh (@@PREFIX@@_TEST_SH=dash — іншим shell).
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

# $1 — назва, $2 — код контейнера, $3 — очікуваний код воріт, $4 — скільки пропусків має бути записано
check() {
  code=0
  : > "$work/skipped"
  output=$(FAKE_RUN=$2 PATH="$work/bin:$PATH" "$RUN_SH" "$work/repo/tools/rust-gates.sh" orders 2>&1) || code=$?
  count=$(wc -l < "$work/skipped" | tr -d ' ')
  if [ "$code" -eq "$3" ] && [ "$count" = "$4" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: код $code (очікувався $3), пропусків $count (очікувалось $4); вивід: $output"
    failures=$((failures + 1))
  fi
}

check "усе зелене" 0 0 0
check "щось пропущено" 4 0 1
check "червоно" 1 1 0
check "контейнер не запустився" 125 1 0

[ "$failures" -eq 0 ] || exit 1
