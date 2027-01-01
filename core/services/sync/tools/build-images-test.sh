#!/usr/bin/env sh
# Checks tools/build-images.sh with stand-in docker, dotnet and npm, in a small repository of its own: what is built again
# after which change, that the packing takes the files compiled on this computer, and that a failed build leaves no label.
# Managed Harness file: do not edit in the project. Run: sh tools/build-images-test.sh
set -eu

cd "$(dirname "$0")/.."

work=$(mktemp -d)
trap 'rm -rf "${work:?}"' EXIT INT TERM
failures=0
repo="$work/repo"
mkdir -p "$repo/tools" "$work/bin" "$work/home"
cp tools/build-images.sh tools/ci-image-targets.sh "$repo/tools/"

write() {
  mkdir -p "$(dirname "$repo/$1")"
  printf '%b' "$2" > "$repo/$1"
}

target() {
  printf 'target "%s" {\n  inherits   = ["_common"]\n  dockerfile = "%s"\n}\n' "$1" "$2"
}

{
  printf 'variable "REGISTRY" {\n  default = "registry.example.test/shop"\n}\n'
  printf 'group "default" {\n  targets = ["alpha", "beta", "voice", "web", "admin-web", "migrate"]\n}\n'
  printf 'target "_common" {\n  context = "."\n}\n'
  target alpha src/Services/Shop.Alpha/Dockerfile
  target beta src/Services/Shop.Beta/Dockerfile
  target voice src/Services/Shop.Voice/Dockerfile
  target web web/Dockerfile
  target admin-web web/Dockerfile.admin
  target migrate docker/migrate/Dockerfile
} > "$repo/docker-bake.hcl"
write .dockerignore 'docs/\n'
write Directory.Build.props '<Project />\n'
write src/Shared/Common/Common.cs 'common\n'
for name in Alpha Beta; do
  write "src/Services/Shop.$name/Shop.$name.csproj" '<Project />\n'
  write "src/Services/Shop.$name/Program.cs" 'program\n'
  write "src/Services/Shop.$name/Data/Migrations/One.cs" 'one\n'
  write "src/Services/Shop.$name/Dockerfile" \
    "FROM sdk AS build\nCOPY src/Shared/Common/ src/Shared/Common/\nCOPY src/Services/Shop.$name/ src/Services/Shop.$name/\nFROM aspnet\nCOPY --from=build /app .\n"
done
write src/Services/Shop.Voice/main.rs 'voice\n'
write src/Services/Shop.Voice/Dockerfile 'FROM rust AS build\nCOPY src/Services/Shop.Voice/ ./\nFROM debian\n'
write web/package.json '{}\n'
write web/package-lock.json '{}\n'
write web/Dockerfile 'FROM node AS build\nCOPY web/ ./\nFROM nginx\nCOPY --from=build /repo/web/dist /html\n'
write web/Dockerfile.admin \
  'FROM node AS build\nCOPY web/ ./\nFROM nginx\nCOPY --from=build /repo/web/dist-admin /html\n'
write docker/migrate/migrate.sh 'migrate\n'
write docker/migrate/Dockerfile \
  'FROM sdk AS build\nCOPY src/ src/\nRUN build-bundles\nFROM aspnet\nCOPY docker/migrate/migrate.sh /x\n'
cat > "$repo/tools/build-images.local.sh" <<'SETTINGS'
SITES="web build dist
admin-web build:admin dist-admin"
SITE_VARIABLES="SHOP_MAP_KEY"
DOTNET_PROPERTIES="-p:OpenApiGenerateDocuments=false"
MIGRATIONS="alpha src/Services/Shop.Alpha src/Services/Shop.Alpha
beta src/Services/Shop.Beta src/Services/Shop.Beta"
SETTINGS
write docs/note.md 'note\n'
write .gitignore 'bin/\nobj/\n'
git -C "$repo" init -q
git -C "$repo" config core.autocrlf false
git -C "$repo" add -A
git -C "$repo" -c user.name=test -c user.email=test@example.test commit -qm first

# Stand-in docker keeps the label of every image it packs; a packed service must already have its compiled files.
cat > "$work/bin/docker" <<'DOCKER'
#!/usr/bin/env sh
case "$1 $2" in
  "image inspect")
    for image; do :; done
    name=${image##*/@@prefix@@-}
    [ -f "$FAKE_IMAGES/$name" ] || exit 1
    cat "$FAKE_IMAGES/$name"
    ;;
  "buildx bake")
    echo "docker $*" >> "$FAKE_LOG"
    [ -z "${FAKE_BAKE_FAILS:-}" ] || exit 1
    for argument; do
      case "$argument" in
        *.labels.@@prefix@@.image.key=*) printf '%s' "${argument#*=}" > "$FAKE_IMAGES/${argument%%.*}:$TAG" ;;
      esac
    done
    ;;
esac
DOCKER
cat > "$work/bin/dotnet" <<'DOTNET'
#!/usr/bin/env sh
echo "dotnet $*" >> "$FAKE_LOG"
[ -z "${FAKE_DOTNET_FAILS:-}" ] || exit 1
case "$1" in
  publish)
    sed -n 's/.*Path="\([^"]*\)".*/\1/p' "$2" | while IFS= read -r project; do
      echo "service $project" >> "$FAKE_LOG"
      out="$(dirname "$project")/bin/Release/net10.0/publish"
      mkdir -p "$out"
      cat "$(dirname "$project")/Program.cs" > "$out/service.dll"
    done
    ;;
  ef)
    while [ "$1" != --output ]; do shift; done
    echo bundle > "$2"
    ;;
