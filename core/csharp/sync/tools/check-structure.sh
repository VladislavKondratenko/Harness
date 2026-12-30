#!/usr/bin/env sh
# Managed Harness file: do not edit in the project.
# C# structure check the compiler does not do: folder names and size (A2) and namespace by folder (S3).
# Only reads files, builds nothing — can be run at any time.
#
#   sh tools/check-structure.sh                      — all checks over src/ and tests/ of the repository
#   sh tools/check-structure.sh --summary            — counts only
#   sh tools/check-structure.sh <folder> [--summary] — src/ and tests/ in a folder with own solution (services/<name>)
#
# Exit code: 0 — no violations, 1 — there are some, 2 — argument error.

# No -e on purpose: a non-zero grep or find code here is data ("no matches"), not a failure.
set -u

BASE=$(cd "$(dirname "$0")/.." && pwd)
SUMMARY=0
# A2: a folder is named after a subject or action, not a class kind, and holds no more files than the limit.
MAX_FILES_IN_FOLDER=10
GENERIC_FOLDERS="Services Repositories Models Mappers Builders Validators Handlers Documents Entities Configurations
  Interfaces Enums Persistence Helpers Utils Common Managers"

for argument in "$@"; do
  case "$argument" in
    --summary) SUMMARY=1 ;;
    -*) printf 'Unknown option: %s\n' "$argument" >&2; exit 2 ;;
    *)
      if [ ! -d "$argument" ]; then
        printf 'No folder: %s\n' "$argument" >&2
        exit 2
      fi
      BASE=$argument ;;
  esac
done

cd "$BASE" || exit 2

# A new repository may not have src/ and tests/ yet — check only those that exist.
list_roots() {
  for dir in src tests; do
    [ -d "$dir" ] && printf '%s\n' "$dir"
  done
}

list_files() {
  list_roots | while IFS= read -r dir; do
    find "$dir" -type f -name "$1" ! -path '*/bin/*' ! -path '*/obj/*' ! -path '*/Migrations/*'
  done | LC_ALL=C sort
}

FOUND_A2=$(mktemp)
FOUND_S3=$(mktemp)
PROJECTS=$(mktemp)
trap 'rm -f "$FOUND_A2" "$FOUND_S3" "$PROJECTS"' EXIT

# Projects: "folder<TAB>namespace root" — `RootNamespace` from .csproj, otherwise the file name. Folders above a project
# (`src/Services`, `src/Shared`) are project groups: not part of the namespace, and A2 does not apply to them.
list_files '*.csproj' | while IFS= read -r project; do
  declared=$(tr -d '\r' < "$project" | sed -nE 's/.*<RootNamespace>([A-Za-z0-9_.]+)<\/RootNamespace>.*/\1/p' | head -n 1)
  name=${project##*/}
  printf '%s\t%s\n' "${project%/*}" "${declared:-${name%.csproj}}"
done > "$PROJECTS"

# Shared by both checks: owner(folder) — the nearest folder upwards with a .csproj, or empty.
AWK_OWNER='
  function owner(folder) {
    while (!(folder in root)) {
      if (!sub(/\/[^\/]*$/, "", folder)) return ""
    }
    return folder
  }
  BEGIN {
    while ((getline line < projects) > 0) {
      split(line, pair, "\t")
      root[pair[1]] = pair[2]
    }
  }'

# A2. A forbidden name at any folder level inside a project, or too many files directly in a folder.
list_files '*.cs' | awk -v projects="$PROJECTS" -v names="$(echo $GENERIC_FOLDERS)" -v limit="$MAX_FILES_IN_FOLDER" "$AWK_OWNER"'
  BEGIN { total = split(names, list, " "); for (i = 1; i <= total; i++) generic[list[i]] = 1 }
  {
    folder = $0
    sub(/\/[^\/]*$/, "", folder)
    files[folder]++
    if (files[folder] > 1) next
    path = owner(folder)
    if (path == "") next
    depth = split(substr(folder, length(path) + 2), parts, "/")
    for (i = 1; i <= depth; i++) {
      path = path "/" parts[i]
      if ((parts[i] in generic) && !(path in reported)) {
        reported[path] = 1
        printf "%s [A2] generic folder name — name it after a subject or action\n", path
      }
    }
  }
  END {
    for (folder in files) {
      if (files[folder] > limit) {
        printf "%s [A2] %s files in the folder — split by subject or action\n", folder, files[folder]
      }
    }
  }' | LC_ALL=C sort > "$FOUND_A2"

# S3. Namespace = project root + folder path in it: src/Services/Shop.Orders/Domain/File.cs → Shop.Orders.Domain.
# One grep pass over all files: a process per file takes minutes on Windows. `/dev/null` keeps grep from waiting
# on stdin when there are no files.
list_files '*.cs' | tr '\n' '\0' | xargs -0 grep -H -m1 -E '^namespace [A-Za-z0-9_.]+;' /dev/null | tr -d '\r' \
  | awk -F: -v projects="$PROJECTS" "$AWK_OWNER"'
    {
      declared = $2
      sub(/^namespace /, "", declared)
      sub(/;.*$/, "", declared)
      folder = $1
      sub(/\/[^\/]*$/, "", folder)
      project = owner(folder)
      if (project == "") next
      inner = substr(folder, length(project) + 2)
      gsub(/\//, ".", inner)
      expected = root[project] (inner == "" ? "" : "." inner)
      if (declared != expected) {
        printf "%s [S3] namespace %s, by folder it must be %s\n", $1, declared, expected
      }
    }' > "$FOUND_S3"

count_a2=$(wc -l < "$FOUND_A2" | tr -d ' ')
count_s3=$(wc -l < "$FOUND_S3" | tr -d ' ')

if [ "$SUMMARY" -eq 0 ]; then
  cat "$FOUND_A2" "$FOUND_S3"
fi
printf 'Summary: A2 (folder names and size) — %s, S3 (namespace) — %s\n' "$count_a2" "$count_s3"

[ "$count_a2" -eq 0 ] && [ "$count_s3" -eq 0 ]
