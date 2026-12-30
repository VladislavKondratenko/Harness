import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

import harness  # noqa: E402
import private_scan  # noqa: E402

VARIABLES = {"prefix": "shop", "Project": "Shop", "PREFIX": "SHOP", "solution": "Shop.slnx", "branch": "main"}


class SyncTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.core = Path(folder.name) / "core"
        self.root = Path(folder.name) / "shop"
        self.root.mkdir()
        self.git("init", "-q")
        self.project = harness.Project("shop", self.root, VARIABLES, ["base"], set())
        self.put_core("sync/docs/rules.md", "Rules of @@Project@@\n")

    def git(self, *arguments):
        identity = ["-c", "user.name=test", "-c", "user.email=test@example.com"]
        subprocess.run(["git", "-C", str(self.root), *identity, *arguments], check=True, capture_output=True)

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-qm", "save")

    def put_core(self, path, text):
        harness.write(self.core / "base" / path, text)

    def apply(self, take_core=(), dry_run=False):
        return harness.apply(self.core, self.project, self.root, set(take_core), dry_run)

    def states(self):
        return {item.path: item.state for item in harness.inspect(self.core, self.project, self.root)}

    def text(self, path="docs/rules.md"):
        return harness.read(self.root / path)

    def test_writes_file_with_substituted_name_and_text(self):
        self.put_core("sync/dot-claude/agents/@@prefix@@-writer.md", "@@PREFIX@@_KEY\n")
        self.apply()
        self.assertEqual("Rules of Shop\n", self.text())
        self.assertEqual("SHOP_KEY\n", self.text(".claude/agents/shop-writer.md"))
        self.assertEqual({"current"}, set(self.states().values()))

    def test_excluded_folder_is_not_managed(self):
        self.put_core("sync/tools/check.sh", "true\n")
        self.project.exclude.add("tools/")
        self.apply()
        self.assertEqual({"docs/rules.md"}, set(self.states()))

    def test_unknown_variable_is_an_error(self):
        self.put_core("sync/bad.md", "@@Missing@@")
        with self.assertRaises(harness.HarnessError):
            self.states()

    def test_core_change_updates_untouched_file(self):
        self.apply()
        self.commit()
        self.put_core("sync/docs/rules.md", "New\n")
        self.assertEqual("outdated", self.states()["docs/rules.md"])
        self.assertEqual([], self.apply())
        self.assertEqual("New\n", self.text())

    def test_project_change_is_never_overwritten(self):
        self.apply()
        harness.write(self.root / "docs/rules.md", "Own edit\n")
        self.commit()
        self.put_core("sync/docs/rules.md", "New\n")
        for _ in range(2):
            self.assertEqual(["modified"], [item.state for item in self.apply()])
            self.assertEqual("Own edit\n", self.text())

    def test_existing_file_waits_for_explicit_choice(self):
        harness.write(self.root / "docs/rules.md", "Before harness\n")
        self.commit()
        self.assertEqual(["diverged"], [item.state for item in self.apply()])
        self.assertEqual("Before harness\n", self.text())
        self.assertEqual([], self.apply(["docs/rules.md"]))
        self.assertEqual("Rules of Shop\n", self.text())

    def test_uncommitted_change_stops_apply_even_when_core_is_chosen(self):
        harness.write(self.root / "docs/rules.md", "Not committed\n")
        with self.assertRaises(harness.HarnessError):
            self.apply(["docs/rules.md"])
        self.assertEqual("Not committed\n", self.text())

    def test_removed_core_file_is_deleted_only_when_untouched(self):
        self.put_core("sync/old.md", "Old\n")
        self.put_core("sync/kept.md", "Kept\n")
        self.apply()
        harness.write(self.root / "kept.md", "Own edit\n")
        self.commit()
        (self.core / "base/sync/old.md").unlink()
        (self.core / "base/sync/kept.md").unlink()
        self.assertEqual(["removed-modified"], [item.state for item in self.apply()])
        self.assertFalse((self.root / "old.md").exists())
        self.assertEqual("Own edit\n", self.text("kept.md"))

    def test_dry_run_changes_nothing(self):
        self.apply(dry_run=True)
        self.assertFalse((self.root / "docs").exists())
        self.assertFalse((self.root / harness.LOCK_PATH).exists())

    def test_line_endings_do_not_count_and_are_kept(self):
        self.apply()
        (self.root / "docs/rules.md").write_bytes(b"Rules of Shop\r\n")
        self.assertEqual("current", self.states()["docs/rules.md"])
        self.commit()
        self.put_core("sync/docs/rules.md", "New\n")
        self.apply()
        self.assertEqual(b"New\r\n", (self.root / "docs/rules.md").read_bytes())

    def test_seed_never_touches_existing_file(self):
        self.put_core("seed/CLAUDE.md", "Template\n")
        self.put_core("seed/other.md", "Template\n")
        harness.write(self.root / "CLAUDE.md", "Own\n")
        self.assertEqual(["other.md"], harness.seed(self.core, self.project, self.root))
        self.assertEqual("Own\n", self.text("CLAUDE.md"))

    def test_same_file_in_two_modules_is_an_error(self):
        harness.write(self.core / "web/sync/docs/rules.md", "Twice\n")
        self.project.modules.append("web")
        with self.assertRaises(harness.HarnessError):
            self.states()


