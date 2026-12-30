#!/usr/bin/env sh
# Попередження перед push у main (docs/engineering/git-workflow.md, G13). Керований файл Harness: у проєкті не правити.
# Викликає git-хук .githooks/pre-push: аргументи — назва й адреса remote, stdin — рядки
# «локальний-ref локальний-sha віддалений-ref віддалений-sha».
#
# Власник репозиторію (акаунт gh = власник в адресі remote) пушить без попередження. Інший чи невідомий акаунт бачить
# попередження: у терміналі — з питанням, без термінала (IDE, агент) — лише текст, push іде далі. Це не заборона.
#
# Що саме запускає push у main цього проєкту (розгортання, міграції, хвилини CI), проєкт пише по рядку в
# docs/engineering/local/warn-push-main.txt; файлу немає — попередження загальне.
set -eu

URL=${2:-}
DETAILS="$(cd "$(dirname "$0")/.." && pwd)/docs/engineering/local/warn-push-main.txt"

pushes_main=false
while read -r _ _ remote_ref _; do
  if [ "$remote_ref" = refs/heads/main ]; then pushes_main=true; fi
done
if [ "$pushes_main" = false ]; then exit 0; fi

# Без питань і з межею часу: хук не має підвішувати push, коли немає входу в gh чи мережі.
gh_login() {
  if command -v timeout >/dev/null 2>&1; then
    GH_PROMPT_DISABLED=1 timeout 10 gh api user --jq .login
  else
    GH_PROMPT_DISABLED=1 gh api user --jq .login
  fi </dev/null 2>/dev/null
}

lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

# Адреса https чи ssh: власник — перша частина шляху після github.com.
owner=$(printf '%s\n' "$URL" | sed -nE 's#^.*github\.com[:/]+([^/]+)/.*$#\1#p')
account=$(gh_login) || account=""
if [ -n "$account" ] && [ "$(lower "$account")" = "$(lower "$owner")" ]; then exit 0; fi

{
  echo
  echo "УВАГА: push у main від акаунта «${account:-невідомий}», а не власника репозиторію (${owner:-невідомий})."
  if [ -f "$DETAILS" ]; then
    sed 's/^/  - /' "$DETAILS"
  else
    echo "  - Може спрацювати CI чи розгортання; зміни одразу отримають усі."
  fi
  echo "  Рішення про push у main ухвалює людина (docs/engineering/git-workflow.md, G5, G12, G13)."
  echo
} >&2

if [ -t 2 ] && (: </dev/tty) 2>/dev/null; then
  printf 'Продовжити push у main? [y/N] ' >&2
  read -r answer </dev/tty || answer=""
  case $answer in
    y | Y | yes | т | Т | так | Так) ;;
    *)
      echo "Push скасовано." >&2
      exit 1
      ;;
  esac
fi
