#!/usr/bin/env sh
# Ворота Rust (docs/engineering/code-style-rust.md): формат, clippy, тести, а де є — cargo deny і знімок запитів.
# Заготовка Harness: далі файл належить проєктові. Тестам потрібна черга чи інша база — додай поруч із PostgreSQL.
#
#   sh tools/rust-gates.sh                      — усі crate, які бачить git (за Cargo.lock)
#   sh tools/rust-gates.sh src/Services/Orders  — лише названі теки
#
# Rust на комп'ютері не потрібен: cargo працює в офіційному образі, а завантажене й зібране лежить у томі
# @@prefix@@-rust-cargo, тож перший запуск довгий, наступні — короткі. Потрібен лише Docker.
# @@PREFIX@@_RUST_JOBS — скільки процесів збирають водночас, типово 3.
# Вихід 0 — усе запущене зелене або Rust немає; 1 — є червоне; 3 — пропущено: немає Docker або база не піднялася.
# Пропущено лише cargo deny чи знімок запитів — код 0, а рядок про це йде ще й у файл @@PREFIX@@_SKIPPED_FILE
# (домовленість — у tools/gates.sh).
set -u

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT" || exit 3
# Docker на Windows чекає шляху диска, а Git Bash переписав би шляхи всередині контейнера.
HOST_ROOT=$(pwd -W 2>/dev/null || pwd)
export MSYS_NO_PATHCONV=1

if [ "$#" -gt 0 ]; then
  crates=$*
else
  crates=$(git ls-files --cached --others --exclude-standard -- 'Cargo.lock' '*/Cargo.lock' |
    while IFS= read -r file; do dirname "$file"; done | LC_ALL=C sort -u)
fi
if [ -z "$crates" ]; then
  echo "Cargo.lock ніде немає — ворота Rust не застосовні."
  exit 0
fi
for crate in $crates; do
  if [ ! -f "$crate/Cargo.toml" ]; then
    echo "rust-gates: у $crate немає Cargo.toml." >&2
    exit 1
  fi
done
if ! docker info >/dev/null 2>&1; then
  echo "rust-gates: Docker не відповідає, а cargo працює лише в контейнері." >&2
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

# PostgreSQL — своя, тимчасова, без портів назовні; пароль живе стільки, скільки вона.
database_url=
# shellcheck disable=SC2086 # перелік тек ділиться пробілами навмисно
if (for crate in $crates; do cat "$crate/Cargo.toml"; done) | grep -q '^sqlx'; then
  password=$(od -An -N12 -tx1 /dev/urandom | tr -d ' \n')
  docker run -d --name "$NAME-pg" --network "$NAME" -e "POSTGRES_PASSWORD=$password" postgres:17-alpine \
    -c fsync=off >/dev/null || exit 3
  attempts=0
  # -h: під час першого запуску тимчасовий сервер слухає лише сокет, і без адреси перевірка зелена зарано.
  until docker exec "$NAME-pg" pg_isready -q -h 127.0.0.1 -U postgres; do
    attempts=$((attempts + 1))
    if [ "$attempts" -ge 60 ]; then
      echo "rust-gates: PostgreSQL не піднялася за хвилину." >&2
      exit 3
    fi
    sleep 1
  done
  database_url=postgres://postgres:$password@$NAME-pg/postgres
fi

# Виконується в контейнері, у теці одного crate.
# Вихід: 0 — зелено, 1 — червоно, 4 — зелено, але щось пропущено.
# shellcheck disable=SC2016 # змінні розкриває shell контейнера
STEPS='
failed=0
skipped=0
step() {
  title=$1
  shift
  if "$@"; then echo "[$CRATE] $title OK"; else echo "[$CRATE] $title FAIL"; failed=1; fi
}
export PATH="$CARGO_HOME/bin:$PATH"
rustup component add rustfmt clippy >/dev/null 2>&1 || { echo "[$CRATE] не вдалося додати rustfmt і clippy"; exit 1; }
step "fmt" cargo fmt --all --check
step "clippy" cargo clippy --locked --all-targets --no-deps
step "test" cargo test --locked
if [ -f deny.toml ]; then
  if command -v cargo-deny >/dev/null; then step "deny" cargo deny check licenses sources
  else echo "[$CRATE] deny ПРОПУЩЕНО: у томі немає cargo-deny"; skipped=1; fi
fi
if [ -d .sqlx ]; then
  if command -v cargo-sqlx >/dev/null; then
    step "sqlx" sh -c "cargo sqlx migrate run && SQLX_OFFLINE=false cargo sqlx prepare --check"
  else echo "[$CRATE] знімок запитів ПРОПУЩЕНО: у томі немає sqlx-cli"; skipped=1; fi
fi
[ "$failed" = 0 ] || exit 1
[ "$skipped" = 0 ] || exit 4
'

failed=0
for crate in $crates; do
  version=$(sed -n 's/^channel *= *"\([0-9.]*\)".*/\1/p' "$crate/rust-toolchain.toml" 2>/dev/null)
  if [ -z "$version" ]; then
    echo "[$crate] немає rust-toolchain.toml із версією Rust"
    failed=1
    continue
  fi
  # SQLX_OFFLINE: збірка звіряє запити зі знімком .sqlx, а база потрібна тестам.
  docker run --rm --name "$NAME-cargo" --network "$NAME" --cpus "$JOBS" \
    -v "@@prefix@@-rust-cargo:/cargo" -v "$HOST_ROOT:/repo" -w "/repo/$crate" \
    -e CARGO_HOME=/cargo/home -e "CARGO_TARGET_DIR=/cargo/target/$crate" -e "CARGO_BUILD_JOBS=$JOBS" \
    -e "DATABASE_URL=$database_url" -e SQLX_OFFLINE=true -e "CRATE=$crate" \
    "rust:$version-bookworm" sh -c "$STEPS"
  case $? in
    0) ;;
    4) echo "$crate — cargo deny чи знімок запитів: немає інструмента" >>"${@@PREFIX@@_SKIPPED_FILE:-/dev/null}" ;;
    *) failed=1 ;;
  esac
done
exit "$failed"
