#!/usr/bin/env sh
# Quality gates in one call: quick — by changes since the branch @@branch@@, full — with `--full`.
# Skeleton from Harness: the file belongs to the project, add your parts in the marked places.
# Run from the repository or worktree root in Git Bash:
#   sh tools/gates.sh                 — only gates of the parts the changes touched (branch commits, uncommitted and new
#                                       files since the merge-base with @@branch@@)
#   sh tools/gates.sh --full          — everything
#   sh tools/gates.sh --base <ref>    — another comparison base instead of @@branch@@
#   sh tools/gates.sh --no-tests      — without C# tests (when the test environment is taken by another session)
#   sh tools/gates.sh --dry-run       — only show what would run
# A part is on when the repository has its code. Code exists but nothing to check it — "SKIPPED because…": not "green".
# Exit 0 — the run steps are green, even if something was skipped (the summary says so); 1 — red; 2 — launch error.
#
# Convention with part scripts tools/<part>-gates.sh:
#   0 — what ran is green; 3 — nothing to check with, the whole part is skipped; anything else — red;
#   only some checks skipped — the same code, and a line "what: why" is appended to the file
#   @@PREFIX@@_SKIPPED_FILE. No variable (the script was run on its own) — only a message on screen.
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
    --base) shift; base="${1:?--base requires a ref}" ;;
    *) echo "Unknown argument: $1" >&2; exit 2 ;;
  esac
  shift
done

# With this variable, tests lacking a database or queue fail instead of being silently skipped.
export @@PREFIX@@_REQUIRE_SERVICE_TESTS=1

# On Windows `python3` is often a Microsoft Store stub, and Linux may lack `python`.
python=python
command -v python >/dev/null 2>&1 || python=python3

failed=""
skipped=""
steps=0
own_script=0
started=$(date +%s)

skip() {
  echo "-- $1: SKIPPED because $2"
  skipped="$skipped, $1"
}

# Part scripts append here what they skipped themselves.
skipped_file=$(mktemp) || exit 2
trap 'rm -f "$skipped_file"' EXIT
export @@PREFIX@@_SKIPPED_FILE="$skipped_file"

# A gate step: name and command. The time of each is printed, to see where the minutes go.
step() {
  name=$1
  shift
  steps=$((steps + 1))
  echo "==> $name: $*"
  [ "$dry_run" = 0 ] || return 0
  step_start=$(date +%s)
  "$@"
  code=$?
  echo "<== $name: code $code, $(( $(date +%s) - step_start )) s"
  if [ "$code" = 3 ] && [ "$own_script" = 1 ]; then
    steps=$((steps - 1))
    skip "$name" "its script has nothing to check with (code 3)"
  elif [ "$code" != 0 ]; then
    failed="$failed $name"
  fi
  return "$code"
}

# Whether git or the new files contain anything matching the pattern.
has_files() { [ -n "$(git ls-files --cached --others --exclude-standard "$@" | head -n 1)" ]; }

# --- What changed ---------------------------------------------------------------------------------------------------
changed_files() {
  # No renames: moving a file touches both the old part and the new one.
  git -c core.quotepath=off diff --no-renames --name-only "$merge_base"
  git -c core.quotepath=off ls-files --others --exclude-standard
}

merge_base=""
files=""
if [ "$full" != 1 ]; then
  # A fresh clone may not have the local branch yet.
  git rev-parse -q --verify "$base^{commit}" >/dev/null || base="origin/$base"
  # Not in a pipeline: exit inside $(... | sort) would not stop the script; gates would say "no changes" with code 0.
  merge_base=$(git merge-base "$base" HEAD) || { echo "No merge-base with $base." >&2; exit 2; }
  files=$(changed_files | LC_ALL=C sort -u)
  if [ -z "$files" ]; then
    echo "No changes since $base — nothing for gates to run (full: --full)."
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

