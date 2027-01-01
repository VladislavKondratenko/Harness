#!/usr/bin/env sh
# Release images for a local stand, built fast: this computer compiles the code once, Docker only packs the result.
# Rules: docs/engineering/services.md, A14. Project settings: tools/build-images.local.sh.
#
# Managed Harness file: do not edit in the project.
#
#   sh tools/build-images.sh               — all images
#   sh tools/build-images.sh --changed     — only those whose sources differ from the ones in the image
#   sh tools/build-images.sh <target…>     — the named targets of docker-bake.hcl
#   sh tools/build-images.sh --plan        — print what --changed would build, and build nothing
#
# - Packing uses the release Dockerfile itself. Only its stage `build` is replaced, by a folder with the compiled files (a
#   named context of buildx). So the entry point, the user, the ports and the probe cannot drift apart from the server.
#   The last stage must take the files from the same paths: a service from /app, a site from /repo/web/<output folder>,
#   migrations from /bundles. What is neither .NET nor a site (Rust, Python) Docker builds as usual.
# - The sources go through a mirror, a folder of its own that git brings to the current state of the worktree, uncommitted
#   files included. It touches only the files that differ, so the compiler repeats only what changed, whatever worktree or
#   branch is built, and the Debug build of the gates does not disturb it.
# - What an image was built from is a hash in its label: the files of `ci-image-targets.sh deps`. A commit would say less:
#   it does not see uncommitted files, and after a switch of the branch it is no ancestor.
# - Migration bundles are made again only after a change in the folder Data/ of their project.
#
# Never for a release: the SDK of this computer compiles, not the one of the image.
#
# TAG — the tag of the images, `stand` by default. REGISTRY — as in docker-bake.hcl. @@PREFIX@@_IMAGES_FOLDER — the folder of
# the mirror. @@PREFIX@@_IMAGES_CPUS — how many projects compile at once.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${@@PREFIX@@_IMAGES_FOLDER:-$HOME/.@@prefix@@-stand/build}
TAG=${TAG:-stand}
LABEL=@@prefix@@.image.key
SOURCES="$WORK/src"
READY="$WORK/ready"
FILES="$WORK/files.txt"
SETTINGS="$ROOT/tools/build-images.local.sh"
# The computer is shared with tests and other builds.
CPUS=${@@PREFIX@@_IMAGES_CPUS:-4}

fail() {
  echo "build-images: $*" >&2
  exit 1
}

