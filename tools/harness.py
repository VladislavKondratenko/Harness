"""Syncs core/ with the connected projects. Python 3.12+ standard library only."""

import argparse
import difflib
import hashlib
import json
import re
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LOCK_PATH = ".claude/harness.lock.json"
PLACEHOLDER = re.compile(r"@@([A-Za-z]+)@@")
# Where the harness lives in a project: new edits are looked for under these paths.
HARNESS_PATHS = [".claude", ".githooks", ".editorconfig", "CLAUDE.md", "docs/engineering", "tools"]
SKIPPED_DIRS = {"bin", "obj", "__pycache__", "node_modules"}
# apply never touches these states by itself: the project file has something the core lacks.
BLOCKED = {"modified", "diverged", "removed-modified"}


class HarnessError(Exception):
    """An error shown to the user without a stack trace."""


@dataclass(frozen=True)
class Project:
    name: str
    root: Path
    variables: dict
    modules: list
    exclude: set
    source: str = "HEAD"
    collected: str = ""


@dataclass(frozen=True)
class Item:
    path: str
    state: str
    content: str | None


def load_projects(registry: Path) -> dict:
    if not registry.exists():
        raise HarnessError(
            f"{registry.name} is missing: copy .claude/skills/harness-connect-project/projects.example.json"
        )
    data = json.loads(registry.read_text(encoding="utf-8"))
    return {
        name: Project(
            name,
            Path(raw["path"]),
            raw["vars"],
            raw["modules"],
            set(raw.get("exclude", [])),
            raw.get("source", "HEAD"),
            raw.get("collected", ""),
        )
        for name, raw in data["projects"].items()
    }


def substitute(text: str, variables: dict, source: str) -> str:
    def replace(match: re.Match) -> str:
        key = match[1]
        if key not in variables:
            raise HarnessError(f"{source}: unknown variable @@{key}@@")
        return variables[key]

    return PLACEHOLDER.sub(replace, text)


def target_path(relative: Path, variables: dict) -> str:
    # `dot-claude` instead of `.claude`: otherwise Claude Code would load the templates as this repository's skills.
    parts = ["." + part[4:] if part.startswith("dot-") else part for part in relative.parts]
    return substitute("/".join(parts), variables, str(relative))


def is_excluded(path: str, project: Project) -> bool:
    """An entry ending with `/` excludes the whole folder."""
    return any(path == entry or entry.endswith("/") and path.startswith(entry) for entry in project.exclude)


def render(core: Path, project: Project, kind: str) -> dict:
    """Returns {path in the project: text} for sync or seed of all the project's modules."""
    result = {}
    for module in project.modules:
        if not (core / module).is_dir():
            raise HarnessError(f"{project.name}: no module core/{module}")
        base = core / module / kind
        for file in sorted(base.rglob("*")):
            relative = file.relative_to(base)
            if not file.is_file() or SKIPPED_DIRS & set(relative.parts):
                continue
            path = target_path(relative, project.variables)
            if is_excluded(path, project):
                continue
            if path in result:
                raise HarnessError(f"{path}: the file is in two modules")
            result[path] = substitute(read(file), project.variables, str(relative))
    return result


def read(file: Path) -> str:
    return file.read_bytes().decode("utf-8").replace("\r\n", "\n")