# The positional parameters below are the changed *.md: this keeps paths with spaces whole.
set --
while IFS= read -r file; do
  [ -n "$file" ] || continue
  case "$file" in
    *.md) if [ -f "$file" ]; then set -- "$@" "$file"; fi ;;
    *.sh | .githooks/*) scripts="$scripts$file
" ;;
  esac
  # The first match wins: narrower goes higher. Add the project's own parts here.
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
    # A contract is seen by everyone who references it.
    *.proto) dotnet=1; python_code=1; rust=1 ;;
    src/* | tests/* | *.slnx | *.sln | Directory.*.props | global.json | nuget.config | .editorconfig) dotnet=1 ;;
    .githooks/*) script_tests="$script_tests tools/warn-push-main-test.sh" ;;
    *) unmatched="$unmatched $file" ;;
  esac
done <<FILES
$files
FILES

if [ -n "$unmatched" ]; then echo "No gates apply to:$unmatched"; fi

if [ "$full" = 1 ]; then
  dotnet=1; web=1; python_code=1; rust=1; mobile=1
  scripts=$(git -c core.quotepath=off ls-files --cached --others --exclude-standard '*.sh' '.githooks/*')
  script_tests=$(git ls-files --cached --others --exclude-standard 'tools/*-test.sh')
fi

# --- C# -------------------------------------------------------------------------------------------------------------
if [ "$dotnet" = 1 ] && has_files '*.csproj'; then
  if [ -z "$solution" ] || [ ! -f "$solution" ]; then
    skip build "no solution file ${solution:-(not set)}"
  else
    build_ok=1
    if [ "$full" = 1 ]; then
      step build dotnet build "$solution" --no-incremental -p:TreatWarningsAsErrors=true || build_ok=0
    else
      # Incremental build: warnings are errors, so a project with a warning never leaves output "up to date".
      step build dotnet build "$solution" -p:TreatWarningsAsErrors=true || build_ok=0
    fi
    # The build may have rewritten the OpenAPI document: its consumer web/ is checked too.
    if [ -d openapi ] && [ -n "$(git status --porcelain -- openapi)" ]; then web=1; fi

    if [ "$run_tests" != 1 ]; then
      skip tests "--no-tests given"
    elif [ "$build_ok" != 1 ]; then
      skip tests "the build is red"
    else
      # Always all tests. If the solution grows, quick gates choose here only the test projects the changes reach, and
      # long end-to-end suites stay for --full (O10).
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
      skip structure "no tools/check-structure.sh"
    fi
    if [ -d tools/CSharpStyleCheck ]; then
      # shellcheck disable=SC2086 # the folder list is split by spaces on purpose
      step csharp-style dotnet run --project tools/CSharpStyleCheck -- $code_dirs --summary
    else
      skip csharp-style "no tools/CSharpStyleCheck"
    fi
  fi
  if [ -d tools/CSharpStyleCheck.Tests ] &&
    { [ "$full" = 1 ] || printf '%s\n' "$files" | grep -q '^tools/CSharpStyleCheck'; }; then
    step csharp-style-tests dotnet test tools/CSharpStyleCheck.Tests
  fi
fi

# --- Parts with their own script ------------------------------------------------------------------------------------
# $1 — part name, then the arguments of its script tools/<name>-gates.sh. Codes and skips — see the convention above.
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
    skip "$1" "no $part_script"
  fi
}

if [ "$web" = 1 ] && has_files 'web/package.json'; then
  if [ ! -f web/package-lock.json ]; then
    skip web "no web/package-lock.json"
  elif [ "$full" = 1 ]; then part web --full; else part web --changed "$merge_base"; fi
fi
if [ "$python_code" = 1 ] && has_files '*pyproject.toml'; then part python; fi
if [ "$rust" = 1 ] && has_files '*Cargo.toml'; then part rust; fi
if [ "$mobile" = 1 ] && [ -d mobile ]; then part mobile; fi

# --- Scripts and documentation --------------------------------------------------------------------------------------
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

# --- Summary --------------------------------------------------------------------------------------------------------
skipped=${skipped#, }
if [ "$dry_run" = 1 ]; then
  echo "Shown only (--dry-run): $steps steps, nothing run. Skipped: ${skipped:-nothing}."
  exit 0
fi
echo "Total: $(( $(date +%s) - started )) s. Steps run: $steps. Skipped: ${skipped:-nothing}."
if [ -n "$failed" ]; then
  echo "Red steps:$failed"
  exit 1
fi
if [ "$steps" = 0 ]; then
  echo "No step was run — this is not \"green\"."
elif [ "$full" != 1 ]; then
  echo "Quick gates are green; skipped: ${skipped:-nothing}. Not run: what the changes did not touch (--full runs all)."
elif [ -n "$skipped" ]; then
  echo "Full gates are green, but skipped: $skipped."
else
  echo "Full gates are green."
fi
