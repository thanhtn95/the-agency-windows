"""Tests for agency/tools/lib/_sync_tree.py. Run: python3 -m unittest <this file>"""

import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

TOOL = Path(__file__).resolve().parents[3] / "agency/tools/lib/_sync_tree.py"


class SyncTree(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.src, self.dst = self.root / "src", self.root / "dst"
        self.src.mkdir()
        self.dst.mkdir()

    def put(self, base, rel, text="x"):
        path = base / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8", newline="\n")
        return path

    def sync(self, *flags, ok=True, src=None):
        result = subprocess.run(
            [sys.executable, str(TOOL), "-rlpt", *flags, src or f"{self.src}/", f"{self.dst}/"],
            capture_output=True, text=True, encoding="utf-8",
        )
        self.assertEqual(result.returncode == 0, ok, result.stderr)
        return result.stdout

    def tree(self):
        return sorted(p.relative_to(self.dst).as_posix() for p in self.dst.rglob("*") if p.is_file())

    def test_adds_and_updates_but_never_deletes_by_default(self):
        self.put(self.src, "a/new", "new")
        self.put(self.src, "same", "fresh content")
        self.put(self.dst, "same", "old")
        self.put(self.dst, "mine", "keep")
        out = self.sync("--itemize-changes")
        self.assertIn(">f+++++++++ a/new", out)
        self.assertRegex(out, r"(?m)^>f\.s\S+ same$")
        self.assertEqual(self.tree(), ["a/new", "mine", "same"])
        self.assertEqual((self.dst / "same").read_text(), "fresh content")
        self.assertEqual(self.sync("--itemize-changes"), "")

    def test_dry_run_changes_nothing(self):
        self.put(self.src, "d/new")
        self.put(self.dst, "orphan")
        out = self.sync("--dry-run", "--delete", "--itemize-changes")
        self.assertIn("d/new", out)
        self.assertIn("*deleting   orphan", out)
        self.assertEqual(self.tree(), ["orphan"])

    def test_delete_keeps_excluded(self):
        self.put(self.src, "tools/a")
        self.put(self.src, "config/agency.yaml", "framework")
        for rel in ("tools/orphan", "config/agency.yaml", "workstreams/w/plan", "usr/me/note",
                    "old/usr/me/note", "old/junk", "gone/deep/file"):
            self.put(self.dst, rel, "mine")
        self.sync("--delete", "--exclude=config/agency.yaml", "--exclude=workstreams/", "--exclude=usr/")
        self.assertEqual(self.tree(), ["config/agency.yaml", "old/usr/me/note", "tools/a",
                                       "usr/me/note", "workstreams/w/plan"])
        self.assertEqual((self.dst / "config/agency.yaml").read_text(), "mine")
        self.assertFalse((self.dst / "gone").exists())

    def test_exclude_patterns(self):
        names = ["x.log", "d/y.log", "top/keep", "sub/top/keep", "a/b/c", "a/z/c"]
        cases = {
            "*.log": ["a/b/c", "a/z/c", "sub/top/keep", "top/keep"],
            "/top": ["a/b/c", "a/z/c", "d/y.log", "sub/top/keep", "x.log"],
            "/top/": ["a/b/c", "a/z/c", "d/y.log", "sub/top/keep", "x.log"],
            "x.log/": sorted(names),
            "a/*/c": ["d/y.log", "sub/top/keep", "top/keep", "x.log"],
            "a/**": ["d/y.log", "sub/top/keep", "top/keep", "x.log"],
            "a/***": ["d/y.log", "sub/top/keep", "top/keep", "x.log"],
            "a/[!z]/c": ["a/z/c", "d/y.log", "sub/top/keep", "top/keep", "x.log"],
        }
        for name in names:
            self.put(self.src, name)
        for i, (pattern, expected) in enumerate(cases.items()):
            with self.subTest(pattern=pattern):
                self.dst = self.root / f"dst{i}"
                self.dst.mkdir()
                self.sync(f"--exclude={pattern}")
                self.assertEqual(self.tree(), expected)

    def test_errors_suppress_deletion(self):
        self.put(self.src, "clash")
        self.put(self.dst, "clash/inner")
        self.put(self.dst, "orphan")
        self.sync("--delete", ok=False)
        self.assertEqual(self.tree(), ["clash/inner", "orphan"])

    def test_read_only_destination_file_is_replaced(self):
        self.put(self.src, "ro", "fresh")
        os.chmod(self.put(self.dst, "ro", "old!!!!"), 0o444)
        self.sync()
        self.assertEqual((self.dst / "ro").read_text(), "fresh")

    def test_replaces_a_script_while_bash_is_running_it(self):
        bash = shutil.which("bash")
        self.put(self.src, "run.sh", "echo new\n")
        script = self.put(self.dst, "run.sh", "echo started; read -r _; echo old-done\n")
        running = subprocess.Popen([bash, script.as_posix()], stdin=subprocess.PIPE,
                                   stdout=subprocess.PIPE, text=True)
        self.assertEqual(running.stdout.readline().strip(), "started")
        self.sync()
        out, _ = running.communicate("go\n", timeout=30)
        self.assertEqual(out.strip(), "old-done")
        self.assertEqual(script.read_text(), "echo new\n")
        self.assertEqual(self.tree(), ["run.sh"])

    def test_delete_does_not_follow_links(self):
        outside = self.root / "outside"
        self.put(outside, "precious")
        link = self.dst / "link"
        if os.name == "nt":
            subprocess.run(["cmd", "/c", "mklink", "/J", str(link), str(outside)], check=True, capture_output=True)
        else:
            link.symlink_to(outside, target_is_directory=True)
        self.sync("--delete")
        self.assertFalse(os.path.lexists(link))
        self.assertTrue((outside / "precious").exists())

    def test_rejects_unknown_options_and_missing_source(self):
        self.sync("--delete-excluded", ok=False)
        self.sync(ok=False, src=f"{self.root}/nope/")
        self.sync(ok=False, src=str(self.src))


if __name__ == "__main__":
    unittest.main()
