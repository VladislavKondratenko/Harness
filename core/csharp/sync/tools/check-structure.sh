#!/usr/bin/env sh
# Керований файл Harness: у проєкті не правити.
# Перевірка структури C#-коду, якої не робить компілятор: назви й розмір тек (A2) і простір імен за текою (S3).
# Лише читає файли, нічого не збирає — можна запускати будь-коли.
#
#   sh tools/check-structure.sh                    — усі перевірки по src/ і tests/ репозиторію
#   sh tools/check-structure.sh --summary          — лише кількості
#   sh tools/check-structure.sh <тека> [--summary] — src/ і tests/ у теці з власним рішенням (services/<сервіс>)
#
# Код виходу: 0 — порушень немає, 1 — є, 2 — помилка аргументів.

# Без -e навмисно: ненульовий код grep і find тут — дані («збігів немає»), а не збій.
set -u

BASE=$(cd "$(dirname "$0")/.." && pwd)
SUMMARY=0
# A2: тека називається за предметом чи дією, а не за видом класу, і файлів у ній не більше за межу.
MAX_FILES_IN_FOLDER=10
GENERIC_FOLDERS="Services Repositories Models Mappers Builders Validators Handlers Documents Entities Configurations
  Interfaces Enums Persistence Helpers Utils Common Managers"

for argument in "$@"; do
  case "$argument" in
    --summary) SUMMARY=1 ;;
    -*) printf 'Невідомий параметр: %s\n' "$argument" >&2; exit 2 ;;
    *)
      if [ ! -d "$argument" ]; then
        printf 'Немає теки: %s\n' "$argument" >&2
        exit 2
      fi
      BASE=$argument ;;
  esac
done

cd "$BASE" || exit 2

# Тек src/ і tests/ у новому репозиторії ще може не бути — перевіряємо лише наявні.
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

# Проєкти: «тека<TAB>корінь простору імен» — `RootNamespace` із .csproj, інакше назва файлу. Теки над проєктом
# (`src/Services`, `src/Shared`) — групи проєктів: у простір імен не входять, і A2 їх не стосується.
list_files '*.csproj' | while IFS= read -r project; do
  declared=$(tr -d '\r' < "$project" | sed -nE 's/.*<RootNamespace>([A-Za-z0-9_.]+)<\/RootNamespace>.*/\1/p' | head -n 1)
  name=${project##*/}
  printf '%s\t%s\n' "${project%/*}" "${declared:-${name%.csproj}}"
done > "$PROJECTS"

# Спільне для обох перевірок: owner(тека) — найближча вгору тека з .csproj або порожньо.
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

# A2. Заборонена назва на будь-якому рівні теки всередині проєкту або забагато файлів безпосередньо в теці.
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
        printf "%s [A2] загальна назва теки — назвіть за предметом чи дією\n", path
      }
    }
  }
  END {
    for (folder in files) {
      if (files[folder] > limit) {
        printf "%s [A2] %s файлів у теці — поділіть за предметом чи дією\n", folder, files[folder]
      }
    }
  }' | LC_ALL=C sort > "$FOUND_A2"

# S3. Простір імен = корінь проєкту + шлях теки в ньому: src/Services/Shop.Orders/Domain/File.cs → Shop.Orders.Domain.
# Один прохід grep по всіх файлах: окремий процес на файл у Windows триває хвилинами. `/dev/null` — щоб grep не чекав
# на stdin, коли файлів немає.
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
        printf "%s [S3] простір імен %s, за текою має бути %s\n", $1, declared, expected
      }
    }' > "$FOUND_S3"

count_a2=$(wc -l < "$FOUND_A2" | tr -d ' ')
count_s3=$(wc -l < "$FOUND_S3" | tr -d ' ')

if [ "$SUMMARY" -eq 0 ]; then
  cat "$FOUND_A2" "$FOUND_S3"
fi
printf 'Підсумок: A2 (назви й розмір тек) — %s, S3 (простір імен) — %s\n' "$count_a2" "$count_s3"

[ "$count_a2" -eq 0 ] && [ "$count_s3" -eq 0 ]
