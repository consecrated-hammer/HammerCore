#!/usr/bin/env python3
"""tools/rank_addons.py with made-up download counts; no network."""

from __future__ import annotations

import contextlib
import io
import json
import sys
import tempfile
import unittest
from datetime import date
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import rank_addons  # noqa: E402

TODAY = date(2026, 1, 11)


def page(project, total, uploaded="2026-01-01T09:00:00Z"):
    return {"id": project, "downloads": {"total": total},
            "files": [{"uploaded_at": "2026-01-05T00:00:00Z"}, {"uploaded_at": uploaded}]}


class RankTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.path = Path(folder.name) / "addons.json"
        self.path.write_text(json.dumps([
            {"name": "Star", "project": 1, "pinned": True},
            {"name": "Slow", "project": 2},
            {"name": "Fast", "project": 3}]))
        self.pages = {1: page(1, 5), 2: page(2, 100), 3: page(3, 300)}

    def run_tool(self, *arguments):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = rank_addons.main(list(arguments), self.pages.__getitem__, self.path, TODAY)
        return code, out.getvalue(), err.getvalue()

    def names(self):
        return [addon["name"] for addon in json.loads(self.path.read_text())]

    def test_write_reorders_and_keeps_the_pin(self):
        code, out, _ = self.run_tool("--write")
        self.assertEqual(code, 0)
        self.assertEqual(self.names(), ["Star", "Fast", "Slow"])
        self.assertIn("30.0/day", out)
        self.assertEqual(json.loads(self.path.read_text())[1]["launched"], "2026-01-01")
        self.assertIn("No change.", self.run_tool("--write")[1])

    def test_without_write_nothing_is_saved(self):
        before = self.path.read_text()
        self.assertIn("--write", self.run_tool()[1])
        self.assertEqual(self.path.read_text(), before)

    def test_newer_addon_can_beat_a_bigger_total(self):
        self.pages[2] = page(2, 100, "2026-01-10T00:00:00Z")
        self.pages[2]["files"].pop(0)
        self.run_tool("--write")
        self.assertEqual(self.names(), ["Star", "Slow", "Fast"])

    def test_launch_day_counts_as_one_day(self):
        self.pages[2]["files"] = [{"uploaded_at": "2026-01-11T00:00:00Z"}]
        self.assertIn("100.0/day", self.run_tool()[1])

    def test_a_bad_lookup_saves_nothing(self):
        before = self.path.read_text()
        for bad in ({"error": "queued"}, page(99, 5), {**page(3, 1), "downloads": {"total": None}},
                    {**page(3, 1), "files": []}):
            self.pages[3] = bad
            code, _, err = self.run_tool("--write")
            self.assertEqual(code, 1)
            self.assertIn("Fast", err)
            self.assertEqual(self.path.read_text(), before)


if __name__ == "__main__":
    unittest.main()
