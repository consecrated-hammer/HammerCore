#!/usr/bin/env python3
"""tools/release.py against a local origin and a stand-in for GitHub."""

from __future__ import annotations

import contextlib
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import release  # noqa: E402

GIT_ENV = {"GIT_AUTHOR_NAME": "Test", "GIT_AUTHOR_EMAIL": "test@example.invalid",
           "GIT_COMMITTER_NAME": "Test", "GIT_COMMITTER_EMAIL": "test@example.invalid"}
UPLOADED = ("x Z Uploading Demo-v1.2.0.zip (1.2.0 12.1.7 release) to https://wow.curseforge.com/projects/12\n"
            "x Z Success!\nx Z announced Demo 1.2.0\n")


class ReleaseTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.temp)
        self.addon = self.temp / "Demo"
        self.addon.mkdir()
        (self.addon / "Demo.toc").write_text("## Version: 1.2.0\nCore.lua\n")
        (self.addon / "Core.lua").write_text("local x = 1\n")
        change = patch.dict(os.environ, GIT_ENV)
        change.start()
        self.addCleanup(change.stop)
        self.git("init", "-q", "-b", "main")
        self.git("add", "-A")
        self.git("commit", "-q", "-m", "init")
        subprocess.run(["git", "init", "-q", "--bare", str(self.temp / "origin.git")], check=True)
        self.git("remote", "add", "origin", str(self.temp / "origin.git"))
        self.git("push", "-q", "origin", "main")
        self.runs = {"lint.yml": "success", "release.yml": "success"}
        self.log = UPLOADED
        self.variables: list[dict] = []
        self.files = {"Demo/Demo.toc": "## Version: 1.2.0\nCore.lua\n", "Demo/Core.lua": "local x = 1\n"}
        real = release.run
        for change in (patch.object(release, "repository", lambda addon: "someone/Demo"),
                       patch.object(release, "POLL", 0),
                       patch.object(release.release_check, "main", lambda argv: 0),
                       patch.object(release, "run", lambda *c, cwd=None: self.gh(*c) if c[0] == "gh" else real(*c, cwd=cwd))):
            change.start()
            self.addCleanup(change.stop)

    def git(self, *args: str) -> str:
        return subprocess.run(["git", "-C", str(self.addon), *args], check=True, capture_output=True, text=True).stdout

    def gh(self, *command: str) -> str:
        if command[1:3] == ("run", "list"):
            workflow = command[command.index("--workflow") + 1]
            branch = "main" if workflow == "lint.yml" else "v1.2.0"
            return json.dumps([{"databaseId": 5, "headBranch": branch, "status": "completed",
                                "conclusion": self.runs[workflow], "url": "https://example.invalid/5"}])
        if command[1:3] == ("variable", "list"):
            return json.dumps(self.variables)
        if command[1:3] == ("release", "view"):
            return json.dumps({"isDraft": False, "isPrerelease": False,
                               "assets": [{"name": "Demo-v1.2.0.zip"}, {"name": "release.json"}]})
        if command[1:3] == ("release", "download"):
            with zipfile.ZipFile(Path(command[-1]) / "Demo-v1.2.0.zip", "w") as package:
                for name, text in self.files.items():
                    package.writestr(name, text)
            return ""
        return self.log if command[1:3] == ("run", "view") else "abc"

    def release(self, *extra: str) -> tuple[int, str]:
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = release.main([str(self.addon), "--version", "1.2.0", *extra])
        return code, out.getvalue()

    def tags(self) -> str:
        return self.git("ls-remote", "--tags", "origin")

    def test_checking_never_tags(self):
        code, out = self.release()
        self.assertEqual(code, 0, out)
        self.assertIn("will announce", out)
        self.assertEqual(self.git("tag") + self.tags(), "")

    def test_announcement_switch_is_reported(self):
        self.variables = [{"name": "ANNOUNCE_RELEASES", "value": "off"}]
        self.assertIn("no announcement", self.release()[1])

    def test_publish_pushes_an_annotated_tag_and_verifies(self):
        code, out = self.release("--publish")
        self.assertEqual(code, 0, out)
        self.assertIn("refs/tags/v1.2.0^{}", self.tags())
        self.assertIn("Discord announcement: posted", out)
        code, out = self.release("--publish")
        self.assertEqual(code, 1)
        self.assertIn("already exists", out)

    def test_not_ready_means_no_tag(self):
        def dirty():
            (self.addon / "Core.lua").write_text("local x = 2\n")

        def unpushed():
            self.git("commit", "-qam", "more")

        def branch():
            self.git("push", "-q", "origin", "main")
            self.git("checkout", "-qb", "other")

        def lint():
            self.git("checkout", "-q", "main")
            self.runs["lint.yml"] = "failure"

        for change, reason in ((dirty, "uncommitted"), (unpushed, "level with origin"), (branch, "not on main"),
                               (lint, "lint.yml finished as failure")):
            change()
            with self.subTest(reason):
                code, out = self.release("--publish")
                self.assertEqual(code, 1)
                self.assertIn(reason, out)
                self.assertEqual(self.tags(), "")

    def test_failed_checks_mean_no_tag(self):
        with patch.object(release.release_check, "main", lambda argv: 1):
            self.assertEqual(self.release("--publish")[0], 1)
        self.assertEqual(self.tags(), "")

    def test_a_failed_build_says_not_to_tag_again(self):
        self.runs["release.yml"] = "failure"
        code, out = self.release("--publish")
        self.assertEqual(code, 1)
        self.assertIn("Don't tag again", out)

    def test_verify_catches_a_bad_package(self):
        self.files = {"Demo/Demo.toc": "## Version: 1.1.0\nCore.lua\nGone.lua\n", "Demo/Core.lua": "", "Demo/tests/a.lua": ""}
        self.log = "nothing uploaded"
        code, out = self.release("--verify")
        self.assertEqual(code, 1)
        for reason in ("says 1.1.0", "Gone.lua", "ships tests/", "CurseForge upload"):
            self.assertIn(reason, out)


if __name__ == "__main__":
    unittest.main()
