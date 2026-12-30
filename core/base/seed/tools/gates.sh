#!/usr/bin/env sh
# Ворота якості одним викликом: вибіркові — за змінами від гілки @@branch@@, повні — з `--full`.
# Каркас із Harness: файл належить проєктові, свої частини додавайте в позначених місцях.
# Запуск з кореня репозиторію або worktree в Git Bash:
#   sh tools/gates.sh                 — лише ворота частин, яких торкнулися зміни (коміти гілки, незакомічене й нові
#                                       файли відносно merge-base з @@branch@@)
#   sh tools/gates.sh --full          — усе
#   sh tools/gates.sh --base <ref>    — інша база порівняння замість @@branch@@
#   sh tools/gates.sh --no-tests      — без тестів C# (коли тестове середовище зайняте іншою сесією)
#   sh tools/gates.sh --dry-run       — лише показати, що запуститься
# Частина вмикається, коли в репозиторії є її код. Код є, а перевірити нічим — рядок «пропущено, бо…»: це не «зелено».
# Вихід 0 — запущені кроки зелені, навіть якщо щось пропущено (це каже підсумок); 1 — є червоні; 2 — помилка запуску.
#
# Домовленість зі скриптами частин tools/<частина>-gates.sh:
#   0 — запущене зелене; 3 — перевірити нічим, уся частина пропущена; інше — червоно;
#   пропущено лише частину перевірок — код той самий, а в кінець файла @@PREFIX@@_SKIPPED_FILE дописано рядок
#   «що: чому». Змінної немає (скрипт запустили окремо) — лише повідомлення на екран.
set -u

root_dir=$(cd "$(dirname "$0")/.." && pwd)
cd "$root_dir" || exit 2

solution="@@solution@@"
full=0
dry_run=0
run_tests=1
base=@@branch@@
while [ $# -gt 0 ]; do
  case "$1" in
    --full) full=1 ;;
    --dry-run) dry_run=1 ;;
    --no-tests) run_tests=0 ;;
    --base) shift; base="${1:?--base потребує ref}" ;;
    *) echo "Невідомий аргумент: $1" >&2; exit 2 ;;
  esac
  shift
done

# З цією змінною тести, яким бракує бази чи черги, падають, а не пропускаються мовчки.
export @@PREFIX@@_REQUIRE_SERVICE_TESTS=1

# На Windows `python3` часто є заглушкою Microsoft Store, а на Linux може не бути `python`.
python=python
command -v python >/dev/null 2>&1 || python=python3

failed=""
skipped=""
steps=0
own_script=0
started=$(date +%s)

skip() {
  echo "-- $1: пропущено, бо $2"
  skipped="$skipped, $1"
}

# Сюди скрипти частин дописують те, що пропустили самі.
skipped_file=$(mktemp) || exit 2
trap 'rm -f "$skipped_file"' EXIT
export @@PREFIX@@_SKIPPED_FILE="$skipped_file"

# Крок воріт: назва і команда. Час кожного друкується, щоб бачити, куди йдуть хвилини.
step() {
  name=$1
  shift
  steps=$((steps + 1))
  echo "==> $name: $*"
  [ "$dry_run" = 0 ] || return 0
  step_start=$(date +%s)
  "$@"
  code=$?
  echo "<== $name: код $code, $(( $(date +%s) - step_start )) с"
  if [ "$code" = 3 ] && [ "$own_script" = 1 ]; then
    steps=$((steps - 1))
    skip "$name" "її скрипт не має чим перевірити (код 3)"
  elif [ "$code" != 0 ]; then
    failed="$failed $name"
  fi
  return "$code"
}

# Чи є в git або серед нових файлів щось за шаблоном.
has_files() { [ -n "$(git ls-files --cached --others --exclude-standard "$@" | head -n 1)" ]; }

# --- Що змінено -----------------------------------------------------------------------------------------------------
changed_files() {
  # Без перейменувань: переїзд файла зачіпає і стару частину, і нову.
  git -c core.quotepath=off diff --no-renames --name-only "$merge_base"
  git -c core.quotepath=off ls-files --others --exclude-standard
}

