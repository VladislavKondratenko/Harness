#!/usr/bin/env sh
# Rust gates (docs/engineering/code-style-rust.md): format, clippy, tests and, where present, cargo deny and the
# query snapshot. Harness seed: from here on the file belongs to the project. Tests need a queue or another database —
# add it next to PostgreSQL.
#
#   sh tools/rust-gates.sh                      — all crates git sees (by Cargo.lock)
#   sh tools/rust-gates.sh src/Services/Orders  — only the named folders
#
# Rust is not needed on the computer: cargo runs in the official image, and downloads and builds stay in the volume
# @@prefix@@-rust-cargo, so the first run is long and later ones short. Only Docker is needed.
# @@PREFIX@@_RUST_JOBS — how many processes build at once, 3 by default.
# Exit 0 — everything run is green or there is no Rust; 1 — something is red; 3 — skipped: no Docker or the database
# did not start. Only cargo deny or the query snapshot skipped — code 0, and a line about it also goes to the file
# @@PREFIX@@_SKIPPED_FILE (the convention is in tools/gates.sh).
set -u

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT" || exit 3
# Docker on Windows expects a drive path, and Git Bash would rewrite paths inside the container.
HOST_ROOT=$(pwd -W 2>/dev/null || pwd)
export MSYS_NO_PATHCONV=1

if [ "$#" -gt 0 ]; then
  crates=$*
else
  crates=$(git ls-files --cached --others --exclude-standard -- 'Cargo.lock' '*/Cargo.lock' |
    while IFS= read -r file; do dirname "$file"; done | LC_ALL=C sort -u)
fi
if [ -z "$crates" ]; then
  echo "No Cargo.lock anywhere — Rust gates do not apply."
  exit 0
fi
for crate in $crates; do
  if [ ! -f "$crate/Cargo.toml" ]; then
    echo "rust-gates: no Cargo.toml in $crate." >&2
    exit 1
  fi
done
if ! docker info >/dev/null 2>&1; then
  echo "rust-gates: Docker does not respond, and cargo runs only in a container." >&2
  exit 3
fi

NAME=@@prefix@@-tmp-rust-gates-$$
JOBS=${@@PREFIX@@_RUST_JOBS:-3}

cleanup() {
  docker rm -f -v "$NAME-cargo" "$NAME-pg" >/dev/null 2>&1
  docker network rm "$NAME" >/dev/null 2>&1
}
trap cleanup EXIT
trap 'exit 130' INT TERM

docker network create "$NAME" >/dev/null || exit 3

# PostgreSQL is our own, temporary, with no published ports; the password lives as long as it does.
database_url=
# shellcheck disable=SC2086 # the folder list is split on spaces on purpose
if (for crate in $crates; do cat "$crate/Cargo.toml"; done) | grep -q '^sqlx'; then
  password=$(od -An -N12 -tx1 /dev/urandom | tr -d ' \n')
  docker run -d --name "$NAME-pg" --network "$NAME" -e "POSTGRES_PASSWORD=$password" postgres:17-alpine \
    -c fsync=off >/dev/null || exit 3
  attempts=0
  # -h: on first start the temporary server listens only on a socket; without an address the check is green too early.
  until docker exec "$NAME-pg" pg_isready -q -h 127.0.0.1 -U postgres; do
    attempts=$((attempts + 1))
    if [ "$attempts" -ge 60 ]; then
      echo "rust-gates: PostgreSQL did not start within a minute." >&2
      exit 3
    fi
    sleep 1
  done
  database_url=postgres://postgres:$password@$NAME-pg/postgres
fi

# Runs in the container, in one crate's folder.
# Exit: 0 — green, 1 — red, 4 — green but something was skipped.
# shellcheck disable=SC2016 # variables are expanded by the container shell
STEPS='
failed=0
skipped=0
step() {
  title=$1
  shift
  if "$@"; then echo "[$CRATE] $title OK"; else echo "[$CRATE] $title FAIL"; failed=1; fi
}
export PATH="$CARGO_HOME/bin:$PATH"
rustup component add rustfmt clippy >/dev/null 2>&1 || { echo "[$CRATE] could not add rustfmt and clippy"; exit 1; }
step "fmt" cargo fmt --all --check
step "clippy" cargo clippy --locked --all-targets --no-deps
step "test" cargo test --locked
if [ -f deny.toml ]; then
  if command -v cargo-deny >/dev/null; then step "deny" cargo deny check licenses sources
  else echo "[$CRATE] deny SKIPPED: no cargo-deny in the volume"; skipped=1; fi
fi
if [ -d .sqlx ]; then
  if command -v cargo-sqlx >/dev/null; then
    step "sqlx" sh -c "cargo sqlx migrate run && SQLX_OFFLINE=false cargo sqlx prepare --check"
  else echo "[$CRATE] query snapshot SKIPPED: no sqlx-cli in the volume"; skipped=1; fi
fi
[ "$failed" = 0 ] || exit 1
[ "$skipped" = 0 ] || exit 4
'

failed=0
for crate in $crates; do
  version=$(sed -n 's/^channel *= *"\([0-9.]*\)".*/\1/p' "$crate/rust-toolchain.toml" 2>/dev/null)
  if [ -z "$version" ]; then
    echo "[$crate] no rust-toolchain.toml with a Rust version"
    failed=1
    continue
  fi
  # SQLX_OFFLINE: the build checks queries against the .sqlx snapshot, and the database is for tests.
  docker run --rm --name "$NAME-cargo" --network "$NAME" --cpus "$JOBS" \
    -v "@@prefix@@-rust-cargo:/cargo" -v "$HOST_ROOT:/repo" -w "/repo/$crate" \
    -e CARGO_HOME=/cargo/home -e "CARGO_TARGET_DIR=/cargo/target/$crate" -e "CARGO_BUILD_JOBS=$JOBS" \
    -e "DATABASE_URL=$database_url" -e SQLX_OFFLINE=true -e "CRATE=$crate" \
    "rust:$version-bookworm" sh -c "$STEPS"
  case $? in
    0) ;;
    4) echo "$crate — cargo deny or query snapshot: tool missing" >>"${@@PREFIX@@_SKIPPED_FILE:-/dev/null}" ;;
    *) failed=1 ;;
  esac
done
exit "$failed"
