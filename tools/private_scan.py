"""Шукає приватне в тому, що стане публічним: назви проєктів, шляхи, адреси, секрети."""

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REGISTRY = ROOT / "projects.local.json"
ALLOW_MARK = "scan:allow"
GENERIC = {
    "email": re.compile(r"\b[\w.+-]+@(?!example\.|anthropic\.com|users\.noreply\.github\.com)[\w-]+\.[a-z]{2,}\b", re.I),
    "локальна IP-адреса": re.compile(r"\b(?:10\.\d+|192\.168|172\.(?:1[6-9]|2\d|3[01]))\.\d+\.\d+\b"),
    "шлях Windows": re.compile(r"(?<![A-Za-z])[A-Z]:[\\/]+\w"),
    "домашня тека": re.compile(r"(?<![\w.])/(?:home|Users)/\w+"),
    "секрет": re.compile(
        r"gh[opsu]_\w{30,}|github_pat_\w{30,}|sk-[\w-]{20,}|AKIA[A-Z0-9]{16}|-----BEGIN [A-Z ]*PRIVATE KEY"
    ),
}


def load_terms(registry: Path) -> list:
    if not registry.exists():
        return []
    data = json.loads(registry.read_text(encoding="utf-8"))
    terms = list(data.get("private_terms", []))
    for project in data["projects"].values():
        terms += project.get("private_terms", [])
    return sorted(set(terms), key=len, reverse=True)


def build_patterns(terms: list) -> dict:
    patterns = dict(GENERIC)
    if terms:
        # Лише ліва межа слова: інакше `Name` не знайде відмінків і складених назв. `@` — частина @@змінної@@.
        patterns["приватна назва"] = re.compile(r"(?<![\w@])(?:" + "|".join(map(re.escape, terms)) + ")")
    return patterns


def scan_text(label: str, text: str, patterns: dict) -> list:
    findings = []
    for number, line in enumerate(text.splitlines(), 1):
        if ALLOW_MARK in line:
            continue
        for name, pattern in patterns.items():
            match = pattern.search(line)
            if match:
                findings.append(f"{label}:{number} {name}: {match[0]}")
    return findings


def git(root: Path, *arguments: str, stdin: bytes | None = None) -> bytes:
    return subprocess.run(["git", "-C", str(root), *arguments], input=stdin, capture_output=True, check=True).stdout


def decode(data: bytes) -> str:
    return data.decode("utf-8", errors="replace")


def scan_tree(root: Path, patterns: dict) -> list:
    """Файли, які є або можуть потрапити в git: ігноровані не рахуються."""
    findings = []
    for path in decode(git(root, "ls-files", "-coz", "--exclude-standard")).split("\0"):
        if path and (root / path).is_file():
            findings += scan_text(path, path + "\n", patterns)
            findings += scan_text(path, decode((root / path).read_bytes()), patterns)
    return findings


def scan_staged(root: Path, patterns: dict) -> list:
    findings = []
    for path in decode(git(root, "diff", "--cached", "--name-only", "-z", "--diff-filter=d")).split("\0"):
        if path:
            findings += scan_text(path, path + "\n", patterns)
            findings += scan_text(path, decode(git(root, "show", f":{path}")), patterns)
    return findings


def read_blobs(root: Path) -> list:
    """Усі версії всіх файлів одним процесом git: окремий на кожен файл тривав би хвилини."""
    listed = [line.partition(" ") for line in decode(git(root, "rev-list", "--objects", "--all")).splitlines()]
    paths = {sha: path for sha, _, path in listed if path}
    output = git(root, "cat-file", "--batch", stdin="\n".join(paths).encode() + b"\n") if paths else b""
    blobs, position = [], 0
    while position < len(output):
        end = output.index(b"\n", position)
        sha, kind, size = output[position:end].decode().split()
        position = end + 1 + int(size)
        if kind == "blob":
            blobs.append((sha, paths[sha], decode(output[end + 1 : position])))
        position += 1
    return blobs


def scan_history(root: Path, patterns: dict) -> list:
    """Усі коміти всіх гілок: повідомлення, автори й кожна версія кожного файлу."""
    log = decode(git(root, "log", "--all", "--format=%h %ae %ce%n%B"))
    findings = scan_text("історія комітів", log, patterns)
    for sha, path, content in read_blobs(root):
        findings += scan_text(f"{sha[:8]} {path}", path + "\n" + content, patterns)
    return findings


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--staged", action="store_true", help="лише те, що піде в коміт")
    mode.add_argument("--message", type=Path, help="файл із повідомленням коміту")
    mode.add_argument("--history", action="store_true", help="робоче дерево й уся історія, перед push")
    options = parser.parse_args()
    terms = load_terms(REGISTRY)
    patterns = build_patterns(terms)
    if options.message:
        findings = scan_text("повідомлення", options.message.read_text(encoding="utf-8"), patterns)
    elif options.staged:
        findings = scan_staged(ROOT, patterns)
    else:
        findings = scan_tree(ROOT, patterns)
        if options.history:
            findings += scan_history(ROOT, patterns)
    print("\n".join(findings) or "Приватного не знайдено.")
    if not terms:
        print("Увага: немає projects.local.json, назви проєктів не перевірялися.")
    return 1 if findings else 0


if __name__ == "__main__":
    raise SystemExit(main())
