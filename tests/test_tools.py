#!/usr/bin/env python3
"""End-to-end check of the scaffold, vendoring, drift check and staging.

Needs a committed HammerCore checkout (sync pins HEAD). Uses Lua 5.1 from
PATH or the Docker runtime used by release_check.py.
"""

from __future__ import annotations

import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TOOLS = ROOT / "tools"
sys.path.insert(0, str(TOOLS))
from release_check import lua_command
from skins import offers_skins


def run(*args: str, cwd: Path | None = None, expect: int = 0) -> str:
    result = subprocess.run(list(args), cwd=cwd, capture_output=True, text=True)
    if result.returncode != expect:
        raise AssertionError(f"{' '.join(args)} exited {result.returncode}, expected {expect}\n"
                             f"{result.stdout}{result.stderr}")
    return result.stdout


def main() -> int:
    lua = shutil.which("lua5.1") or shutil.which("lua")
    assert lua or shutil.which("docker"), "Lua 5.1 or Docker is required"
    with tempfile.TemporaryDirectory() as temp:
        temp = Path(temp)
        addon = temp / "Anvilwise"
        run(sys.executable, str(TOOLS / "new_addon.py"), "Anvilwise", "--command", "anvil", "--dest", str(addon))

        for expected in ["Anvilwise.toc", "Anvilwise_Camelot.toc", "Core.lua", "Options.lua",
                         "Libs/HammerCore/HammerCore.xml", "Libs/HammerCore/VERSION",
                         "tests/hammercore/wow.lua", "tests/test_anvilwise.lua",
                         ".github/workflows/lint.yml", ".github/workflows/release.yml",
                         ".pkgmeta", "LICENSE.txt", "CHANGELOG.md"]:
            assert (addon / expected).is_file(), f"scaffold is missing {expected}"
        release = (addon / ".github/workflows/release.yml").read_text()
        assert "Anvilwise.toc Anvilwise_Camelot.toc" in release, "release workflow names both TOCs"
        assert "{{" not in (addon / "Core.lua").read_text(), "placeholders are filled"

        print(run(*lua_command(addon, "tests/test_anvilwise.lua", lua), cwd=addon).strip())
        run(sys.executable, str(TOOLS / "toc_check.py"), str(addon))
        run(sys.executable, str(TOOLS / "check.py"), str(addon))

        core = addon / "Libs/HammerCore/Core.lua"
        core.write_text(core.read_text() + "\n-- hand edit\n")
        out = run(sys.executable, str(TOOLS / "check.py"), str(addon), expect=1)
        assert "modified Core.lua" in out, "a hand edit to the vendored copy is caught"
        extra = addon / "Libs/HammerCore/Textures/Extra.tga"
        extra.parent.mkdir(exist_ok=True)
        extra.write_bytes(b"not pinned")
        out = run(sys.executable, str(TOOLS / "check.py"), str(addon), expect=1)
        assert "unexpected Textures/Extra.tga" in out, "a stray file in a vendored subfolder is caught"
        # An addon that offers window themes carries their art; others don't.
        core.write_text(core.read_text().replace("\n-- hand edit\n", ""))
        extra.unlink()
        assert not (addon / "Libs/HammerCore/Skins").exists(), "no theme art unless the addon asks for it"
        options = addon / "Options.lua"
        before = options.read_text()
        options.write_text(before + '\nlocal spec = {\n    skins = { default = "stable" },\n}\n')
        out = run(sys.executable, str(TOOLS / "check.py"), str(addon), expect=1)
        assert "missing Skins/stable/Header.blp" in out, "theme art is expected once it's offered"
        shutil.copytree(ROOT / "skins", addon / "Libs/HammerCore/Skins")
        run(sys.executable, str(TOOLS / "check.py"), str(addon))
        shutil.rmtree(addon / "Libs/HammerCore/Skins")
        # However the opt-in is written, and wherever the addon's own code is.
        nested = addon / "Modules/Setup.lua"
        nested.parent.mkdir(exist_ok=True)
        nested.write_text('HC:Init({ name = "x", skins = { default = "ivy" } })\n')
        options.write_text(before)
        assert offers_skins(addon), "a one-line spec in a subfolder counts"
        nested.write_text('-- HC:Init({ skins = { default = "ivy" } })\nlocal skins = { 1, 2 }\n')
        assert not offers_skins(addon), "a comment or another table called skins doesn't"
        shutil.rmtree(nested.parent)
        stray = addon / "Stray.lua"
        stray.write_text("local x = 1\n")
        out = run(sys.executable, str(TOOLS / "toc_check.py"), str(addon), expect=1)
        assert "does not load Stray.lua" in out, "an unlisted Lua file is caught"
        stray.unlink()

        output = temp / "AddOns"
        first = run(sys.executable, str(TOOLS / "stage.py"), str(addon), "--client", "retail", "--output", str(output))
        second = run(sys.executable, str(TOOLS / "stage.py"), str(addon), "--client", "retail", "--output", str(output))
        assert "0.1.0-dev1" in first and "0.1.0-dev2" in second, "staging increments the dev version"
        staged = output / "Anvilwise"
        assert "## Version: 0.1.0-dev2" in (staged / "Anvilwise.toc").read_text()
        assert "## Version: 0.1.0\n" in (staged / "Anvilwise_Camelot.toc").read_text(), "only the client's TOC is stamped"
        assert (staged / "Libs/HammerCore/Core.lua").is_file(), "the vendored library ships"
        assert not (staged / "tests").exists(), "tests do not ship"

        # An interrupted swap leaves only the set-aside copy; the number must
        # still climb rather than restart at dev1.
        staged.rename(output / ".Anvilwise.previous")
        third = run(sys.executable, str(TOOLS / "stage.py"), str(addon), "--client", "retail", "--output", str(output))
        assert "0.1.0-dev3" in third, "an interrupted swap does not reset the dev number"
        # Staging one client leaves the other on an older -devN; a Discord post
        # for that client must not be blocked by the stale copy.
        sys.path.insert(0, str(TOOLS))
        import discord_dev
        retail_root, forever_root = temp / "RetailAddOns", temp / "ForeverAddOns"
        run(sys.executable, str(TOOLS / "stage.py"), str(addon), "--client", "forever", "--output", str(forever_root))
        run(sys.executable, str(TOOLS / "stage.py"), str(addon), "--client", "retail", "--output", str(retail_root))
        run(sys.executable, str(TOOLS / "stage.py"), str(addon), "--client", "retail", "--output", str(retail_root))
        saved = dict(discord_dev.CLIENTS)
        try:
            discord_dev.CLIENTS["retail"] = (retail_root, saved["retail"][1])
            discord_dev.CLIENTS["forever"] = (forever_root, saved["forever"][1])
            version, _, tocs = discord_dev.staged_build("Anvilwise", ["retail"])
            assert version == "0.1.0-dev2" and list(tocs) == ["retail"], "only the selected client is packaged"
            try:
                discord_dev.staged_build("Anvilwise")
                raise AssertionError("mismatched clients are still refused without a selection")
            except SystemExit:
                pass
        finally:
            discord_dev.CLIENTS.update(saved)
        # A Forever-only addon stages only to Forever by default.
        (addon / "Anvilwise.toc").unlink()
        only = run(sys.executable, str(TOOLS / "stage.py"), str(addon), "--output", str(temp / "Only"))
        assert "for forever" in only and "for retail" not in only, "only clients with a TOC are staged"
    print("hammercore tool tests passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
