#!/usr/bin/env sh
# Керований файл Harness: у проєкті не правити.
# Перевірки мобільного перед push: якщо коміти, які пушать, змінюють mobile/ або контракт API, з якого
# мобільний генерує типи (MR6), запускає tools/mobile-gates.sh.
# Червона перевірка зупиняє push. Викликає git-хук .githooks/pre-push: stdin — рядки
# «локальний-ref локальний-sha віддалений-ref віддалений-sha».
#
# Немає Java чи Android SDK (бекенд- або веб-розробник) — лише повідомлення, push іде далі: мобільний перевірить CI.
# Пропустити навмисно: git push --no-verify.
set -eu

ROOT=$(git rev-parse --show-toplevel)
ZERO=0000000000000000000000000000000000000000

changes_mobile() {
  local_sha=$1
  remote_sha=$2
  # Нова гілка чи невідомий віддалений коміт: порівнюємо з місцем, де гілка відійшла від @@branch@@.
  if [ "$remote_sha" = "$ZERO" ] || ! git cat-file -e "$remote_sha^{commit}" 2>/dev/null; then
    remote_sha=$(git merge-base origin/@@branch@@ "$local_sha" 2>/dev/null) || return 0
  fi
  ! git diff --quiet "$remote_sha" "$local_sha" -- "$ROOT/mobile" "$ROOT/openapi/@@prefix@@-api.json"
}

needed=false
while read -r _ local_sha _ remote_sha; do
  # Порожній рядок — пушити нічого; нулі — видалення гілки.
  if [ -z "$local_sha" ] || [ "$local_sha" = "$ZERO" ]; then continue; fi
  if changes_mobile "$local_sha" "$remote_sha"; then needed=true; fi
done
if [ "$needed" = false ]; then exit 0; fi

echo "Мобільний змінено — перевіряю перед push." >&2
code=0
sh "$(dirname "$0")/mobile-gates.sh" --quiet >&2 || code=$?
case $code in
  0) ;;
  3) echo "Push іде далі: мобільний перевірить CI." >&2 ;;
  *)
    echo "Push зупинено: перевірки мобільного червоні, причина вище." >&2
    exit 1
    ;;
esac
