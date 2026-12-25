# SPDX-FileCopyrightText: 2026 Moshajar contributors
# SPDX-License-Identifier: GPL-2.0-or-later
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WORK = "aidlc/spaces/default/intents/261225-demo"
PRIVATE = [f"{WORK}/audit/host-abc.md", f"{WORK}/project-description.json",
           f"{WORK}/inception/requirements-analysis/requirements-analysis-questions.md",
           f"{WORK}/inception/requirements-analysis/memory.md",
           "aidlc/spaces/default/intents/audit/host-abc.md"]
PUBLIC = [f"{WORK}/aidlc-state.md", f"{WORK}/inception/requirements-analysis/requirements.md",
          "aidlc/spaces/default/memory/project.md"]


class PrivateHistoryTest(unittest.TestCase):
    def setUp(self):
        self.folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.folder)
        self.store = self.folder / "store"
        self.first = self.clone("first")
        for name in PRIVATE + PUBLIC:
            self.write(self.first, name, f"{name}\n")

    def clone(self, name):
        repo = self.folder / name
        repo.mkdir()
        self.git(repo, "init", "-q")
        shutil.copy(ROOT / ".gitignore", repo)
        return repo

    def git(self, repo, *args):
        return subprocess.run(["git", "-C", repo, *args], check=True, capture_output=True, text=True).stdout

    def write(self, repo, name, text):
        (repo / name).parent.mkdir(parents=True, exist_ok=True)
        (repo / name).write_text(text)

    def run_tool(self, repo, command):
        return subprocess.run([sys.executable, ROOT / "dev/private-history", command], capture_output=True, text=True,
                              env={**os.environ, "MOSHAJAR_ROOT": str(repo), "MOSHAJAR_PRIVATE_DIR": str(self.store)})

    def sync(self, repo):
        result = self.run_tool(repo, "sync")
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stderr

    def second(self):
        """A fresh clone: it has the public files only."""
        repo = self.clone("second")
        for name in PUBLIC:
            self.write(repo, name, f"{name}\n")
        return repo

    def test_git_sees_only_the_public_files(self):
        self.git(self.first, "add", "-A")
        self.assertEqual(sorted(self.git(self.first, "ls-files", "aidlc").split()), sorted(PUBLIC))
        self.assertEqual(self.run_tool(self.first, "check").returncode, 0)

    def test_check_finds_what_must_not_be_public(self):
        self.git(self.first, "add", "-f", PRIVATE[0])
        self.assertEqual(self.run_tool(self.first, "check").returncode, 2)
        self.git(self.first, "rm", "-q", "--cached", PRIVATE[0])
        self.write(self.first, PUBLIC[1], "Ask someone@example.org\n")
        self.git(self.first, "add", PUBLIC[1])
        self.assertIn("email", self.run_tool(self.first, "check").stderr)

    def test_a_fresh_clone_gets_the_history_back(self):
        self.sync(self.first)
        self.assertFalse((self.store / PUBLIC[1]).exists())
        repo = self.second()
        self.sync(repo)
        for name in PRIVATE:
            self.assertEqual((repo / name).read_text(), f"{name}\n")

    def test_work_of_another_branch_is_left_out(self):
        self.sync(self.first)
        repo = self.clone("empty")
        self.sync(repo)
        self.assertFalse((repo / WORK).exists())

    def test_changes_travel_both_ways(self):
        self.sync(self.first)
        repo = self.second()
        self.sync(repo)
        self.write(repo, PRIVATE[0], "newer\n")
        self.sync(repo)
        self.assertEqual(self.sync(self.first), "")
        self.assertEqual((self.first / PRIVATE[0]).read_text(), "newer\n")

    def test_two_different_changes_are_both_kept(self):
        self.sync(self.first)
        repo = self.second()
        self.sync(repo)
        self.write(self.first, PRIVATE[2], "one\n")
        self.sync(self.first)
        self.write(repo, PRIVATE[2], "two\n")
        self.assertIn("two places", self.sync(repo))
        self.assertEqual((repo / PRIVATE[2]).read_text(), "two\n")
        kept = [path.read_text() for path in (self.store / "conflicts").rglob("*") if path.is_file()]
        self.assertEqual(kept, ["one\n"])


if __name__ == "__main__":
    unittest.main()
