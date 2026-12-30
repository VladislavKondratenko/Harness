#!/usr/bin/env sh
# Warning before a push to main (docs/engineering/git-workflow.md, G13). Managed Harness file: do not edit in project.
# Called by the git hook .githooks/pre-push: arguments — remote name and address, stdin — lines
# "local-ref local-sha remote-ref remote-sha".
#
# The repository owner (gh account = owner in the remote address) pushes without a warning. Another or unknown account
# sees a warning: in a terminal with a question, without one (IDE, agent) just text, the push goes on. Not a ban.
#
# What exactly a push to main starts in this project (deployment, migrations, CI minutes), the project writes line by
# line in docs/engineering/local/warn-push-main.txt; no file — the warning is generic.
set -eu

URL=${2:-}
DETAILS="$(cd "$(dirname "$0")/.." && pwd)/docs/engineering/local/warn-push-main.txt"

pushes_main=false
while read -r _ _ remote_ref _; do
  if [ "$remote_ref" = refs/heads/main ]; then pushes_main=true; fi
done
if [ "$pushes_main" = false ]; then exit 0; fi

# No prompts and with a time limit: the hook must not hang the push when there is no gh login or network.
gh_login() {
  if command -v timeout >/dev/null 2>&1; then
    GH_PROMPT_DISABLED=1 timeout 10 gh api user --jq .login
  else
    GH_PROMPT_DISABLED=1 gh api user --jq .login
  fi </dev/null 2>/dev/null
}

lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

# https or ssh address: the owner is the first part of the path after github.com.
owner=$(printf '%s\n' "$URL" | sed -nE 's#^.*github\.com[:/]+([^/]+)/.*$#\1#p')
account=$(gh_login) || account=""
if [ -n "$account" ] && [ "$(lower "$account")" = "$(lower "$owner")" ]; then exit 0; fi

{
  echo
  echo "WARNING: push to main by account \"${account:-unknown}\", not the repository owner (${owner:-unknown})."
  if [ -f "$DETAILS" ]; then
    sed 's/^/  - /' "$DETAILS"
  else
    echo "  - CI or a deployment may start; everyone gets the changes at once."
  fi
  echo "  The user decides about a push to main (docs/engineering/git-workflow.md, G5, G12, G13)."
  echo
} >&2

if [ -t 2 ] && (: </dev/tty) 2>/dev/null; then
  printf 'Continue the push to main? [y/N] ' >&2
  read -r answer </dev/tty || answer=""
  case $answer in
    y | Y | yes | т | Т | так | Так) ;;
    *)
      echo "Push canceled." >&2
      exit 1
      ;;
  esac
fi