esac
DOTNET
cat > "$work/bin/npm" <<'NPM'
#!/usr/bin/env sh
echo "npm $*" >> "$FAKE_LOG"
case "$1" in
  ci) mkdir -p node_modules ;;
  run)
    out=dist
    [ "$2" = build ] || out=dist-admin
    mkdir -p "$out"
    echo page > "$out/index.html"
    ;;
esac
NPM
chmod +x "$work/bin/docker" "$work/bin/dotnet" "$work/bin/npm"
mkdir "$work/images"

run() {
  : > "$work/log"
  code=0
  (
    cd "$repo"
    HOME="$work/home" PATH="$work/bin:$PATH" FAKE_LOG="$work/log" FAKE_IMAGES="$work/images" TAG=stand \
      sh tools/build-images.sh "$@"
  ) > "$work/out" 2>&1 || code=$?
}

check() {
  name=$1
  shift
  if "$@"; then
    echo "ok   $name"
  else
    echo "FAIL $name (code $code)"
    sed 's/^/     /' "$work/out" "$work/log"
    failures=$((failures + 1))
  fi
}

succeeded() { [ "$code" -eq 0 ]; }
refused() { [ "$code" -ne 0 ]; }
called() { grep -q -- "$1" "$work/log"; }
not_called() { ! grep -q -- "$1" "$work/log"; }
planned() { [ "$(tr '\n' ' ' < "$work/out")" = "$1" ]; }

run --plan
check "no images yet: everything is planned" planned "alpha beta voice web admin-web migrate "
check "the plan builds nothing" not_called .

run
check "build: success" succeeded
check "build: one publish for both services" sh -c '[ "$(grep -c "^dotnet publish" "$1")" -eq 1 ]' - "$work/log"
check "build: the compiled files replace the stage of the release Dockerfile" called 'alpha\.contexts\.build=.*ready/alpha'
check "build: Docker may read only the folder of the compiled files" called '\-\-allow=fs\.read=[^ ]*/ready '
check "build: Docker builds Rust itself" not_called 'voice\.contexts'
check "build: the extra properties reach the compiler" called 'dotnet publish.*OpenApiGenerateDocuments=false'
check "build: every site from its own folder" test -f "$work/home/.@@prefix@@-stand/build/ready/admin-web/repo/web/dist-admin/index.html"
check "build: a bundle for every library" sh -c '[ "$(grep -c "^dotnet ef" "$1")" -eq 2 ]' - "$work/log"
check "build: the worktree stays clean" sh -c '[ -z "$(git -C "$1" status --porcelain)" ]' - "$repo"

run --changed
check "nothing changed: success" succeeded
check "nothing changed: nothing is built" not_called .

echo changed >> "$repo/docs/note.md"
run --plan
check "a document concerns no image" planned ""

echo changed >> "$repo/src/Services/Shop.Alpha/Program.cs"
run --changed
check "an uncommitted change of one service: only it is compiled" sh -c '[ "$(grep "^service" "$1")" = "service src/Services/Shop.Alpha/Shop.Alpha.csproj" ]' - "$work/log"
check "the image gets the new code" grep -q changed "$work/home/.@@prefix@@-stand/build/ready/alpha/app/service.dll"
check "no migration changed: no bundle" not_called 'dotnet ef'
run --plan
check "after the build nothing is left" planned ""

echo changed >> "$repo/src/Shared/Common/Common.cs"
run --plan
check "a shared library concerns every service that copies it" planned "alpha beta "

echo two > "$repo/src/Services/Shop.Beta/Data/Migrations/Two.cs"
run --changed
check "a new migration: only its own bundle" sh -c '[ "$(grep -c "^dotnet ef" "$1")" -eq 1 ] && grep -q "ef migrations bundle --project src/Services/Shop.Beta " "$1"' - "$work/log"

echo changed >> "$repo/web/index.html"
run --changed
check "the site: packages are not installed again" sh -c 'grep -q "^npm run build --silent" "$1" && grep -q "^npm run build:admin" "$1" && ! grep -q "^npm ci" "$1"' - "$work/log"
echo '{ }' > "$repo/web/package-lock.json"
run --changed
check "the site: a new lock file installs packages" called '^npm ci'
SHOP_MAP_KEY=invented-key
export SHOP_MAP_KEY
run --plan
check "the site: another key of maps" planned "web admin-web "
run --changed
check "the key of maps is not printed" sh -c '! grep -q invented-key "$1" "$2"' - "$work/out" "$work/log"

echo again >> "$repo/src/Services/Shop.Alpha/Program.cs"
FAKE_DOTNET_FAILS=1
export FAKE_DOTNET_FAILS
run --changed
check "the code does not compile: failure" refused
check "the code does not compile: nothing is packed" not_called '^docker'
unset FAKE_DOTNET_FAILS
run --plan
check "after a failure the service is still planned" planned "alpha "
run --changed

run nothing
check "unknown target: failure" refused
run --change
check "unknown option: failure" refused
sed -i 's/^MIGRATIONS=.*/MIGRATIONS=""/; /^beta src/d' "$repo/tools/build-images.local.sh"
echo changed >> "$repo/docker/migrate/migrate.sh"
run migrate
check "no bundles in the settings: Docker builds the image of migrations itself" \
  sh -c 'grep -q "^docker" "$1" && ! grep -q "contexts\|dotnet" "$1"' - "$work/log"
check "the lock is released" sh -c '[ ! -e "$1" ]' - "$work/home/.@@prefix@@-stand/build/lock"

[ "$failures" -eq 0 ] || exit 1
