#!/usr/bin/env sh
# Керований файл Harness: у проєкті не правити.
# Фіксація поведінки для рефакторингу: знімає «зліпок» результатів до змін і звіряє з ним після.
# Рефакторинг не має збільшити кількість попереджень збірки й не має зменшити кількість зелених тестів.
#
#   sh tools/behavior-lock.sh snapshot [<тека>]  — зняти зліпок (один раз, на чистому коді перед першою хвилею)
#   sh tools/behavior-lock.sh verify [<тека>]    — перезібрати, перевірити й звірити зі зліпком (ворота кожної хвилі)
#
# <тека> — частина репозиторію з власним рішенням (services/<сервіс>); без неї — рішення в корені.
# Шари: build (попередження збірки), test (dotnet test: усі проєкти зелені, пройдених тестів не менше).
# Вибір шарів: LAYERS="build" sh tools/behavior-lock.sh verify
# Довгі тести поза зліпком: TEST_FILTER="Category!=Slow" sh tools/behavior-lock.sh verify
#
# Адреси баз для тестів беруться зі змінних середовища; змінні з `.env` у корені (якщо він є) підхоплюються.
# Зліпок лежить у `.behavior-baseline/` (має бути в .gitignore).
# Збірка йде в окремий каталог артефактів поза репозиторієм, щоб не заважати запущеним локально хостам (вони
# блокують DLL).

# Без -e навмисно: ненульовий код grep і find тут — дані («збігів немає»), а не збій; кожен крок перевіряє себе явно.
set -u

MODE="${1:-}"
FOLDER="${2:-}"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
LAYERS="${LAYERS:-build test}"
FAILED=""

say() { printf '%s\n' "$*"; }
fail() { FAILED="$FAILED $1"; say "FAIL [$1] $2"; }
has_layer() { case " $LAYERS " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }

# Змінні з `.env` (якщо файл є): задана в середовищі змінна має пріоритет, лапки навколо значення знімаються.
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
  *) say "Використання: sh tools/behavior-lock.sh snapshot|verify [<тека>]   (шари: LAYERS=\"$LAYERS\")"; exit 2 ;;
esac

if [ -n "$FOLDER" ]; then
  if [ ! -d "$FOLDER" ]; then
    say "Немає теки $FOLDER."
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
  say "Немає рішення (.slnx) у $SCOPE — зліпок неможливий."
  exit 2
fi

# Робоча тека — окрема для кожного checkout (за хешем шляху), щоб паралельні сесії в різних worktree
# не перезаписували одна одній артефакти збірки.
SCOPE_KEY=$(printf '%s' "$SCOPE" | cksum | cut -d' ' -f1)
WORK="${TMPDIR:-${TEMP:-/tmp}}/@@prefix@@-behavior-lock-$SCOPE_KEY"
ARTIFACTS="$WORK/artifacts"

# verify без зліпка нічого не доводить: порівнювати нема з чим, тож це помилка, а не зелений прогін.
require_baseline() {
  if [ ! -f "$BASELINE/$2" ]; then
    say "FAIL [$1] немає зліпка ($BASELINE/$2): спершу sh tools/behavior-lock.sh snapshot $FOLDER"
    exit 1
  fi
}

layer_build() {
  if ! dotnet build "$SOLUTION" --no-incremental --artifacts-path "$ARTIFACTS" > "$WORK/build.log" 2>&1; then
    fail build "збірка впала, див. $WORK/build.log"
    grep -E ' error ' "$WORK/build.log" | sort -u | head -20
    return
  fi
  grep -E ' warning ' "$WORK/build.log" | grep -v 'NU19' | sed -E 's/\([0-9]+,[0-9]+\)//' \
    | LC_ALL=C sort -u > "$WORK/warnings.txt"
  now=$(wc -l < "$WORK/warnings.txt" | tr -d ' ')
  if [ "$MODE" = "snapshot" ]; then
    printf '%s\n' "$now" > "$BASELINE/warning-count.txt"
    say "saved [build] попереджень: $now"
    return
  fi
  before=$(cat "$BASELINE/warning-count.txt")
  if [ "$now" -gt "$before" ]; then
    fail build "попереджень стало більше: $before → $now, див. $WORK/warnings.txt"
  else
    say "ok   [build] попереджень: $before → $now"
  fi
}

# Сума «Passed: N» з підсумкових рядків усіх тестових проєктів (`Passed!  - Failed: 0, Passed: 12, …`).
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
    fail test "тести червоні, див. $WORK/test.log"
    tail -30 "$WORK/test.log"
    return
  fi
  now=$(count_passed_tests)
  # Нуль знайдених тестів — інший формат виводу чи зламаний підрахунок: зліпок «0 → 0» нічого б не довів.
  if [ "$now" -eq 0 ]; then
    fail test "у виводі немає жодного пройденого тесту, див. $WORK/test.log (тестів ще немає — LAYERS=\"build\")"
    return
  fi
  if [ "$MODE" = "snapshot" ]; then
    printf '%s\n' "$now" > "$BASELINE/passed-count.txt"
    say "saved [test] пройдено тестів: $now"
    return
  fi
  before=$(cat "$BASELINE/passed-count.txt")
  if [ "$now" -lt "$before" ]; then
    fail test "зелених тестів стало менше: $before → $now, див. $WORK/test.log"
  else
    say "ok   [test] тести зелені, пройдено: $before → $now"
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
say "Режим: $MODE; рішення: ${SOLUTION##*/}; шари: $LAYERS; зліпок: $BASELINE"

if has_layer build; then layer_build; fi
if has_layer test; then layer_test; fi

if [ "$MODE" = "snapshot" ]; then
  git -C "$ROOT" rev-parse HEAD > "$BASELINE/commit.txt" 2>/dev/null || say "git-коміту ще немає — commit.txt не записано"
  say "Зліпок знято з коміту $(cat "$BASELINE/commit.txt" 2>/dev/null || echo '?')"
fi

if [ -n "$FAILED" ]; then
  say "ПІДСУМОК: не пройдено —$FAILED"
  exit 1
fi
say "ПІДСУМОК: усі шари пройдено"
exit 0
