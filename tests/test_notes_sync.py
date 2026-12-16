"""Local-only integration tests with a bare upstream. Run as a script."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


HELPER = Path(__file__).resolve().parents[1] / "scripts/notes-sync.py"


class SyncTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        self.env["HOME"] = tmp.name
        self.remote = self.base / "remote"
        self.repo = self.base / "Org notes"
        self.state = self.base / "state.json"
        self.note = self.repo / "Bacon–Shor.org"
        self.git("init", "--bare", "-b", "main", str(self.remote), cwd=self.base)
        self.git("clone", str(self.remote), str(self.repo), cwd=self.base)
        self.git("config", "user.name", "Tester")
        self.git("config", "user.email", "tester@example.org")
        self.note.write_text("Initial\n")
        self.git("add", "--", self.note.name)
        self.git("commit", "-m", "Initial")
        self.git("push", "-u", "origin", "main")

    def git(self, *args, cwd=None):
        return subprocess.check_output(["git", *args], cwd=cwd or self.repo, env=self.env,
                                       stderr=subprocess.PIPE, text=True).strip()

    def sync(self, *paths, error=0, root=None, after_save=None):
        queue = [[p.name, hashlib.sha256(p.read_bytes()).hexdigest()] for p in paths]
        if after_save:
            after_save()
        run = subprocess.run([sys.executable, "-I", str(HELPER), str(root or self.repo),
                              str(self.state)], input=json.dumps(queue), env=self.env,
                             text=True, capture_output=True)
        self.assertEqual(run.returncode, error, run.stderr + run.stdout)
        return run.stderr + run.stdout

    def test_only_saved_notes(self):
        self.note.write_text("A change\n")
        new = self.repo / "new [capture].org"
        new.write_text("New\n")
        unrelated = self.repo / "unrelated.org"
        unrelated.write_text("Other\n")
        self.sync(self.note, new)
        self.assertEqual(self.git("show", "main:" + new.name, cwd=self.remote), "New")
        self.assertEqual(self.git("show", "main:" + self.note.name, cwd=self.remote), "A change")
        self.assertEqual(self.git("status", "--porcelain"), "?? unrelated.org")

    def test_staged_and_non_org(self):
        staged = self.repo / "draft.txt"
        staged.write_text("Draft")
        self.git("add", staged.name)
        self.note.write_text("Changed\n")
        self.assertIn("staged", self.sync(self.note, error=1))
        self.assertEqual(self.git("diff", "--cached", "--name-only"), staged.name)
        self.git("restore", "--staged", staged.name)
        self.sync(staged, error=1)
        link = self.repo / "link.org"
        link.symlink_to(self.note)
        self.sync(link, error=1)
        self.assertEqual(self.git("rev-parse", "HEAD"), self.git("rev-parse", "origin/main"))

    def test_failed_push_retry(self):
        hook = self.remote / "hooks/pre-receive"
        hook.write_text("#!/bin/sh\nexit 1\n")
        hook.chmod(0o755)
        self.note.write_text("Offline\n")
        self.sync(self.note, error=3)
        head = self.git("rev-parse", "HEAD")
        self.assertNotEqual(head, self.git("rev-parse", "origin/main"))
        hook.unlink()
        self.sync(self.note)
        self.assertEqual(head, self.git("rev-parse", "HEAD", cwd=self.remote))

    def test_pending_network_failure(self):
        self.note.write_text("Edits\n")
        offline = self.remote.rename(self.base / "offline")
        self.sync(self.note, error=3)
        self.assertEqual(self.note.read_text(), "Edits\n")
        offline.rename(self.remote)
        self.sync(self.note)
        self.assertEqual(self.git("show", "main:" + self.note.name, cwd=self.remote), "Edits")

    def test_clean_fast_forward_and_divergence(self):
        other = self.base / "other"
        self.git("clone", str(self.remote), str(other))
        for step in (1, 2):
            (other / self.note.name).write_text(f"Desktop {step}")
            self.git("-c", "user.name=Desktop", "-c", "user.email=test@example.org",
                     "commit", "-am", "Desktop", cwd=other)
            self.git("push", cwd=other)
            if step == 1:
                self.note.write_text("Unsynced")
                self.sync(self.note, error=1)
                self.assertEqual(self.note.read_text(), "Unsynced")
                self.note.write_text("Initial\n")
                self.sync()
                self.assertEqual(self.note.read_text(), "Desktop 1")
                self.note.write_text("Manual")
                self.git("commit", "-am", "Manual")
                self.assertIn("manual review", self.sync(error=1))
            else:
                self.assertIn("diverged", self.sync(error=1))
                self.assertEqual(self.note.read_text(), "Manual")

    def test_offline_capture_and_desktop_update_to_another_page(self):
        other = self.base / "desktop"
        self.git("clone", str(self.remote), str(other))
        (other / self.note.name).write_text("Desktop edit")
        self.git("-c", "user.name=Desktop", "-c", "user.email=test@example.org",
                 "commit", "-am", "Desktop", cwd=other)
        self.git("push", cwd=other)
        capture = self.repo / "task.org"
        capture.write_text("* TODO Phone")
        self.sync(capture)
        self.assertEqual(self.note.read_text(), "Desktop edit")
        self.assertEqual(self.git("show", "main:task.org", cwd=self.remote), "* TODO Phone")
        self.assertEqual(self.git("status", "--porcelain"), "")

    def test_wrong_root_and_untracked_branch(self):
        self.assertIn("document providers", self.sync(root=Path("/content/cloud/notes"), error=1))
        child = self.repo / "nested"
        child.mkdir()
        self.sync(root=child, error=1)
        self.git("switch", "-c", "new")
        self.assertIn("upstream", self.sync(error=1))

    def test_newer_data_and_destination_changes_pause(self):
        self.note.write_text("Mobile changes")
        self.assertIn("changed", self.sync(self.note, error=1,
                                            after_save=lambda: self.note.write_text("External")))
        self.assertEqual(self.note.read_text(), "External")
        self.git("remote", "set-url", "origin", str(self.base / "another"))
        self.assertIn("remote changed", self.sync(self.note, error=1))
        self.assertEqual(self.git("rev-parse", "HEAD"), self.git("rev-parse", "origin/main"))


if __name__ == "__main__":
    unittest.main()
