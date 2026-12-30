#!/usr/bin/env sh
# Керований файл Harness: у проєкті не правити.
# Ворота «Web» одного застосунку: перевірки без запису в dist/ — паралельно, потім build, api:check і gates:extra.
# Запуск з кореня репозиторію:
#   sh tools/web-gates.sh                  — усі перевірки; ESLint з кешем
#   sh tools/web-gates.sh --full           — усі перевірки, ESLint без кешу (повні ворота, як у CI)
#   sh tools/web-gates.sh --changed <ref>  — Vitest лише для файлів, пов'язаних зі змінами від <ref> (граф імпортів)
#   sh tools/web-gates.sh --app <тека> …   — інший застосунок репозиторію (типово web)
# Свої перевірки проєкт додає скриптом gates:extra у package.json; його немає — крок не виконується.
# Вихід 0 — усе зелене або типового web/ ще немає; 1 — є червоні (друкує хвіст журналу); 2 — помилка запуску.
set -u

root_dir=$(cd "$(dirname "$0")/.." && pwd)

app=web
app_given=0
full=0
changed_ref=""
while [ $# -gt 0 ]; do
    case "$1" in
        --app) shift; app="${1:?--app потребує теку застосунку}"; app_given=1 ;;
        --full) full=1 ;;
        --changed) shift; changed_ref="${1:?--changed потребує ref}" ;;
        *) echo "Невідомий аргумент: $1" >&2; exit 2 ;;
    esac
    shift
done

web_dir="$root_dir/$app"
if [ ! -f "$web_dir/package-lock.json" ]; then
    if [ "$app_given" = 1 ]; then
        echo "Немає $app/package-lock.json: перевір назву теки в --app." >&2
        exit 2
    fi
    echo "Ворота «Web» пропущено, бо застосунку web/ ще немає (немає web/package-lock.json)."
    exit 0
fi
if [ ! -d "$web_dir/node_modules" ]; then
    echo "Немає $app/node_modules: спершу npm ci у $app/." >&2
    exit 2
fi

log_dir=$(mktemp -d)
trap 'rm -rf "$log_dir"' EXIT
failed=0

# ESLint з типами — найдовша перевірка. Кеш за вмістом файлу не бачить, що зміна типу в одному файлі змінює висновок
# правила в іншому, тож повні ворота (--full) і CI ганяють ESLint без кешу.
if [ "$full" = 1 ]; then
    lint_command="npm run -s lint"
else
    lint_command="npm run -s lint -- --cache --cache-strategy content --cache-location node_modules/.cache/eslint/"
fi

# `npm run test` — пул vmThreads на половині ядер: jsdom створюється раз на воркер, а не на кожен файл.
if [ -n "$changed_ref" ]; then
    test_command="npm run -s test -- --changed $changed_ref --passWithNoTests"
else
    test_command="npm run -s test"
fi

command_for() {
    case "$1" in
        lint) echo "$lint_command" ;;
        test) echo "$test_command" ;;
        *) echo "npm run -s $1" ;;
    esac
}

run_group() {
    pids=""
    for gate in "$@"; do
        command=$(command_for "$gate")
        (
            start=$(date +%s)
            cd "$web_dir" && $command >"$log_dir/$gate.log" 2>&1
            echo $? >"$log_dir/$gate.code"
            echo $(( $(date +%s) - start )) >"$log_dir/$gate.time"
        ) &
        pids="$pids $!"
    done
    for pid in $pids; do
        wait "$pid"
    done
    for gate in "$@"; do
        code=$(cat "$log_dir/$gate.code")
        seconds=$(cat "$log_dir/$gate.time")
        if [ "$code" = "0" ]; then
            echo "$gate OK (${seconds} с)"
        else
            echo "$gate FAIL (${seconds} с)"
            tail -n 25 "$log_dir/$gate.log"
            failed=1
        fi
    done
}

# Перша група нічого не пише в dist/ і не конфліктує між собою. Vitest бере половину ядер, решта перевірок —
# по одному потоку, тож разом вони не перевищують ядер машини.
run_group format:check lint typecheck check:structure test
# build пише dist/, api:check читає згенеровані типи — після першої групи і по черзі.
run_group build
run_group api:check
if grep -q '"gates:extra"[[:space:]]*:' "$web_dir/package.json"; then
    run_group gates:extra
fi

exit "$failed"
