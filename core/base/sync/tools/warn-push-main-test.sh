#!/usr/bin/env sh
# Test of tools/warn-push-main.sh with a fake gh, no terminal or network: it warns only about a push to main not by
# the owner, and never stops a push without a terminal. Managed Harness file: do not edit in the project.
# Run: sh tools/warn-push-main-test.sh (TEST_SH=dash — check with another shell).
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
RUN_SH=${TEST_SH:-sh}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM
failures=0

# A copy of the script in an empty folder: the project's own supplement does not affect the test.
mkdir -p "$work/bin" "$work/repo/tools" "$work/repo/docs/engineering/local"
cp "$ROOT/tools/warn-push-main.sh" "$work/repo/tools/"
SCRIPT="$work/repo/tools/warn-push-main.sh"

cat > "$work/bin/gh" <<'GH'
#!/usr/bin/env sh
[ -n "${FAKE_LOGIN:-}" ] || exit 1
echo "$FAKE_LOGIN"
GH
chmod +x "$work/bin/gh"

# $1 — name, $2 — expectation (warn|quiet), $3 — account, $4 — remote address, $5 — remote ref,
# $6 — text that must be in the output (optional)
check() {
  code=0
  output=$(printf 'refs/heads/x 111 %s 222\n' "$5" |
    FAKE_LOGIN="$3" PATH="$work/bin:$PATH" "$RUN_SH" "$SCRIPT" origin "$4" 2>&1) || code=$?
  case $output in *WARNING*) actual=warn ;; *) actual=quiet ;; esac
  case $output in *"${6:-}"*) ;; *) actual="$actual without \"$6\"" ;; esac
  if [ "$actual" = "$2" ] && [ "$code" -eq 0 ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: expected $2 and code 0, got $actual and code $code"
    failures=$((failures + 1))
  fi
}

HTTPS=https://github.com/Owner/Sample.git
SSH="git@""github.com:Owner/Sample.git"
check "owner, main" quiet owner "$HTTPS" refs/heads/main
check "owner, main, ssh" quiet Owner "$SSH" refs/heads/main
check "other account, main" warn someone "$HTTPS" refs/heads/main
check "other account, main, ssh" warn someone "$SSH" refs/heads/main
check "unknown account, main" warn "" "$HTTPS" refs/heads/main
check "unknown account and owner, main" warn "" /srv/sample.git refs/heads/main
check "other account, own branch" quiet someone "$HTTPS" refs/heads/feature
check "branch with main in its name" quiet someone "$HTTPS" refs/heads/feature/main
check "no supplement — generic text" warn someone "$HTTPS" refs/heads/main "CI or a deployment may start"
echo "Deploys production." > "$work/repo/docs/engineering/local/warn-push-main.txt"
check "project text" warn someone "$HTTPS" refs/heads/main "  - Deploys production."

[ "$failures" -eq 0 ] || exit 1
