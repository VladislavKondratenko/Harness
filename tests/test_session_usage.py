import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "tools"))

import session_usage  # noqa: E402


def answer(identifier, *blocks, read=100):
    usage = {"input_tokens": 1, "cache_creation_input_tokens": 10, "cache_read_input_tokens": read, "output_tokens": 5}
    return {"type": "assistant", "message": {"id": identifier, "model": "m", "usage": usage, "content": list(blocks)}}


def call(identifier, name, **given):
    return {"type": "tool_use", "id": identifier, "name": name, "input": given}


class SessionUsageTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)

    def collect(self, records, name="session.jsonl"):
        file = self.root / name
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text("\n".join(json.dumps(record, separators=(",", ":")) for record in records), encoding="utf-8")
        return session_usage.collect_file(file)

    def test_answer_written_in_several_lines_counts_once(self):
        usage = self.collect([answer("a", call("1", "Read")), answer("a", call("2", "Read"))])
        self.assertEqual(5, usage.tokens["m"]["output"])
        self.assertEqual(2, usage.calls["Read"])
        self.assertEqual(111, usage.peak)

    def test_unused_mcp_server_is_visible(self):
        offered = {"type": "attachment", "attachment": {"type": "deferred_tools_delta", "addedNames": ["mcp__idle__run", "Read"]}}
        usage = self.collect([offered, answer("a", call("1", "mcp__busy__run"))])
        self.assertEqual({"idle", "busy"}, set(usage.offered))
        self.assertEqual(1, usage.calls["mcp__busy__run"])

    def test_large_result_belongs_to_its_tool(self):
        result = {"type": "tool_result", "tool_use_id": "1", "content": [{"type": "text", "text": "x" * 20_000}]}
        usage = self.collect([answer("a", call("1", "Bash")), {"type": "user", "message": {"content": [result]}}])
        self.assertEqual((20_000, 1), (usage.results["Bash"], usage.big["Bash"]))

    def test_oversized_agent_is_counted(self):
        usage = self.collect([answer("a", read=250_000)], "s/subagents/agent.jsonl")
        self.assertEqual((0, 1, 1), (usage.sessions, usage.agents, usage.longest["context over 200k"]))

    def collect_worker(self, *calls):
        folder = self.root / "s" / "subagents"
        folder.mkdir(parents=True, exist_ok=True)
        (folder / "agent.meta.json").write_text('{"agentType":"shop-implementer"}', encoding="utf-8")
        return self.collect([answer("a", *calls)], "s/subagents/agent.jsonl").longest

    def test_worker_without_rules_is_counted(self):
        supplement = call("1", "Read", file_path="docs/engineering/local/code-style-csharp.md")
        self.assertEqual(1, self.collect_worker(supplement)["that opened no rules file"])

    def test_worker_with_rules_is_not_counted(self):
        rules = call("1", "Read", file_path="docs\\engineering\\code-style-csharp.md")
        counts = self.collect_worker(rules)
        self.assertEqual((1, 0), (counts["that must read the rules"], counts["that opened no rules file"]))

    def test_only_whole_read_of_saved_output_is_counted(self):
        saved = "logs/tool-results/b1.txt"
        counts = self.collect_worker(call("1", "Read", file_path=saved), call("2", "Read", file_path=saved, limit=50))
        self.assertEqual(1, counts["whole reads of saved command output"])

    def test_finds_project_and_its_worktrees_only(self):
        for name in ["D--Shop", "D--Shop--claude-worktrees-a", "D--Shopping"]:
            (self.root / name).mkdir()
            (self.root / name / "s.jsonl").write_text("", encoding="utf-8")
        found = {file.parent.name for file in session_usage.find_logs("D" + ":/Shop", self.root, 1)}
        self.assertEqual({"D--Shop", "D--Shop--claude-worktrees-a"}, found)

    def test_verdict_depends_on_approval_and_use(self):
        verdicts = {session_usage.judge("a", calls, approved) for calls in (0, 1) for approved in (None, [], ["a"])}
        self.assertEqual(5, len(verdicts))


if __name__ == "__main__":
    unittest.main()