merge_base=""
files=""
if [ "$full" != 1 ]; then
  # Свіжий клон може ще не мати локальної гілки.
  git rev-parse -q --verify "$base^{commit}" >/dev/null || base="origin/$base"
  # Поза конвеєром: exit усередині $(... | sort) не зупинив би скрипт, і ворота сказали б «змін немає» з кодом 0.
  merge_base=$(git merge-base "$base" HEAD) || { echo "Немає merge-base з $base." >&2; exit 2; }
  files=$(changed_files | LC_ALL=C sort -u)
  if [ -z "$files" ]; then
    echo "Змін відносно $base немає — воріт немає що запускати (повні: --full)."
    exit 0
  fi
fi

dotnet=0
web=0
python_code=0
rust=0
mobile=0
scripts=""
script_tests=""
unmatched=""

# Позиційні параметри далі — змінені *.md: так шляхи з пробілами лишаються цілими.
set --
while IFS= read -r file; do
  [ -n "$file" ] || continue
  case "$file" in
    *.md) if [ -f "$file" ]; then set -- "$@" "$file"; fi ;;
    *.sh | .githooks/*) scripts="$scripts$file
" ;;
  esac
  # Перший збіг перемагає: вужче — вище. Свої частини проєкту додавайте сюди.
  case "$file" in
    *.md) ;;
    tools/check_markdown.py) script_tests="$script_tests markdown-all" ;;
    tools/*-test.sh) script_tests="$script_tests $file" ;;
    tools/web-gates.sh | tools/check-web-structure.mjs | web/* | openapi/*) web=1 ;;
    tools/python-gates.sh) python_code=1; script_tests="$script_tests tools/python-gates-test.sh" ;;
    tools/rust-gates.sh) rust=1; script_tests="$script_tests tools/rust-gates-test.sh" ;;
    tools/mobile-gates.sh | mobile/*) mobile=1 ;;
    tools/check-structure.sh | tools/CSharpStyleCheck* | tools/style-verbs.local.txt) dotnet=1 ;;
    tools/*.sh) script_tests="$script_tests ${file%.sh}-test.sh" ;;
    *.py | *pyproject.toml | *uv.lock) python_code=1 ;;
    *.rs | *Cargo.toml | *Cargo.lock) rust=1 ;;
    # Контракт бачать усі, хто його підключає.
    *.proto) dotnet=1; python_code=1; rust=1 ;;
    src/* | tests/* | *.slnx | *.sln | Directory.*.props | global.json | nuget.config | .editorconfig) dotnet=1 ;;
    .githooks/*) script_tests="$script_tests tools/warn-push-main-test.sh" ;;
    *) unmatched="$unmatched $file" ;;
  esac
done <<FILES
$files
FILES

if [ -n "$unmatched" ]; then echo "Жодні ворота не стосуються:$unmatched"; fi

if [ "$full" = 1 ]; then
  dotnet=1; web=1; python_code=1; rust=1; mobile=1
  scripts=$(git -c core.quotepath=off ls-files --cached --others --exclude-standard '*.sh' '.githooks/*')
  script_tests=$(git ls-files --cached --others --exclude-standard 'tools/*-test.sh')
fi

# --- C# -------------------------------------------------------------------------------------------------------------
if [ "$dotnet" = 1 ] && has_files '*.csproj'; then
  if [ -z "$solution" ] || [ ! -f "$solution" ]; then
    skip build "немає файла рішення ${solution:-(не задано)}"
  else
    build_ok=1
    if [ "$full" = 1 ]; then
      step build dotnet build "$solution" --no-incremental -p:TreatWarningsAsErrors=true || build_ok=0
    else
      # Інкрементна збірка: попередження — помилки, тож проєкт із попередженням не лишає виходу «актуальним».
      step build dotnet build "$solution" -p:TreatWarningsAsErrors=true || build_ok=0
    fi
    # Збірка могла переписати документ OpenAPI: його споживач web/ теж перевіряється.
    if [ -d openapi ] && [ -n "$(git status --porcelain -- openapi)" ]; then web=1; fi

    if [ "$run_tests" != 1 ]; then
      skip tests "задано --no-tests"
    elif [ "$build_ok" != 1 ]; then
      skip tests "збірка червона"
    else
      # Завжди всі тести. Рішення виросло — обирайте тут лише тестові проєкти зачеплених.
      step tests dotnet test "$solution" --no-build
    fi
  fi

  code_dirs=""
  for dir in src tests; do
    if [ -d "$dir" ]; then code_dirs="$code_dirs $dir"; fi
  done
  if [ -n "$code_dirs" ]; then
    if [ -f tools/check-structure.sh ]; then
      step structure sh tools/check-structure.sh --summary
    else
      skip structure "немає tools/check-structure.sh"
    fi
    if [ -d tools/CSharpStyleCheck ]; then
      # shellcheck disable=SC2086 # перелік тек ділиться пробілами навмисно
      step csharp-style dotnet run --project tools/CSharpStyleCheck -- $code_dirs --summary
    else
      skip csharp-style "немає tools/CSharpStyleCheck"
    fi
  fi
  if [ -d tools/CSharpStyleCheck.Tests ] &&
    { [ "$full" = 1 ] || printf '%s\n' "$files" | grep -q '^tools/CSharpStyleCheck'; }; then
    step csharp-style-tests dotnet test tools/CSharpStyleCheck.Tests
  fi
fi

# --- Частини з власним скриптом -------------------------------------------------------------------------------------
# $1 — назва частини, далі — аргументи її скрипта tools/<назва>-gates.sh. Коди й пропуски — у домовленості вгорі.
part() {
  part_script="tools/$1-gates.sh"
  if [ -f "$part_script" ]; then
    part_name=$1
    shift
    own_script=1
    : >"$skipped_file"
    step "$part_name" sh "$part_script" "$@"
    own_script=0
    while IFS= read -r partial; do
      skipped="$skipped, $part_name ($partial)"
    done <"$skipped_file"
  else
    skip "$1" "немає $part_script"
  fi
}

if [ "$web" = 1 ] && has_files 'web/package.json'; then
  if [ ! -f web/package-lock.json ]; then
    skip web "немає web/package-lock.json"
  elif [ "$full" = 1 ]; then part web --full; else part web --changed "$merge_base"; fi
fi
if [ "$python_code" = 1 ] && has_files '*pyproject.toml'; then part python; fi
if [ "$rust" = 1 ] && has_files '*Cargo.toml'; then part rust; fi
if [ "$mobile" = 1 ] && [ -d mobile ]; then part mobile; fi

# --- Скрипти й документація -----------------------------------------------------------------------------------------
check_syntax() {
  case "$(head -n 1 "$1")" in
    *bash*) bash -n "$1" ;;
    *) sh -n "$1" ;;
  esac
}

while IFS= read -r script; do
  if [ -f "$script" ]; then step "syntax:$script" check_syntax "$script"; fi
done <<SCRIPTS
$scripts
SCRIPTS

markdown_all=$full
for script_test in $(printf '%s\n' $script_tests | LC_ALL=C sort -u); do
  if [ "$script_test" = markdown-all ]; then
    markdown_all=1
  elif [ -f "$script_test" ]; then
    step "script-test:$script_test" sh "$script_test"
  fi
done

if [ "$markdown_all" = 1 ]; then
  step markdown "$python" tools/check_markdown.py --summary
elif [ $# -gt 0 ]; then
  step markdown "$python" tools/check_markdown.py --summary "$@"
fi

# --- Підсумок -------------------------------------------------------------------------------------------------------
skipped=${skipped#, }
if [ "$dry_run" = 1 ]; then
  echo "Лише показано (--dry-run): кроків $steps, нічого не запущено. Пропущено: ${skipped:-нічого}."
  exit 0
fi
echo "Разом: $(( $(date +%s) - started )) с. Запущено кроків: $steps. Пропущено: ${skipped:-нічого}."
if [ -n "$failed" ]; then
  echo "Червоні кроки:$failed"
  exit 1
fi
if [ "$steps" = 0 ]; then
  echo "Жодного кроку не запущено — це не «зелено»."
elif [ "$full" != 1 ]; then
  echo "Вибіркові ворота без червоних кроків. «Ворота зелені» кажуть лише про повні (--full)."
elif [ -n "$skipped" ]; then
  echo "Повні ворота зелені, але пропущено: $skipped."
else
  echo "Усі ворота зелені."
fi
