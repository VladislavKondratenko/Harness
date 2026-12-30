#!/usr/bin/env sh
# Керований файл Harness: у проєкті не правити.
# Перевірка tools/check-mobile-push.sh і tools/mobile-gates.sh на тимчасовому репозиторії з підставними gradlew,
# java і xcrun.
# Запуск: sh tools/check-mobile-push-test.sh (@@PREFIX@@_TEST_SH=dash — іншим shell).
set -eu

SCRIPT="$(cd "$(dirname "$0")" && pwd)/check-mobile-push.sh"
GATES="$(dirname "$SCRIPT")/mobile-gates.sh"
RUN_SH=${@@PREFIX@@_TEST_SH:-sh}
ZERO=0000000000000000000000000000000000000000

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM
failures=0

mkdir -p "$work/bin" "$work/repo/mobile" "$work/repo/openapi"
printf '#!/usr/bin/env sh\nexit "${FAKE_JAVA:-0}"\n' > "$work/bin/java"
printf '#!/usr/bin/env sh\nexit "${FAKE_XCODE:-1}"\n' > "$work/bin/xcrun"
printf '#!/usr/bin/env sh\necho "GRADLE $*"\nexit "${FAKE_GRADLE:-0}"\n' > "$work/repo/mobile/gradlew"
chmod +x "$work/bin/java" "$work/bin/xcrun" "$work/repo/mobile/gradlew"

cd "$work/repo"
git init -q
commit() {
  git add -A
  git -c user.name=test -c user.email=test@example.com -c core.hooksPath=/dev/null commit -q -m "$1"
  git rev-parse HEAD
}
base=$(commit base)
git update-ref refs/remotes/origin/@@branch@@ "$base"
echo web > web.txt
web=$(commit web)
echo mobile > mobile/file.txt
mobile=$(commit mobile)
echo other > openapi/other.json
other_api=$(commit other-api)
echo api > openapi/@@prefix@@-api.json
api=$(commit api)

# $1 — назва, $2 — очікування (run|quiet), $3 — очікуваний код, $4 — локальний sha, $5 — віддалений sha
check() {
  code=0
  output=$(printf 'refs/heads/x %s refs/heads/x %s\n' "$4" "$5" |
    ANDROID_HOME="${FAKE_SDK-/sdk}" PATH="$work/bin:$PATH" "$RUN_SH" "$SCRIPT" 2>&1) || code=$?
  case $output in *GRADLE*) actual=run ;; *) actual=quiet ;; esac
  if [ "$actual" = "$2" ] && [ "$code" -eq "$3" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: очікувалось $2 і код $3, отримано $actual і код $code"
    failures=$((failures + 1))
  fi
}

check "мобільний змінено" run 0 "$mobile" "$web"
check "змінено лише веб" quiet 0 "$web" "$base"
check "змінено контракт API" run 0 "$api" "$other_api"
check "змінено інший контракт" quiet 0 "$other_api" "$mobile"
check "нова гілка з мобільним" run 0 "$mobile" "$ZERO"
check "нова гілка без мобільного" quiet 0 "$web" "$ZERO"
check "видалення гілки" quiet 0 "$ZERO" "$mobile"
export FAKE_GRADLE=1
check "червона перевірка зупиняє push" run 1 "$mobile" "$web"
export FAKE_GRADLE=0 FAKE_SDK=
check "немає Android SDK" quiet 0 "$mobile" "$web"
export FAKE_SDK=/sdk FAKE_JAVA=1
check "немає Java" quiet 0 "$mobile" "$web"

export FAKE_JAVA=0

# $1 — назва, $2 — очікуваний код, $3 — шаблон case для виводу tools/mobile-gates.sh
check_gates() {
  code=0
  output=$(ANDROID_HOME="${FAKE_SDK-/sdk}" PATH="$work/bin:$PATH" "$RUN_SH" "$GATES" 2>&1) || code=$?
  # shellcheck disable=SC2254 # шаблон навмисно без лапок
  case $output in $3) matched=true ;; *) matched=false ;; esac
  if [ "$matched" = true ] && [ "$code" -eq "$2" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: очікувався код $2, отримано $code і вивід: $output"
    failures=$((failures + 1))
  fi
}

# $1 — назва, $2 — скільки рядків має бути у файлі пропусків
check_skipped() {
  count=$(wc -l < "$@@PREFIX@@_SKIPPED_FILE" | tr -d ' ')
  if [ "$count" = "$2" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: очікувалось рядків $2, отримано $count"
    failures=$((failures + 1))
  fi
}

export @@PREFIX@@_SKIPPED_FILE="$work/skipped"
: > "$work/skipped"
check_gates "ворота без Xcode" 0 \
  "*iOS ПРОПУЩЕНО*GRADLE --parallel --continue staticAnalysis jvmTest :androidApp:assembleDebug"
check_skipped "без Xcode пропуск iOS записано" 1
: > "$work/skipped"
export FAKE_XCODE=0
check_gates "ворота з Xcode" 0 "*:androidApp:assembleDebug iosSimulatorArm64Test"
check_skipped "з Xcode пропусків немає" 0
unset @@PREFIX@@_SKIPPED_FILE
export FAKE_SDK=
check_gates "без SDK — код пропуску" 3 "*ПРОПУЩЕНО*"
echo sdk.dir=/sdk > mobile/local.properties
check_gates "SDK з local.properties" 0 "*GRADLE*"
rm mobile/local.properties
export FAKE_SDK=/sdk FAKE_GRADLE=1
check_gates "червоний gradle — код 1" 1 "*GRADLE*"

[ "$failures" -eq 0 ] || exit 1