def digest(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def load_lock(root: Path) -> dict:
    file = root / LOCK_PATH
    return json.loads(read(file))["files"] if file.exists() else {}


def classify(current: str | None, wanted: str, locked: str | None) -> str:
    if current is None:
        return "deleted" if locked else "new"
    if current == wanted:
        return "current"
    if locked is None:
        return "diverged"
    return "outdated" if digest(current) == locked else "modified"


def inspect(core: Path, project: Project, root: Path) -> list:
    if not root.is_dir():
        raise HarnessError(f"{project.name}: no folder {root}")
    lock = load_lock(root)
    wanted = render(core, project, "sync")
    items = []
    for path, content in wanted.items():
        file = root / path
        current = read(file) if file.exists() else None
        items.append(Item(path, classify(current, content, lock.get(path)), content))
    for path in sorted(set(lock) - set(wanted)):
        file = root / path
        if file.exists() and not is_excluded(path, project):
            same = digest(read(file)) == lock[path]
            items.append(Item(path, "removed" if same else "removed-modified", None))
    return items


def write(file: Path, content: str) -> None:
    crlf = file.exists() and b"\r\n" in file.read_bytes()
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_bytes((content.replace("\n", "\r\n") if crlf else content).encode("utf-8"))


def dirty_paths(root: Path) -> set:
    command = ["git", "-C", str(root), "-c", "core.quotePath=false", "status", "--porcelain", "-z", "-uall", "--no-renames"]
    result = subprocess.run(command, capture_output=True)
    if result.returncode:
        raise HarnessError(f"{root}: not a git repository")
    return {entry[3:] for entry in result.stdout.decode("utf-8").split("\0") if entry}


def apply(core: Path, project: Project, root: Path, take_core: set, dry_run: bool) -> list:
    """Updates the project's files. Returns the skipped ones: they must be merged by hand first."""
    items = inspect(core, project, root)
    unknown = take_core - {item.path for item in items}
    if unknown:
        raise HarnessError(f"--take-core: the core does not manage {', '.join(sorted(unknown))}")
    skipped = [item for item in items if item.state in BLOCKED and item.path not in take_core]
    changed = [item for item in items if item.state != "current" and item not in skipped]
    dirty = dirty_paths(root) & {item.path for item in changed}
    if dirty:
        raise HarnessError(f"{project.name}: uncommitted changes in {', '.join(sorted(dirty))}")
    if dry_run:
        return skipped
    lock = load_lock(root)
    for item in changed:
        if item.content is None:
            (root / item.path).unlink()
        else:
            write(root / item.path, item.content)
    untouched = {item.path for item in skipped}
    entries = {item.path: digest(item.content) for item in items if item.content is not None and item.path not in untouched}
    entries |= {path: lock[path] for path in untouched if path in lock}
    text = json.dumps({"files": dict(sorted(entries.items()))}, indent=2, ensure_ascii=False)
    write(root / LOCK_PATH, text + "\n")
    return skipped


def seed(core: Path, project: Project, root: Path) -> list:
    """Creates seed files the project does not have yet; never touches existing ones."""
    created = []
    for path, content in render(core, project, "seed").items():
        if not (root / path).exists():
            write(root / path, content)
            created.append(path)
    return created


def list_news(project: Project) -> str:
    """Commits to the project's harness since the last collection (the registry's collected field)."""
    span = f"{project.collected}..{project.source}" if project.collected else project.source
    command = ["git", "-C", str(project.root), "log", "--no-merges", "--date=short", "--stat=100", "--format=%n%h %cd %s"]
    result = subprocess.run([*command, span, "--", *HARNESS_PATHS], capture_output=True)
    if result.returncode:
        raise HarnessError(f"{project.name}: {result.stderr.decode('utf-8', 'replace').strip()}")
    return result.stdout.decode("utf-8", "replace").strip()


def print_items(project: Project, items: list, verbose: bool) -> None:
    counts = {}
    for item in items:
        counts[item.state] = counts.get(item.state, 0) + 1
    print(f"{project.name}: " + ", ".join(f"{state} {count}" for state, count in sorted(counts.items())))
    for item in items:
        if verbose and item.state != "current":
            print(f"  {item.state:<17}{item.path}")


def print_diff(root: Path, items: list, paths: list) -> None:
    for item in items:
        if item.state == "current" or (paths and item.path not in paths):
            continue
        file = root / item.path
        current = read(file) if file.exists() else ""
        before, after = current.splitlines(), (item.content or "").splitlines()
        print("\n".join(difflib.unified_diff(before, after, f"project/{item.path}", f"core/{item.path}", lineterm="")))


def parse_arguments(arguments: list) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    status = commands.add_parser("status", help="file states in the projects")
    status.add_argument("projects", nargs="*")
    status.add_argument("-v", "--verbose", action="store_true")
    news = commands.add_parser("news", help="new commits to the projects' harness")
    news.add_argument("projects", nargs="*")
    diff = commands.add_parser("diff", help="difference between the project and the core")
    diff.add_argument("projects", nargs=1)
    diff.add_argument("paths", nargs="*")
    update = commands.add_parser("apply", help="update the projects from the core")
    update.add_argument("projects", nargs="+")
    update.add_argument("--take-core", action="append", default=[], metavar="PATH", help="replace the project's version")
    update.add_argument("--dry-run", action="store_true")
    starter = commands.add_parser("seed", help="create missing seed files")
    starter.add_argument("projects", nargs=1)
    for command in (status, diff, update, starter):
        command.add_argument("--into", type=Path, help="a worktree of the project instead of its main folder")
    return parser.parse_args(arguments)


def run(options: argparse.Namespace, projects: dict, core: Path) -> int:
    names = options.projects or list(projects)
    unknown = [name for name in names if name not in projects]
    if unknown:
        raise HarnessError(f"Unknown project: {', '.join(unknown)}")
    if options.command == "news":
        for name in names:
            print(f"== {name}: {list_news(projects[name]) or 'nothing new'}\n")
        return 0
    if options.into and len(names) > 1:
        raise HarnessError("--into works for one project only")
    blocked = False
    for project in (projects[name] for name in names):
        root = options.into or project.root
        if options.command == "status":
            print_items(project, inspect(core, project, root), options.verbose)
        elif options.command == "diff":
            print_diff(root, inspect(core, project, root), options.paths)
        elif options.command == "seed":
            print("\n".join(seed(core, project, root)) or "all seed files already exist")
        else:
            skipped = apply(core, project, root, set(options.take_core), options.dry_run)
            print_items(project, inspect(core, project, root), True)
            if skipped:
                print(f"{project.name}: skipped {len(skipped)}, merge them first (skill harness-collect)")
            blocked = blocked or bool(skipped)
    return 2 if blocked else 0


def main() -> int:
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(encoding="utf-8")
    options = parse_arguments(sys.argv[1:])
    try:
        return run(options, load_projects(ROOT / "projects.local.json"), ROOT / "core")
    except HarnessError as error:
        print(f"harness: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
