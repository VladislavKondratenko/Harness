"""Renders the whole core as a fictional project into an empty folder: core checks only work in a rendered project."""

import sys
from pathlib import Path

import harness

EXAMPLE = harness.ROOT / ".claude/skills/harness-connect-project/projects.example.json"


def render_example(target: Path) -> None:
    if target.exists() and any(target.iterdir()):
        raise harness.HarnessError(f"{target}: the folder is not empty")
    core = harness.ROOT / "core"
    variables = harness.load_projects(EXAMPLE)["shop"].variables
    modules = sorted(path.name for path in core.iterdir() if path.is_dir())
    project = harness.Project("shop", target, variables, modules, set())
    for kind in ("sync", "seed"):
        for path, content in harness.render(core, project, kind).items():
            harness.write(target / path, content)


if __name__ == "__main__":
    render_example(Path(sys.argv[1]))
