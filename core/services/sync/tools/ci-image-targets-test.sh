#!/usr/bin/env sh
# Checks tools/ci-image-targets.sh in a temporary root: what a list of changed files selects, an unknown base, Dockerfiles
# the parser must refuse. If the project has docker-bake.hcl, its own Dockerfiles must parse too.
# Managed Harness file: do not edit in the project. What the project's own images depend on is checked in
# tools/ci-image-targets-local-test.sh, if the project needs it.
# Run: sh tools/ci-image-targets-test.sh (@@PREFIX@@_TEST_SH=dash — with another shell).
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT="$ROOT/tools/ci-image-targets.sh"
RUN_SH=${@@PREFIX@@_TEST_SH:-sh}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM
failures=0

expect() {
  name=$1 expected=$2 actual=$3
  if [ "$actual" = "$expected" ]; then
    echo "ok   $name"
  else
    echo "FAIL $name: expected '$expected', got '$actual'"
    failures=$((failures + 1))
  fi
}

expect_fails() {
  name=$1
  shift
  if "$@" >"$work/out" 2>&1; then
    echo "FAIL $name: it had to fail"
    failures=$((failures + 1))
  else
    echo "ok   $name ($(head -1 "$work/out"))"
  fi
}

if [ -f "$ROOT/docker-bake.hcl" ]; then
  expect "every Dockerfile of the project parses" "ok" "$("$RUN_SH" "$SCRIPT" check >/dev/null && echo ok)"
fi

fixture="$work/repo"
mkdir -p "$fixture/app"
cat >"$fixture/docker-bake.hcl" <<'EOF'
group "default" {
  targets = [
    "app",
  ]
}

target "app" {
  context    = "."
  dockerfile = "app/Dockerfile"
}
EOF

write_dockerfile() {
  printf '%s\n' "$@" >"$fixture/app/Dockerfile"
}

fixture_pick() {
  printf '%s\n' "$@" | @@PREFIX@@_CI_ROOT="$fixture" "$RUN_SH" "$SCRIPT" select - | tr '\n' ' ' | sed 's/ $//'
}

write_dockerfile 'FROM alpine AS build' \
  'COPY --chmod=644 ./one.txt lib/ \' \
  '  two.txt /dst/' \
  'COPY conf/*.conf /etc/' \
  'COPY --from=build /out /out' \
  'COPY --from=nginx:1 /etc/nginx /x' \
  'RUN --mount=type=cache,target=/root/.cache echo ok'
expect "continued line and flags" "app" "$(fixture_pick two.txt)"
expect "a folder as a dependency" "app" "$(fixture_pick lib/a/b.txt)"
expect "a wildcard is a prefix" "app" "$(fixture_pick conf/sub/x.yaml)"
expect "--from is not a dependency" "" "$(fixture_pick out/x build/x)"
expect "the Dockerfile itself" "app" "$(fixture_pick app/Dockerfile)"

expect "a file no image copies" "" "$(fixture_pick docs/a.md)"
expect "an unknown base: every image" "app" \
  "$(@@PREFIX@@_CI_ROOT="$fixture" "$RUN_SH" "$SCRIPT" select 0000000000000000000000000000000000000000 2>/dev/null)"

write_dockerfile 'FROM alpine' 'COPY . /src'
expect "COPY . is everything" "app" "$(fixture_pick anything/at/all.txt)"

write_dockerfile 'FROM alpine' 'COPY ["a.txt", "/dst/"]'
expect_fails "JSON form of COPY" env @@PREFIX@@_CI_ROOT="$fixture" "$RUN_SH" "$SCRIPT" check

write_dockerfile 'FROM alpine' 'ARG DIR=src' 'COPY ${DIR}/ /src/'
expect_fails "variable in a path" env @@PREFIX@@_CI_ROOT="$fixture" "$RUN_SH" "$SCRIPT" check

write_dockerfile 'FROM alpine' 'RUN --mount=target=/src,source=src make'
expect_fails "RUN --mount bind" env @@PREFIX@@_CI_ROOT="$fixture" "$RUN_SH" "$SCRIPT" check

write_dockerfile 'FROM alpine' 'ADD https://example.com/a.tgz /a.tgz'
expect_fails "ADD from a URL" env @@PREFIX@@_CI_ROOT="$fixture" "$RUN_SH" "$SCRIPT" check

write_dockerfile 'FROM alpine' 'COPY <<EOF /a.txt' 'hello' 'EOF'
expect_fails "heredoc" env @@PREFIX@@_CI_ROOT="$fixture" "$RUN_SH" "$SCRIPT" check

# Without parsing select fails too: otherwise a Dockerfile it does not understand would silently keep the old image.
expect_fails "select with a Dockerfile it does not understand" \
  sh -c 'echo app/x | @@PREFIX@@_CI_ROOT="$1" "$2" "$3" select -' _ "$fixture" "$RUN_SH" "$SCRIPT"

sed -i 's/context    = "."/context    = "app"/' "$fixture/docker-bake.hcl"
write_dockerfile 'FROM alpine' 'COPY a.txt /a.txt'
expect_fails "context other than the root" env @@PREFIX@@_CI_ROOT="$fixture" "$RUN_SH" "$SCRIPT" check

if [ "$failures" -ne 0 ]; then
  echo "ci-image-targets-test: $failures failures" >&2
  exit 1
fi
echo "ci-image-targets-test: all is well"
