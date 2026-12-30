"""Looks for private content in what becomes public: project names, paths, addresses, secrets."""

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
    "local IP address": re.compile(r"\b(?:10\.\d+|192\.168|172\.(?:1[6-9]|2\d|3[01]))\.\d+\.\d+\b"),
    "Windows path": re.compile(r"(?<![A-Za-z])[A-Z]:[\\/]+\w"),
    "home folder": re.compile(r"(?<![\w.])/(?:home|Users)/\w+"),
    "secret": re.compile(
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
        # Left word boundary only: otherwise `Name` misses inflected and compound names. `@` is part of a @@variable@@.
        patterns["private name"] = re.compile(r"(?<![\w@])(?:" + "|".join(map(re.escape, terms)) + ")")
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
    """Files that are or may get into git: ignored ones do not count."""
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
    """All versions of all files in one git process: one process per file would take minutes."""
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
    """All commits of all branches: messages, authors and every version of every file."""
    log = decode(git(root, "log", "--all", "--format=%h %ae %ce%n%B"))
    findings = scan_text("commit history", log, patterns)
    for sha, path, content in read_blobs(root):
        findings += scan_text(f"{sha[:8]} {path}", path + "\n" + content, patterns)
    return findings


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--staged", action="store_true", help="only what goes into the commit")
    mode.add_argument("--message", type=Path, help="file with the commit message")
    mode.add_argument("--history", action="store_true", help="working tree and the whole history, before a push")
    options = parser.parse_args()
    terms = load_terms(REGISTRY)
    patterns = build_patterns(terms)
    if options.message:
        findings = scan_text("message", options.message.read_text(encoding="utf-8"), patterns)
    elif options.staged:
        findings = scan_staged(ROOT, patterns)
    else:
        findings = scan_tree(ROOT, patterns)
        if options.history:
            findings += scan_history(ROOT, patterns)
    print("\n".join(findings) or "Nothing private found.")
    if not terms:
        print("Warning: no projects.local.json, project names were not checked.")
    return 1 if findings else 0


if __name__ == "__main__":
    raise SystemExit(main())