[ -f "$ROOT/docker-bake.hcl" ] || fail "no docker-bake.hcl"
# The default stays in one place, the bake file.
REGISTRY=${REGISTRY:-$(awk '
  /^variable "REGISTRY"/ { inside = 1 }
  inside && /default/ { sub(/^[^"]*"/, ""); sub(/".*$/, ""); print; exit }
' "$ROOT/docker-bake.hcl")}
[ -n "$REGISTRY" ] || fail "no REGISTRY: set it or give it a default in docker-bake.hcl"
export TAG REGISTRY

SITES="" SITE_VARIABLES="" DOTNET_PROPERTIES="" MIGRATIONS=""
# shellcheck source=/dev/null
[ ! -f "$SETTINGS" ] || . "$SETTINGS"

hash_text() {
  sha256sum | cut -c1-40
}

# Two builds would write the same mirror. The lock holds the number of its process, so one left by a killed build is not in the way.
release_lock() {
  rm -f "${WORK:?}/lock/pid"
  rmdir "${WORK:?}/lock" 2>/dev/null || true
}

lock() {
  mkdir -p "$WORK"
  tries=0
  while ! mkdir "$WORK/lock" 2>/dev/null; do
    owner=$(cat "$WORK/lock/pid" 2>/dev/null || true)
    if [ -n "$owner" ] && ! kill -0 "$owner" 2>/dev/null; then
      release_lock
      continue
    fi
    [ "$tries" -gt 0 ] || echo "waiting: another build of the images is running"
    tries=$((tries + 1))
    [ "$tries" -lt 360 ] || fail "$WORK/lock has been taken for over half an hour"
    sleep 5
  done
  echo $$ > "$WORK/lock/pid"
  trap release_lock EXIT
  trap 'exit 130' INT TERM
}

# The worktree as a git tree, uncommitted files included. The index is a copy: the real one stays as it is.
take_snapshot() {
  cp "$(git -C "$ROOT" rev-parse --path-format=absolute --git-path index)" "$WORK/snapshot.index"
  GIT_INDEX_FILE="$WORK/snapshot.index" git -C "$ROOT" -c core.safecrlf=false add --all
  TREE=$(GIT_INDEX_FILE="$WORK/snapshot.index" git -C "$ROOT" write-tree)
  git -C "$ROOT" -c core.quotePath=false ls-tree -r "$TREE" > "$FILES"
}

# Files of the snapshot under the given paths; `*` at the end means a prefix, as in ci-image-targets.sh.
list_files() {
  printf '%s\n' "$1" > "$WORK/paths.txt"
  list_files_of "$WORK/paths.txt"
}

list_files_of() {
  awk '
    NR == FNR { if ($0 != "") list[++count] = $0; next }
    {
      file = substr($0, index($0, "\t") + 1)
      for (i = 1; i <= count; i++) {
        path = list[i]
        if (path ~ /\*$/) { if (index(file, substr(path, 1, length(path) - 1)) == 1) { print; next } }
        else if (file == path || index(file, path "/") == 1) { print; next }
      }
    }
  ' "$1" "$FILES"
}

# One call for all targets: a call of that script costs a noticeable part of a second on Windows.
read_dependencies() {
  mkdir -p "$WORK/deps"
  sh "$ROOT/tools/ci-image-targets.sh" deps > "$WORK/deps.txt" || exit 1
  (cd "$WORK/deps" && awk '{ print substr($0, length($1) + 2) > $1 }' ../deps.txt)
}

dockerfile_of() {
  head -n 1 "$WORK/deps/$1"
}

# The line of SITES or MIGRATIONS that starts with the given name.
line_of() {
  printf '%s\n' "$1" | awk -v name="$2" '$1 == name { print; exit }'
}

kind_of() {
  if [ -n "$(line_of "$SITES" "$1")" ]; then
    echo site
  elif [ "$1" = migrate ] && [ -n "$MIGRATIONS" ]; then
    echo migrate
  else
    folder=$(dirname "$(dockerfile_of "$1")")
    if [ -f "$ROOT/$folder/$(basename "$folder").csproj" ]; then echo net; else echo docker; fi
  fi
}

list_bundles() {
  printf '%s\n' "$MIGRATIONS" | awk 'NF { print $1 }'
}

# A bundle holds the migrations, the context and its settings, all in Data/; the projects give the versions of packages.
bundle_key() {
  # shellcheck disable=SC2046
  set -- $(line_of "$MIGRATIONS" "$1")
  [ "$#" -eq 3 ] || fail "MIGRATIONS: a line is \"<bundle> <project folder> <startup project folder>\""
  list_files "$2/Data
$2/$(basename "$2").csproj
$3/$(basename "$3").csproj
Directory.Build.props
Directory.Packages.props" | hash_text
}

site_variables() {
  for variable in $SITE_VARIABLES; do
    eval "value=\${$variable:-}"
    printf '%s=%s\n' "$variable" "$value"
  done
}

# Other settings mean another way of building, so they are part of every key.
key_of() {
  {
    [ ! -f "$SETTINGS" ] || cat "$SETTINGS"
    case "$(kind_of "$1")" in
      migrate)
        list_files_of "$WORK/deps/$1" | grep -v "$(printf '\t')src/" || true
        for bundle in $(list_bundles); do bundle_key "$bundle"; done
        ;;
      site)
        list_files_of "$WORK/deps/$1"
        site_variables | hash_text
        ;;
      *) list_files_of "$WORK/deps/$1" ;;
    esac
  } | hash_text
}

label_of() {
  docker image inspect --format "{{index .Config.Labels \"$LABEL\"}}" "$REGISTRY/@@prefix@@-$1:$TAG" 2>/dev/null || true
}

select_changed() {
  for target in $all; do
    [ "$(label_of "$target")" = "$(key_of "$target")" ] || echo "$target"
  done
}

update_mirror() {
  mkdir -p "$SOURCES"
  GIT_INDEX_FILE="$WORK/mirror.index" git -C "$ROOT" --work-tree="$SOURCES" read-tree --reset -u "$TREE"
}

compile() {
  # shellcheck disable=SC2086
  dotnet "$@" -c Release -m:"$CPUS" -v quiet -nologo $DOTNET_PROPERTIES \
    -p:EnforceCodeStyleInBuild=false -p:IncludeSourceRevisionInInformationalVersion=false -p:UseAppHost=false
}

# One build for all named services: a library they share is compiled once.
# Without the commit in the version of the assembly (see compile): otherwise every commit would recompile everything.
publish_services() {
  echo "== dotnet publish: $*"
  printf '<Solution>\n' > "$SOURCES/images.slnx"
  for target in "$@"; do
    folder=$(dirname "$(dockerfile_of "$target")")
    printf '  <Project Path="%s/%s.csproj" />\n' "$folder" "$(basename "$folder")" >> "$SOURCES/images.slnx"
    # publish adds and replaces, but does not remove what is no longer there.
    rm -rf "${SOURCES:?}/${folder:?}"/bin/Release/*/publish
  done
  printf '</Solution>\n' >> "$SOURCES/images.slnx"
  (cd "$SOURCES" && compile publish images.slnx)
  for target in "$@"; do
    folder=$(dirname "$(dockerfile_of "$target")")
    rm -rf "${READY:?}/${target:?}"
    mkdir -p "$READY/$target"
    set -- "$SOURCES/$folder"/bin/Release/*/publish
    { [ "$#" -eq 1 ] && [ -d "$1" ]; } || fail "$target: one published folder expected in $folder/bin/Release"
    mv "$1" "$READY/$target/app"
  done
}

build_site() {
  target=$1
  # shellcheck disable=SC2046
  set -- $(line_of "$SITES" "$target")
  [ "$#" -eq 3 ] || fail "SITES: a line is \"<target> <npm script> <output folder>\""
  echo "== npm run $2: $target"
  packages=$(list_files "web/package.json
web/package-lock.json
web/.npmrc" | hash_text)
  (
    cd "$SOURCES/web"
    if [ "$(cat "$WORK/packages.key" 2>/dev/null)" != "$packages" ] || [ ! -d node_modules ]; then
      rm -f "${WORK:?}/packages.key"
      npm ci --no-audit --no-fund
      echo "$packages" > "$WORK/packages.key"
    fi
    npm run "$2" --silent
  )
  rm -rf "${READY:?}/${target:?}"
  mkdir -p "$READY/$target/repo/web"
  mv "$SOURCES/web/$3" "$READY/$target/repo/web/$3"
}

build_bundles() {
  bundles="$READY/migrate/bundles"
  mkdir -p "$bundles" "$WORK/bundle-keys"
  known=" "
  for name in $(list_bundles); do
    known="$known$name "
    key=$(bundle_key "$name")
    [ "$(cat "$WORK/bundle-keys/$name" 2>/dev/null)" != "$key" ] || [ ! -f "$bundles/$name" ] || continue
    echo "== migrations: $name"
    rm -f "${WORK:?}/bundle-keys/${name:?}"
    (
      # shellcheck disable=SC2046
      set -- $(line_of "$MIGRATIONS" "$name")
      cd "$SOURCES"
      compile build "$3"
      dotnet ef migrations bundle --project "$2" --startup-project "$3" \
        --configuration Release --no-build --target-runtime linux-x64 --output "$bundles/$name" --force
    )
    echo "$key" > "$WORK/bundle-keys/$name"
  done
  for bundle in "$bundles"/*; do
    case "$known" in
      *" $(basename "$bundle") "*) ;;
      *) rm -f "${READY:?}/migrate/bundles/$(basename "$bundle")" ;;
    esac
  done
}

# Docker Desktop on Windows does not understand the paths of Git Bash inside an option.
native_path() {
  if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else echo "$1"; fi
}

pack() {
  echo "== images: $*"
  targets=$*
  revision=$(git -C "$ROOT" rev-parse HEAD)
  set -- --set '*.cache-from=' --set '*.cache-to=' --set "*.labels.org.opencontainers.image.revision=$revision"
  for target in $targets; do
    set -- "$@" --set "$target.labels.$LABEL=$(key_of "$target")"
    [ "$(kind_of "$target")" = docker ] || set -- "$@" --set "$target.contexts.build=$(native_path "$READY/$target")"
  done
  # shellcheck disable=SC2086
  (cd "$SOURCES" && docker buildx bake --allow="fs.read=$(native_path "$READY")" "$@" --load --progress quiet $targets)
}

build() {
  net="" docker="" thin=""
  for target in "$@"; do
    case "$(kind_of "$target")" in
      net) net="$net $target"; thin="$thin $target" ;;
      site) build_site "$target"; thin="$thin $target" ;;
      migrate) build_bundles; thin="$thin $target" ;;
      docker) docker="$docker $target" ;;
    esac
  done
  # shellcheck disable=SC2086
  [ -z "$net" ] || publish_services $net
  # shellcheck disable=SC2086
  [ -z "$thin" ] || pack $thin
  # One at a time: each of them may take all processors and much memory.
  for target in $docker; do pack "$target"; done
}

all=$(sh "$ROOT/tools/ci-image-targets.sh" targets)
mode=${1:-}
case "$mode" in
  --plan | --changed) [ "$#" -eq 1 ] || fail "$mode takes no targets" ;;
  -*) fail "unknown option: $mode" ;;
  *)
    for target in "$@"; do
      printf '%s\n' "$all" | grep -qx "$target" || fail "no target $target"
    done
    ;;
esac
lock
read_dependencies
take_snapshot
case "$mode" in
  --plan)
    select_changed
    exit 0
    ;;
  --changed) targets=$(select_changed) ;;
  "") targets=$all ;;
  *) targets=$* ;;
esac
if [ -z "$targets" ]; then
  echo "The images are fresh: nothing to build."
  exit 0
fi
update_mirror
# shellcheck disable=SC2086
build $targets
