#!/usr/bin/env sh
# Which release images (targets of docker-bake.hcl) have to be built again. The dependencies of a target are not written
# by hand: its Dockerfile gives them, the sources of COPY/ADD (except `--from`), plus the Dockerfile itself,
# docker-bake.hcl and .dockerignore. A new COPY becomes a dependency at once; an instruction the parser does not
# understand (COPY in the JSON form, variables in a path, `RUN --mount` of type bind, ADD from a URL, a context other than
# ".") is not guessed: the script fails.
#
# Managed Harness file: do not edit in the project.
#
#   sh tools/ci-image-targets.sh targets               — targets of the group default, one per line
#   sh tools/ci-image-targets.sh deps <target>         — paths the image depends on (`*` at the end means a prefix)
#   sh tools/ci-image-targets.sh deps                  — the same for all targets, as lines "<target> <path>"
#   sh tools/ci-image-targets.sh select <base> [head]  — targets touched by `git diff base..head` (head is HEAD);
#                                                        an unknown base (empty, zeros, not in history): all targets
#   sh tools/ci-image-targets.sh select -              — the same for a list of changed files from stdin
#   sh tools/ci-image-targets.sh check                 — parse every Dockerfile; a non-zero code if something is wrong
#
# @@PREFIX@@_CI_ROOT — another root (tests); the repository root by default.
set -eu

ROOT=${@@PREFIX@@_CI_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
BAKE="$ROOT/docker-bake.hcl"

fail() {
  echo "ci-image-targets: $*" >&2
  exit 2
}

# Targets of the group default, in the order of the file.
list_targets() {
  [ -f "$BAKE" ] || fail "no $BAKE"
  awk '
    /^group "default"/ { in_group = 1 }
    in_group && /targets/ { collecting = 1 }
    collecting {
      line = $0
      while (match(line, /"[^"]+"/)) {
        print substr(line, RSTART + 1, RLENGTH - 2)
        line = substr(line, RSTART + RLENGTH)
      }
      if ($0 ~ /\]/) { collecting = 0; in_group = 0 }
    }
  ' "$BAKE"
}

