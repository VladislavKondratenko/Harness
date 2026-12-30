#!/usr/bin/env sh
# Керований файл Harness: у проєкті не правити.
# Мобільні ворота: стиль, тести й збірка з каталогу mobile/. Їх викликають ворота проєкту і
# tools/check-mobile-push.sh, тож список задач і перевірка середовища — лише тут.
#
#   sh tools/mobile-gates.sh            — запускати з кореня репозиторію
#   sh tools/mobile-gates.sh --quiet    — аргументи передаються в gradlew
#
# Вихід 0 — зелено, 1 — червоно, 3 — пропущено: немає Java чи Android SDK.
# Пропущено лише тести iOS — код той самий, а рядок про це йде ще й у файл @@PREFIX@@_SKIPPED_FILE (домовленість — у
# tools/gates.sh).
set -eu

ROOT=$(git rev-parse --show-toplevel)

if ! java -version >/dev/null 2>&1 || { [ -z "${ANDROID_HOME:-}" ] && [ ! -f "$ROOT/mobile/local.properties" ]; }; then
  echo "Мобільні перевірки ПРОПУЩЕНО: тут немає Java чи Android SDK (ANDROID_HOME або mobile/local.properties)." >&2
  exit 3
fi

tasks="staticAnalysis jvmTest :androidApp:assembleDebug"
# Симулятор iOS є лише на Mac з Xcode.
if xcrun --find simctl >/dev/null 2>&1; then
  tasks="$tasks iosSimulatorArm64Test"
else
  echo "Тести iOS ПРОПУЩЕНО: потрібен Mac із Xcode."
  echo "тести iOS: потрібен Mac із Xcode" >>"${@@PREFIX@@_SKIPPED_FILE:-/dev/null}"
fi

echo "Мобільні перевірки: $tasks"
cd "$ROOT/mobile"
# shellcheck disable=SC2086 # список задач ділиться пробілами навмисно
./gradlew --parallel --continue "$@" $tasks || exit 1
