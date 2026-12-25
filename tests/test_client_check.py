"""client_check.py against a small addon with one of each mistake planted in it."""

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import blizzard_ui  # noqa: E402
import client_check  # noqa: E402

BROKEN = """local addonName, ns = ...
BrokenDB = BrokenDB or {}
local button = CreateFrame("Button", "BrokenButton", UIParent, "SecureActionButtonTemplate")
local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("UNIT_HEALTH")
frame:RegisterEvent("PLAYER_DEAD")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        C_Timer.After(1, function() button:Hide() end)
        if ns.never then frame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED") end
    elseif event == "UNIT_HEALTH" then
        local low = UnitHealth("party1") < 10
    elseif event == "PLAYER_LOGIN" then
        BrokenDB.frame = function() end
    elseif event == "PLAYER_DEAD" then
        ns.missing.field = 1
    end
end)
"""
FINE = """local frame = CreateFrame("Frame")
frame:RegisterEvent("UNIT_HEALTH")
frame:SetScript("OnEvent", function()
    local health = UnitHealth("party1")
    if not issecretvalue(health) and health < 10 then print("low") end
end)
"""
TOC = "## Interface: {}\n## Title: Broken\n## SavedVariables: BrokenDB\nCore.lua\n"


class ParsingTest(unittest.TestCase):
    def test_only_unchecked_calls_are_missing(self) -> None:
        source = ("C_Pets.Call()\n" + "\n" * 10 + "if C_Pets.Feed then C_Pets.Feed() end\n" + "\n" * 10
                  + "-- C_Pets.Groom()\npcall(C_Pets.Walk)\nC_Mystery.Thing()\nC_Real.Here()\n")
        found = client_check.missing_calls(source, {"C_Real.Here"}, set(),
                                           {"C_Pets.Call", "C_Pets.Feed", "C_Pets.Groom", "C_Pets.Walk"})
        self.assertEqual(found, [(1, "C_Pets.Call")])

    def test_lua_literals(self) -> None:
        self.assertEqual(client_check.lua({"a": [1, True, None, 'say "hi"']}), '{["a"]={1,true,nil,"say \\"hi\\""}}')


@unittest.skipUnless((blizzard_ui.CACHE / "live/version.txt").is_file(), "needs Blizzard's code (tools/blizzard_ui.py)")
class WholeAddonTest(unittest.TestCase):
    def check(self, source: str) -> subprocess.CompletedProcess:
        with tempfile.TemporaryDirectory() as temp:
            addon = Path(temp) / "Broken"
            addon.mkdir()
            (addon / "Broken.toc").write_text(TOC.format(120107), encoding="utf-8")
            (addon / "Core.lua").write_text(source, encoding="utf-8")
            return subprocess.run([sys.executable, str(ROOT / "tools/client_check.py"), str(addon), "--class", "DRUID"],
                                  capture_output=True, text=True, timeout=120)

    def test_planted_mistakes_are_found(self) -> None:
        done = self.check(BROKEN)
        self.assertEqual(done.returncode, 1, done.stdout + done.stderr)
        for expected in ("blocked  Core.lua:11  BrokenButton:Hide()", "error    Core.lua:14  ", "secret value",
                         "error    Core.lua:18  ", "BrokenDB.frame holds a function",
                         "blocked  Core.lua:12  addons can't register COMBAT_LOG_EVENT_UNFILTERED"):
            self.assertIn(expected, done.stdout)

    def test_careful_code_passes(self) -> None:
        done = self.check(FINE)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertIn("nothing found", done.stdout)


if __name__ == "__main__":
    unittest.main()
