#!/usr/bin/env python3
"""locale_check.py's findings on a small made-up addon."""

from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import locale_check  # noqa: E402


class LocaleCheck(unittest.TestCase):
    def scan(self, source: str, known=frozenset({"FOOD_LABEL"}), file="Main.lua"):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder, file)
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(source)
            return [(line, kind, text) for _, line, kind, text, _ in locale_check.scan(Path(folder), known)]

    def test_finds_english(self):
        for source, kind, text in (
            ('if name:find("flask", 1, true) then end', "match", "flask"),
            ('x = strmatch(tip:lower(), "^restores (%d+)")', "match", "^restores (%d+)"),
            ("x = string.find(f(a, b), 'well fed')", "match", "well fed"),
            ('if itemType == "Consumable" then end', "compare", "Consumable"),
            ('if info.itemSubType ~= "Food & Drink" then end', "compare", "Food & Drink"),
            ('local FOOD = ITEM_SUBCLASS_CONSUMABLE_FOOD or "Food & Drink"', "global", "Food & Drink"),
        ):
            with self.subTest(source):
                self.assertEqual(self.scan(source), [(1, kind, text)])

    def test_leaves_the_rest(self):
        for source in (
            'id = link:match("item:(%d+)")',
            'guid:match("^Player%-")',
            'key:match("%-MOUSEWHEELUP$")',
            'text:gsub("{buff}", name)',
            'text:gsub("|cff00ff00", "")',
            'if type(name) == "string" then end',
            'if unitName == "player" then end',
            'local label = FOOD_LABEL or "Food"',
            'local font = STANDARD_TEXT_FONT or "Fonts\\\\FRIZQT__.TTF"',
            'MY_TABLE = MY_TABLE or "Mine"',
            '-- name:find("flask")',
            '--[[\nname:find("flask")\n]]',
        ):
            with self.subTest(source):
                self.assertEqual(self.scan(source), [])

    def test_line_numbers_survive_long_comments(self):
        self.assertEqual(self.scan('--[[ one\ntwo ]]\nname:find("oil")'), [(3, "match", "oil")])

    def test_skips_libraries_and_offline_globals(self):
        self.assertEqual(self.scan('name:find("flask")', file="Libs/Lib.lua"), [])
        self.assertEqual(self.scan('x = NO_SUCH_LABEL or "Food"', known=None), [])

    def test_ignore_file(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder, "tests", "locale_check_ignore.txt")
            path.parent.mkdir()
            path.write_text('# note\nMain.lua "well fed"  last resort\n')
            self.assertEqual(locale_check.ignored(Path(folder)), {("Main.lua", "well fed"): "last resort"})
            path.write_text("Main.lua well fed\n")
            with self.assertRaises(SystemExit):
                locale_check.ignored(Path(folder))


if __name__ == "__main__":
    unittest.main()
