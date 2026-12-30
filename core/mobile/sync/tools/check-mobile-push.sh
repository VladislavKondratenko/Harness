#!/usr/bin/env sh
# Managed Harness file: do not edit in the project.
# Mobile checks before push: if the pushed commits change mobile/ or the API contract from which mobile generates
# types (MR6), runs tools/mobile-gates.sh.
# A red check stops the push. Called by the git hook .githooks/pre-push: stdin is lines
# "local-ref local-sha remote-ref remote-sha".
#
# No Java or Android SDK (backend or web developer): only a message, the push goes on: CI will check mobile.
# Skip deliberately: git push --no-verify.
set -eu

ROOT=$(git rev-parse --show-toplevel)
ZERO=0000000000000000000000000000000000000000

changes_mobile() {
  local_sha=$1
  remote_sha=$2
  # New branch or unknown remote commit: compare with where the branch left @@branch@@.
  if [ "$remote_sha" = "$ZERO" ] || ! git cat-file -e "$remote_sha^{commit}" 2>/dev/null; then
    remote_sha=$(git merge-base origin/@@branch@@ "$local_sha" 2>/dev/null) || return 0
  fi
  ! git diff --quiet "$remote_sha" "$local_sha" -- "$ROOT/mobile" "$ROOT/openapi/@@prefix@@-api.json"
}

needed=false
while read -r _ local_sha _ remote_sha; do
  # Empty line: nothing to push; zeros: branch deletion.
  if [ -z "$local_sha" ] || [ "$local_sha" = "$ZERO" ]; then continue; fi
  if changes_mobile "$local_sha" "$remote_sha"; then needed=true; fi
done
if [ "$needed" = false ]; then exit 0; fi

echo "Mobile changed: checking before push." >&2
code=0
sh "$(dirname "$0")/mobile-gates.sh" --quiet >&2 || code=$?
case $code in
  0) ;;
  3) echo "Push goes on: CI will check mobile." >&2 ;;
  *)
    echo "Push stopped: mobile checks are red, the reason is above." >&2
    exit 1
    ;;
esac
