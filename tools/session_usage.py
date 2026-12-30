"""Куди йдуть токени й які MCP справді потрібні: зведення журналів Claude Code для проєктів реєстру.

Друкує лише лічильники: тексту розмов, команд і файлів у виводі немає.
"""

import argparse
import json
import re
import sys
import time
from collections import Counter, defaultdict
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REGISTRY = ROOT / "projects.local.json"
LOGS = Path.home() / ".claude" / "projects"
TOKEN_KINDS = {
    "вхід": "input_tokens",
    "запис у кеш": "cache_creation_input_tokens",
    "читання кешу": "cache_read_input_tokens",
    "вихід": "output_tokens",
}
# Журнал містить копії запитів на сотні мегабайтів; решту рядків відкидаємо до розбору JSON.
NEEDED = (b'"type":"assistant"', b'"type":"user"', b'"deferred_tools_delta"')
BIG_RESULT = 12_000


@dataclass
class Usage:
    sessions: int = 0
    agents: int = 0
    tokens: dict = field(default_factory=lambda: defaultdict(Counter))
    calls: Counter = field(default_factory=Counter)
    offered: Counter = field(default_factory=Counter)
    results: Counter = field(default_factory=Counter)
    big: Counter = field(default_factory=Counter)
    peak: int = 0
    longest: Counter = field(default_factory=Counter)

    def merge(self, other: "Usage") -> None:
        self.sessions += other.sessions
        self.agents += other.agents
        for model, counts in other.tokens.items():
            self.tokens[model].update(counts)
        for name in ("calls", "offered", "results", "big", "longest"):
            getattr(self, name).update(getattr(other, name))
        self.peak = max(self.peak, other.peak)


def server_of(tool: str) -> str:
    return tool.split("__")[1] if tool.startswith("mcp__") and tool.count("__") >= 2 else ""


def result_size(content) -> int:
    if isinstance(content, str):
        return len(content)
    return sum(len(part.get("text", "")) for part in content or [] if isinstance(part, dict))


def read_records(file: Path):
    with file.open("rb") as stream:
        for line in stream:
            if any(mark in line for mark in NEEDED):
                try:
                    yield json.loads(line)
                except json.JSONDecodeError:
                    continue


def collect_file(file: Path) -> Usage:
    usage = Usage()
    is_agent = "subagents" in file.parts
    usage.sessions, usage.agents = int(not is_agent), int(is_agent)
    # Одну відповідь моделі журнал пише кількома рядками з тим самим usage.
    messages, tools, offered = {}, {}, set()
    for record in read_records(file):
        attachment = record.get("attachment") or {}
        offered.update(filter(None, map(server_of, attachment.get("addedNames") or [])))
        message = record.get("message") or {}
        if record.get("type") == "assistant" and message.get("usage"):
            messages[message.get("id")] = (message.get("model", "?"), message["usage"])
        content = message.get("content")
        for block in content if isinstance(content, list) else []:
            if block.get("type") == "tool_use":
                tools[block["id"]] = block["name"]
            elif block.get("type") == "tool_result":
                tool, size = tools.get(block.get("tool_use_id"), "?"), result_size(block.get("content"))
                usage.results[tool] += size
                usage.big[tool] += int(size > BIG_RESULT)
    for model, counts in messages.values():
        usage.tokens[model].update({kind: counts.get(key) or 0 for kind, key in TOKEN_KINDS.items()})
        context = sum(counts.get(key) or 0 for key in list(TOKEN_KINDS.values())[:3])
        usage.peak = max(usage.peak, context)
    if is_agent:
        usage.longest["понад 60 викликів"] += int(len(messages) > 60)
        usage.longest["контекст понад 200k"] += int(usage.peak > 200_000)
    usage.calls.update(tools.values())
    servers = {server_of(tool) for tool in tools.values()} - {""}
    usage.offered.update(offered | servers)
    return usage


def find_logs(project_path: str, logs: Path, days: int) -> list:
    name = re.sub(r"[^A-Za-z0-9]", "-", project_path.rstrip("/"))
    name = name.replace("---", "--")
    border = time.time() - days * 86400
    folders = [path for path in logs.iterdir() if path.name == name or path.name.startswith(name + "--")]
    return [file for folder in folders for file in folder.rglob("*.jsonl") if file.stat().st_mtime > border]


def print_usage(name: str, usage: Usage, approved: list | None) -> None:
    print(f"== {name}: сесій {usage.sessions}, агентів {usage.agents}, найбільший контекст {usage.peak // 1000}k")
    for model, counts in sorted(usage.tokens.items(), key=lambda pair: -sum(pair[1].values())):
        if sum(counts.values()):
            print(f"  {model}: " + ", ".join(f"{kind} {counts[kind] / 1e6:.1f}M" for kind in TOKEN_KINDS))
    for label, count in usage.longest.items():
        if count:
            print(f"  агентів {label}: {count}")
    print("  вивід інструментів (млн символів, з них завеликих відповідей):")
    for tool, size in usage.results.most_common(5):
        print(f"    {tool}: {size / 1e6:.1f}, {usage.big[tool]}")
    print("  MCP (журналів, де доступний; викликів; рішення):")
    used = Counter()
    for tool, count in usage.calls.items():
        used[server_of(tool)] += count
    for server in sorted(usage.offered, key=lambda item: (-used[item], item)):
        print(f"    {server}: {usage.offered[server]}; {used[server]}; {judge(server, used[server], approved)}")


def judge(server: str, calls: int, approved: list | None) -> str:
    if approved is None:
        return "перелік не затверджено"
    if server in approved:
        return "затверджено" if calls else "затверджено, але не використано"
    return "НЕ затверджено, а використано" if calls else "зайвий"


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("projects", nargs="*")
    parser.add_argument("--days", type=int, default=7)
    options = parser.parse_args()
    projects = json.loads(REGISTRY.read_text(encoding="utf-8"))["projects"]
    for name in options.projects or projects:
        total = Usage()
        files = find_logs(projects[name]["path"], LOGS, options.days)
        with ProcessPoolExecutor(max_workers=4) as pool:
            for usage in pool.map(collect_file, files, chunksize=4):
                total.merge(usage)
        print_usage(name, total, projects[name].get("mcp"))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