class RealCoreTests(unittest.TestCase):
    def test_every_module_renders_together(self):
        modules = sorted(path.name for path in (ROOT / "core").iterdir() if path.is_dir())
        project = harness.Project("shop", ROOT, VARIABLES, modules, set())
        for kind in ("sync", "seed"):
            for path, text in harness.render(ROOT / "core", project, kind).items():
                with self.subTest(path=path):
                    self.assertTrue(text.endswith("\n"), "no trailing newline")

    def test_agents_and_skills_have_readable_frontmatter(self):
        files = [*ROOT.glob("core/*/sync/dot-claude/**/*.md"), *ROOT.glob(".claude/**/*.md")]
        files = [file for file in files if file.name == "SKILL.md" or file.parent.name == "agents"]
        self.assertGreater(len(files), 20)
        for file in files:
            with self.subTest(file=file.relative_to(ROOT).as_posix()):
                header = harness.read(file).split("---\n")[1]
                keys = {}
                for line in header.splitlines():
                    self.assertRegex(line, r"^[a-z-]+: \S", "each key on one line")
                    key, value = line.split(": ", 1)
                    self.assertTrue(value[0] in "\"'" or ": " not in value, f"{key}: an unquoted colon breaks YAML")
                    keys[key] = value
                required = {"name", "description"}
                if file.parent.name == "agents":
                    required |= {"model", "effort", "tools"}
                self.assertLessEqual(required, set(keys))
                self.assertIn(keys["name"], (file.stem, file.parent.name))

    def test_example_registry_loads(self):
        example = ROOT / ".claude/skills/harness-connect-project/projects.example.json"
        project = harness.load_projects(example)["shop"]
        self.assertEqual(set(VARIABLES), set(project.variables))
        self.assertTrue(all((ROOT / "core" / module).is_dir() for module in project.modules))


class PrivateScanTests(unittest.TestCase):
    def find(self, text, terms=("Acme",)):
        return private_scan.scan_text("file", text, private_scan.build_patterns(list(terms)))

    def test_finds_private_content(self):
        samples = ["project Acme", "AcmeOrders", "D:" + "/Work", "/home/" + "user", "gho_" + "a" * 36]
        samples += ["me@corp.io", "host 192.168.1.7"]  # scan:allow
        for sample in samples:
            with self.subTest(sample=sample):
                self.assertEqual(1, len(self.find(sample)))

    def test_ignores_ordinary_content(self):
        for sample in ["@@Project@@.Api", "you@example.com", "http://localhost:80", "crate::home", "MyAcme"]:
            with self.subTest(sample=sample):
                self.assertEqual([], self.find(sample))

    def test_history_keeps_deleted_content(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)

            def git(*arguments):
                identity = ["-c", "user.name=test", "-c", "user.email=test@example.com"]
                subprocess.run(["git", "-C", folder, *identity, *arguments], check=True, capture_output=True)

            git("init", "-q")
            (root / "note.md").write_text("Acme\n", encoding="utf-8")
            (root / "other.md").write_text("clean\n", encoding="utf-8")
            git("add", "-A")
            git("commit", "-qm", "first")
            (root / "note.md").write_text("clean here too\n", encoding="utf-8")
            git("commit", "-qam", "second")
            patterns = private_scan.build_patterns(["Acme"])
            self.assertEqual([], private_scan.scan_tree(root, patterns))
            self.assertEqual(1, len(private_scan.scan_history(root, patterns)))

    def test_terms_come_from_registry(self):
        with tempfile.TemporaryDirectory() as folder:
            registry = Path(folder) / "projects.json"
            data = {"private_terms": ["host"], "projects": {"a": {"private_terms": ["Acme"]}}}
            registry.write_text(json.dumps(data), encoding="utf-8")
            self.assertEqual({"host", "Acme"}, set(private_scan.load_terms(registry)))


if __name__ == "__main__":
    unittest.main()
