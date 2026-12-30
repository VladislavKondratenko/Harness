#!/usr/bin/env sh
# Перевірка tools/warn-push-main.sh з підставним gh, без термінала й мережі: попереджає лише про push у main не від
# власника і без термінала ніколи не зупиняє push. Керований файл Harness: у проєкті не правити.
# Запуск: sh tools/warn-push-main-test.sh (TEST_SH=dash — перевірити іншим shell).
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
RUN_SH=${TEST_SH:-sh}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM
failures=0

# Копія скрипта в порожній теці: доповнення самого проєкту на перевірку не впливає.
mkdir -p "$work/bin" "$work/repo/tools" "$work/repo/docs/engineering/local"
cp "$ROOT/tools/warn-push-main.sh" "$work/repo/tools/"
SCRIPT="$work/repo/tools/warn-push-main.sh"

cat > "$work/bin/gh" <<'GH'
#!/usr/bin/env sh
[ -n "${FAKE_LOGIN:-}" ] || exit 1
echo "$FAKE_LOGIN"
GH
chmod +x "$work/bin/gh"

# $1 — назва, $2 — очікування (warn|quiet), $3 — акаунт, $4 — адреса remote, $5 — віддалений ref,
# $6 — текст, який має бути у виводі (необов'язково)
check() {
  code=0
  output=$(printf 'refs/heads/x 111 %s 222\n' "$5" |
    FAKE_LOGIN="$3" PATH="$work/bin:$PATH" "$RUN_SH" "$SCRIPT" origin "$4" 2>&1) || code=$?
  case $output in *УВАГА*) actual=warn ;; *) actual=quiet ;; esac
  case $output in *"${6:-}"*) ;; *) actual="$actual без «$6»" ;; esac
  if [ "$actual" = "$2" ] && [ "$code" -eq 0 ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: очікувалось $2 і код 0, отримано $actual і код $code"
    failures=$((failures + 1))
  fi
}

HTTPS=https://github.com/Owner/Sample.git
SSH="git@""github.com:Owner/Sample.git"
check "власник, main" quiet owner "$HTTPS" refs/heads/main
check "власник, main, ssh" quiet Owner "$SSH" refs/heads/main
check "інший акаунт, main" warn someone "$HTTPS" refs/heads/main
check "інший акаунт, main, ssh" warn someone "$SSH" refs/heads/main
check "невідомий акаунт, main" warn "" "$HTTPS" refs/heads/main
check "невідомі акаунт і власник, main" warn "" /srv/sample.git refs/heads/main
check "інший акаунт, своя гілка" quiet someone "$HTTPS" refs/heads/feature
check "гілка з main у назві" quiet someone "$HTTPS" refs/heads/feature/main
check "без доповнення — загальний текст" warn someone "$HTTPS" refs/heads/main "Може спрацювати CI"
echo "Розгорне продакшен." > "$work/repo/docs/engineering/local/warn-push-main.txt"
check "текст проєкту" warn someone "$HTTPS" refs/heads/main "  - Розгорне продакшен."

[ "$failures" -eq 0 ] || exit 1
