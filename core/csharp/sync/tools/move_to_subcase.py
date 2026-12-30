# Керований файл Harness: у проєкті не правити.
"""Переносить файли C# за планом (A2): тека, простір імен (S3) і `using` у всьому рішенні.

План — рядок на файл: «старий шлях», пробіл, «новий шлях» від кореня репозиторію; порожні рядки й рядки
з `#` пропускаються. Корінь простору імен — `RootNamespace` найближчого вгору `.csproj`, інакше — назва цього файлу.
Тіла файлів не змінюються. Кожен файл отримує `using` лише тих нових просторів імен, чиї типи чи розширення він згадує.

Виклик: `python tools/move_to_subcase.py <план> [--dry-run]`.
"""

import os.path
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
NAMESPACE = re.compile(r"^namespace ([\w.]+);", re.MULTILINE)
USING = re.compile(r"^using ([\w.]+);\r?\n", re.MULTILINE)
TYPE = re.compile(r"^[ \t]*(?:\w+ )*(?:class|record struct|record class|record|struct|interface|enum) (\w+)", re.MULTILINE)
DELEGATE = re.compile(r"^[ \t]*(?:\w+ )*delegate [\w<>?,. ]+ (\w+)\(", re.MULTILINE)
EXTENSION = re.compile(r"\bstatic [^=;{}()]*?\b(\w+)(?:<[\w, ]+>)?\(\s*(?:\[[^\]]*\]\s*)?this ", re.MULTILINE)
ROOT_NAMESPACE = re.compile(r"<RootNamespace>([\w.]+)</RootNamespace>")
WORD = re.compile(r"\w+")
ATTRIBUTE_SUFFIX = "Attribute"

type Homes = dict[str, dict[str, set[str]]]


def read_plan(path: Path) -> dict[str, str]:
    rows = (line.split() for line in path.read_text(encoding="utf-8").splitlines())
    return {row[0]: row[1] for row in rows if len(row) >= 2 and not row[0].startswith("#")}


def list_tracked(pattern: str) -> list[str]:
    command = ["git", "-c", "core.quotepath=false", "ls-files", pattern]
    output = subprocess.run(command, cwd=ROOT, capture_output=True, check=True, text=True, encoding="utf-8")
    return [line for line in output.stdout.splitlines() if (ROOT / line).is_file()]


def list_sources() -> list[str]:
    return [path for path in list_tracked("*.cs") if "/Migrations/" not in path]


def find_project(folder: Path) -> Path | None:
    for candidate in (folder, *folder.parents):
        project = next(iter(sorted((ROOT / candidate).glob("*.csproj"))), None)
        if project:
            return project
    return None


def build_namespace(path: str) -> str:
    folder = Path(path).parent
    project = find_project(folder)
    if project is None:
        raise SystemExit(f"[ПЛАН] над {path} немає жодного .csproj")
    declared = ROOT_NAMESPACE.search(project.read_text(encoding="utf-8-sig"))
    root = declared.group(1) if declared else project.stem
    return ".".join([root, *folder.relative_to(project.parent.relative_to(ROOT)).parts])


def list_visible(namespace: str) -> list[str]:
    parts = namespace.split(".")
    return [".".join(parts[: size + 1]) for size in range(len(parts))]


def list_names(text: str) -> set[str]:
    names = set(TYPE.findall(text)) | set(DELEGATE.findall(text)) | set(EXTENSION.findall(text))
    short = {name.removesuffix(ATTRIBUTE_SUFFIX) for name in names if name.endswith(ATTRIBUTE_SUFFIX)}
    return names | short


def check_plan(plan: dict[str, str]) -> list[str]:
    problems = [f"немає файла: {old}" for old in plan if not (ROOT / old).is_file()]
    targets = list(plan.values())
    problems += [f"одна ціль для кількох файлів: {new}" for new in set(targets) if targets.count(new) > 1]
    problems += [f"ціль уже існує: {new}" for new in targets if (ROOT / new).exists() and new not in plan]
    return problems


def list_project_links(plan: dict[str, str]) -> list[str]:
    """Посилання на перенесені файли у `.csproj` інструмент не править, а лише показує."""
    links = []
    for project in list_tracked("*.csproj"):
        text = (ROOT / project).read_text(encoding="utf-8-sig").replace("\\", "/")
        folder = Path(project).parent
        found = [old for old in plan if Path(os.path.relpath(old, folder)).as_posix() in text]
        links += [f"{project} → {old}" for old in found]
    return links


def sort_key(name: str) -> tuple[bool, str]:
    return (name != "System" and not name.startswith("System."), name)


def rewrite(text: str, old: str, new: str, homes: Homes) -> str:
    """`homes` — простір імен до перенесення → назва → куди переїхали її оголошення: `MapToModel` є в кількох маперах."""
    if old != new:
        text = NAMESPACE.sub(f"namespace {new};", text, count=1)
    usings = USING.findall(text)
    visible = [name for name in dict.fromkeys(usings + list_visible(old)) if name in homes]
    if not visible:
        return text

    words = set(WORD.findall(USING.sub("", text)))
    needed = {home for name in visible for word in words & homes[name].keys() for home in homes[name][word]}
    own = set(list_visible(new))
    kept = {name for name in usings if name not in homes}
    wanted = sorted(kept | (needed - own), key=sort_key)
    if set(wanted) == set(usings):
        return text

    ending = "\r\n" if "\r\n" in text else "\n"
    first = USING.search(text)
    start = first.start() if first else 0
    body = USING.sub("", text)
    block = "".join(f"using {name};{ending}" for name in wanted)
    rest = body[start:].lstrip("\r\n")
    return body[:start] + block + (ending if block else "") + rest


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__, file=sys.stderr)
        return 2

    plan = read_plan(Path(sys.argv[1]))
    problems = check_plan(plan)
    if problems:
        print("\n".join(f"[ПЛАН] {problem}" for problem in problems))
        return 1

    texts = {path: (ROOT / path).read_bytes().decode("utf-8") for path in list_sources()}
    spaces = {path: (match.group(1) if (match := NAMESPACE.search(text)) else "") for path, text in texts.items()}
    moved = {path: build_namespace(plan[path]) if path in plan and spaces[path] else spaces[path] for path in texts}
    touched = {spaces[path] for path in plan if spaces.get(path) and spaces[path] != moved[path]}
    homes: Homes = {name: {} for name in touched}
    for path, text in texts.items():
        if spaces[path] in homes:
            for name in list_names(text):
                homes[spaces[path]].setdefault(name, set()).add(moved[path])
    results = {path: rewrite(text, spaces[path], moved[path], homes) for path, text in texts.items()}
    changed = [path for path in texts if results[path] != texts[path] or path in plan]
    print(f"Файлів перенесено: {len(plan)}, змінено: {len(changed)}, просторів імен: {len(touched)}")
    for link in list_project_links(plan):
        print(f"[ПРОЄКТ] виправити вручну: {link}")
    if "--dry-run" in sys.argv:
        return 0

    for path in changed:
        target = ROOT / plan.get(path, path)
        target.parent.mkdir(parents=True, exist_ok=True)
        if path in plan:
            (ROOT / path).unlink()
        target.write_bytes(results[path].encode("utf-8"))
    for folder in sorted({(ROOT / path).parent for path in plan}, key=lambda item: -len(item.parts)):
        while folder.is_dir() and not any(folder.iterdir()):
            folder.rmdir()
            folder = folder.parent
    return 0


if __name__ == "__main__":
    sys.exit(main())
