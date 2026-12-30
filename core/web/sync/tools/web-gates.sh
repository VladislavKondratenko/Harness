#!/usr/bin/env sh
# Managed Harness file: do not edit in the project.
# "Web" gates of one application: checks that do not write to dist/ run in parallel, then build, api:check, gates:extra.
# Run from the repository root:
#   sh tools/web-gates.sh                   — all checks; ESLint with cache
#   sh tools/web-gates.sh --full            — all checks, ESLint without cache (full gates, as in CI)
#   sh tools/web-gates.sh --changed <ref>   — Vitest only for files related to changes since <ref> (import graph)
#   sh tools/web-gates.sh --app <folder> …  — another application in the repository (default: web)
# A project adds its own checks as the gates:extra script in package.json; without it the step is not run.
# Exit 0 — all green or there is no default web/ yet; 1 — some are red (prints the log tail); 2 — startup error.
set -u

root_dir=$(cd "$(dirname "$0")/.." && pwd)

app=web
app_given=0
full=0
changed_ref=""
while [ $# -gt 0 ]; do
    case "$1" in
        --app) shift; app="${1:?--app needs an application folder}"; app_given=1 ;;
        --full) full=1 ;;
        --changed) shift; changed_ref="${1:?--changed needs a ref}" ;;
        *) echo "Unknown argument: $1" >&2; exit 2 ;;
    esac
    shift
done

web_dir="$root_dir/$app"
if [ ! -f "$web_dir/package-lock.json" ]; then
    if [ "$app_given" = 1 ]; then
        echo "No $app/package-lock.json: check the folder name in --app." >&2
        exit 2
    fi
    echo "Web gates SKIPPED: there is no web/ application yet (no web/package-lock.json)."
    exit 0
fi
if [ ! -d "$web_dir/node_modules" ]; then
    echo "No $app/node_modules: run npm ci in $app/ first." >&2
    exit 2
fi

log_dir=$(mktemp -d)
trap 'rm -rf "$log_dir"' EXIT
failed=0

# Type-aware ESLint is the longest check. A cache keyed by file content does not see that a type change in one file
# changes a rule verdict in another, so full gates (--full) and CI run ESLint without the cache.
if [ "$full" = 1 ]; then
    lint_command="npm run -s lint"
else
    lint_command="npm run -s lint -- --cache --cache-strategy content --cache-location node_modules/.cache/eslint/"
fi

# `npm run test` is a vmThreads pool on half of the cores: jsdom is created once per worker, not for every file.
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
            echo "$gate OK (${seconds} s)"
        else
            echo "$gate FAIL (${seconds} s)"
            tail -n 25 "$log_dir/$gate.log"
            failed=1
        fi
    done
}

# The first group writes nothing to dist/ and its checks do not conflict. Vitest takes half of the cores, the other
# checks one thread each, so together they do not exceed the machine's cores.
run_group format:check lint typecheck check:structure test
# build writes dist/, api:check reads generated types: after the first group and one at a time.
run_group build
run_group api:check
if grep -q '"gates:extra"[[:space:]]*:' "$web_dir/package.json"; then
    run_group gates:extra
fi

exit "$failed"