# Dockerfile of every target of the default group, as "<target> <dockerfile>" in the order of the group. The build context must
# be the repository root ("."), or the paths of COPY would mean something else. One awk for the whole file: a process costs
# 30-100 ms in Git Bash on Windows, and a process per target made one selection take seconds.
list_dockerfiles() {
  targets=$(list_targets) || exit 2
  TARGETS=$targets awk '
    BEGIN { count = split(ENVIRON["TARGETS"], order, "\n") }
    /^target "/ { name = $0; sub(/^target "/, "", name); sub(/".*$/, "", name); next }
    /^}/ { name = "" }
    name != "" && /^[ \t]*dockerfile[ \t]*=/ { value = $0; sub(/^[^"]*"/, "", value); sub(/".*$/, "", value); files[name] = value }
    name != "" && /^[ \t]*context[ \t]*=/ && $0 !~ /"\."/ { foreign[name] = 1 }
    END { for (i = 1; i <= count; i++) if (order[i] != "") print order[i], (order[i] in foreign) ? "!context" : files[order[i]] }
  ' "$BAKE"
}

# Parses all named Dockerfiles: continued lines are joined; COPY/ADD without --from are sources; not understood: code 3.
# Every output line is "<Dockerfile> <source>".
parse_dockerfiles() {
  awk '
    function bad(message) { printf "ci-image-targets: %s: %s\n", file, message > "/dev/stderr"; failed = 1; exit 3 }
    function emit(path, prefix) {
      sub(/^\.\//, "", path)
      if (path == "." || path == "") { print file, "*"; return }
      if (prefix) { print file, path "*"; return }
      sub(/\/+$/, "", path)
      print file, path
    }
    # The first wildcard character (*, ?, [): the path before it is a prefix, like everything under it.
    function glob_start(token,    i, c) {
      for (i = 1; i <= length(token); i++) { c = substr(token, i, 1); if (c == "*" || c == "?" || c == "[") return i }
      return 0
    }
    function instruction(text,    count, i, word, words, first, token, type, cut) {
      sub(/^[ \t]+/, "", text)
      if (text == "" || text ~ /^#/) return
      count = split(text, words, /[ \t]+/)
      word = toupper(words[1])
      for (i = 2; i <= count; i++) if (words[i] ~ /^<</) bad("heredoc in a Dockerfile is not supported")
      if (word == "ONBUILD") bad("ONBUILD is not supported")
      if (word == "RUN") {
        for (i = 2; i <= count; i++) {
          if (words[i] !~ /^--mount=/) continue
          type = words[i]
          if (type !~ /type=(cache|secret|tmpfs|ssh)(,|$)/) bad("RUN --mount of type bind reads context files outside COPY")
        }
        return
      }
      if (word != "COPY" && word != "ADD") return
      first = 0
      for (i = 2; i <= count; i++) {
        token = words[i]
        if (token ~ /^--from=/) return
        if (token ~ /^--/) continue
        if (!first) first = i
      }
      if (!first) bad("COPY without sources")
      if (words[first] ~ /^\[/) bad("the JSON form of COPY/ADD is not supported")
      if (count - first < 1) bad("COPY without a destination")
      for (i = first; i < count; i++) {
        token = words[i]
        if (token ~ /\$/) bad("a variable in the path of COPY: " token)
        if (token ~ /^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//) bad("ADD from a URL: " token)
        cut = glob_start(token)
        if (cut) emit(substr(token, 1, cut - 1), 1)
        else emit(token, 0)
      }
    }
    FNR == 1 {
      if (pending != "") instruction(pending)
      pending = ""
      file = FILENAME
    }
    {
      line = $0
      sub(/\r$/, "", line)
      if (pending != "" && line ~ /^[ \t]*#/) next
      if (line ~ /\\[ \t]*$/) { sub(/\\[ \t]*$/, "", line); pending = pending line " "; next }
      instruction(pending line)
      pending = ""
    }
    END { if (!failed && pending != "") instruction(pending) }
  ' "$@"
}

# Dependencies of all targets, as "<target> <path>": the Dockerfile itself, the bake file, .dockerignore and the sources of
# COPY/ADD. With an argument, of that one target.
list_deps() {
  only=${1:-}
  pairs=$(list_dockerfiles) || exit 2
  chosen=
  set --
  while read -r target dockerfile; do
    if [ -n "$only" ] && [ "$target" != "$only" ]; then continue; fi
    [ -n "$target" ] || continue
    [ -n "$dockerfile" ] || fail "target '$target' has no dockerfile in $BAKE"
    [ "$dockerfile" != '!context' ] || fail "target '$target': the context is not \".\""
    [ -f "$ROOT/$dockerfile" ] || fail "target '$target': no $dockerfile"
    chosen="$chosen$target $dockerfile
"
    set -- "$@" "$dockerfile"
  done <<PAIRS
$pairs
PAIRS
  if [ $# -eq 0 ]; then
    [ -z "$only" ] || fail "target '$only' has no dockerfile in $BAKE"
    return 0
  fi
  sources=$(cd "$ROOT" && parse_dockerfiles "$@") || exit 2
  CHOSEN=$chosen SOURCES=$sources awk '
    BEGIN {
      source_count = split(ENVIRON["SOURCES"], sources, "\n")
      count = split(ENVIRON["CHOSEN"], chosen, "\n")
      for (i = 1; i <= count; i++) {
        if (chosen[i] == "") continue
        split(chosen[i], pair, " ")
        print pair[1], pair[2]
        print pair[1], "docker-bake.hcl"
        print pair[1], ".dockerignore"
        prefix = pair[2] " "
        for (j = 1; j <= source_count; j++)
          if (index(sources[j], prefix) == 1) print pair[1], substr(sources[j], length(prefix) + 1)
      }
    }
  '
}

# Targets touched by at least one file from stdin.
select_from_files() {
  deps=$(list_deps) || exit 2
  DEPS=$deps awk '
    BEGIN {
      count = split(ENVIRON["DEPS"], lines, "\n")
      for (i = 1; i <= count; i++) {
        cut = index(lines[i], " ")
        names[i] = substr(lines[i], 1, cut - 1)
        paths[i] = substr(lines[i], cut + 1)
        if (i == 1 || names[i] != names[i - 1]) order[++targets] = names[i]
      }
    }
    $0 == "" { next }
    {
      for (i = 1; i <= count; i++) {
        if (names[i] in found || paths[i] == "") continue
        dep = paths[i]
        if (dep ~ /\*$/) { if (index($0, substr(dep, 1, length(dep) - 1)) == 1) found[names[i]] = 1 }
        else if ($0 == dep || index($0, dep "/") == 1) found[names[i]] = 1
      }
    }
    END { for (i = 1; i <= targets; i++) if (order[i] in found) print order[i] }
  '
}

command=${1:-}
case "$command" in
  targets)
    list_targets
    ;;
  deps)
    if [ $# -eq 1 ]; then
      list_deps
      exit
    fi
    [ $# -eq 2 ] || fail "usage: deps [<target>]"
    deps=$(list_deps "$2") || exit 2
    printf '%s\n' "$deps" | cut -d ' ' -f 2-
    ;;
  check)
    targets=$(list_targets)
    [ -n "$targets" ] || fail "the group default has no targets"
    list_deps >/dev/null
    echo "ci-image-targets: $(echo "$targets" | wc -l | tr -d ' ') targets parsed"
    ;;
  select)
    [ $# -ge 2 ] || fail "usage: select <base> [head] | select -"
    if [ "$2" = - ]; then
      select_from_files
      exit 0
    fi
    base=$2
    head=${3:-HEAD}
    case "$base" in
      '' | *[!0]*) ;;
      *) base= ;;
    esac
    if [ -z "$base" ] || ! git -C "$ROOT" cat-file -e "$base^{commit}" 2>/dev/null; then
      echo "ci-image-targets: base '${2}' is unknown, all images are built" >&2
      list_targets
      exit 0
    fi
    # --no-renames: a moved file gives both the old and the new path, so the image it left is built too.
    # A failed git diff is an error, not "nothing changed".
    changed=$(git -C "$ROOT" diff --no-renames --name-only "$base" "$head") || fail "git diff $base $head failed"
    printf '%s\n' "$changed" | select_from_files
    ;;
  *)
    fail "usage: targets | deps [<target>] | select <base> [head] | select - | check"
    ;;
esac
