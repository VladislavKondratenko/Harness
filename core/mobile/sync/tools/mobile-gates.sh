#!/usr/bin/env sh
# Managed Harness file: do not edit in the project.
# Mobile gates: style, tests and build from the mobile/ directory. The project gates and tools/check-mobile-push.sh
# call them, so the task list and the environment check are only here.
#
#   sh tools/mobile-gates.sh            : run from the repository root
#   sh tools/mobile-gates.sh --quiet    : arguments are passed to gradlew
#
# Exit 0: green, 1: red, 3: skipped: no Java or Android SDK.
# Only iOS tests skipped: the same code, and a line about it also goes to the @@PREFIX@@_SKIPPED_FILE file (the
# convention is in tools/gates.sh).
set -eu

ROOT=$(git rev-parse --show-toplevel)

if ! java -version >/dev/null 2>&1 || { [ -z "${ANDROID_HOME:-}" ] && [ ! -f "$ROOT/mobile/local.properties" ]; }; then
  echo "Mobile checks SKIPPED: no Java or Android SDK here (ANDROID_HOME or mobile/local.properties)." >&2
  exit 3
fi

tasks="staticAnalysis jvmTest :androidApp:assembleDebug"
# The iOS simulator exists only on a Mac with Xcode.
if xcrun --find simctl >/dev/null 2>&1; then
  tasks="$tasks iosSimulatorArm64Test"
else
  echo "iOS tests SKIPPED: a Mac with Xcode is required."
  echo "iOS tests: a Mac with Xcode is required" >>"${@@PREFIX@@_SKIPPED_FILE:-/dev/null}"
fi

echo "Mobile checks: $tasks"
cd "$ROOT/mobile"
# shellcheck disable=SC2086 # the task list is deliberately split on spaces
./gradlew --parallel --continue "$@" $tasks || exit 1
