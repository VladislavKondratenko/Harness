#!/usr/bin/env sh
# Managed Harness file: do not edit in the project.
# Tests tools/check-mobile-push.sh and tools/mobile-gates.sh on a temporary repository with fake gradlew, java and
# xcrun.
# Run: sh tools/check-mobile-push-test.sh (@@PREFIX@@_TEST_SH=dash for another shell).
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

# $1: name, $2: expectation (run|quiet), $3: expected code, $4: local sha, $5: remote sha
check() {
  code=0
  output=$(printf 'refs/heads/x %s refs/heads/x %s\n' "$4" "$5" |
    ANDROID_HOME="${FAKE_SDK-/sdk}" PATH="$work/bin:$PATH" "$RUN_SH" "$SCRIPT" 2>&1) || code=$?
  case $output in *GRADLE*) actual=run ;; *) actual=quiet ;; esac
  if [ "$actual" = "$2" ] && [ "$code" -eq "$3" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: expected $2 and code $3, got $actual and code $code"
    failures=$((failures + 1))
  fi
}

check "mobile changed" run 0 "$mobile" "$web"
check "only web changed" quiet 0 "$web" "$base"
check "API contract changed" run 0 "$api" "$other_api"
check "another contract changed" quiet 0 "$other_api" "$mobile"
check "new branch with mobile" run 0 "$mobile" "$ZERO"
check "new branch without mobile" quiet 0 "$web" "$ZERO"
check "branch deletion" quiet 0 "$ZERO" "$mobile"
export FAKE_GRADLE=1
check "red check stops the push" run 1 "$mobile" "$web"
export FAKE_GRADLE=0 FAKE_SDK=
check "no Android SDK" quiet 0 "$mobile" "$web"
export FAKE_SDK=/sdk FAKE_JAVA=1
check "no Java" quiet 0 "$mobile" "$web"

export FAKE_JAVA=0

# $1: name, $2: expected code, $3: case pattern for the output of tools/mobile-gates.sh
check_gates() {
  code=0
  output=$(ANDROID_HOME="${FAKE_SDK-/sdk}" PATH="$work/bin:$PATH" "$RUN_SH" "$GATES" 2>&1) || code=$?
  # shellcheck disable=SC2254 # the pattern is deliberately unquoted
  case $output in $3) matched=true ;; *) matched=false ;; esac
  if [ "$matched" = true ] && [ "$code" -eq "$2" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: expected code $2, got $code and output: $output"
    failures=$((failures + 1))
  fi
}

# $1: name, $2: how many lines the skip file must have
check_skipped() {
  count=$(wc -l < "$@@PREFIX@@_SKIPPED_FILE" | tr -d ' ')
  if [ "$count" = "$2" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: expected $2 lines, got $count"
    failures=$((failures + 1))
  fi
}

export @@PREFIX@@_SKIPPED_FILE="$work/skipped"
: > "$work/skipped"
check_gates "gates without Xcode" 0 \
  "*iOS tests SKIPPED*GRADLE --parallel --continue staticAnalysis jvmTest :androidApp:assembleDebug"
check_skipped "without Xcode the iOS skip is recorded" 1
: > "$work/skipped"
export FAKE_XCODE=0
check_gates "gates with Xcode" 0 "*:androidApp:assembleDebug iosSimulatorArm64Test"
check_skipped "with Xcode nothing is skipped" 0
unset @@PREFIX@@_SKIPPED_FILE
export FAKE_SDK=
check_gates "no SDK: skip code" 3 "*SKIPPED*"
echo sdk.dir=/sdk > mobile/local.properties
check_gates "SDK from local.properties" 0 "*GRADLE*"
rm mobile/local.properties
export FAKE_SDK=/sdk FAKE_GRADLE=1
check_gates "red gradle: code 1" 1 "*GRADLE*"

[ "$failures" -eq 0 ] || exit 1
