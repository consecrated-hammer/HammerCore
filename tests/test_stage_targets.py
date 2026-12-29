#!/usr/bin/env python3
"""stage.py's default mode and mythic.py, against a stand-in sftp on local folders."""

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
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import mythic  # noqa: E402
import stage  # noqa: E402

# Like OpenSSH's sftp: quoted paths are literal, only bare ones expand globs,
# a leading "-" ignores failure, and rmdir refuses a folder with files in it.
FAKE = r'''#!/usr/bin/env python3
import glob, os, shlex, shutil, sys
root = os.path.join(os.environ["FAKE_SFTP"], sys.argv[-1].split("@")[0])
here = ""
far = lambda p: root + (p if p.startswith("/") else here + "/" + p)
for line in sys.stdin.read().splitlines():
    print("sftp> " + line)
    soft, line = line.startswith("-"), line.lstrip("-")
    words = shlex.split(line)
    args = [w for w in words[1:] if not w.startswith("-")]
    try:
        if os.environ.get("FAKE_FAIL") and os.environ["FAKE_FAIL"] in root + " " + line:
            raise OSError("told to fail")
        if words[0] == "cd":
            here = args[0]
            os.listdir(root + here)
        elif words[0] == "ls":
            found = glob.glob(far(args[0])) if "*" in args[0] else [far(args[0]) + "/" + n for n in os.listdir(far(args[0]))]
            print("\n".join(f[len(root):] for f in found))
        elif words[0] == "get" and "-r" in words:
            shutil.copytree(far(args[0]), args[1])
        elif words[0] == "get":
            for f in glob.glob(far(args[0])) if '"' not in line.split()[1] else [far(args[0])]:
                shutil.copy2(f, args[1])
        elif words[0] == "put":
            shutil.copytree(args[0], far(args[1]))
            if os.environ.get("FAKE_CORRUPT"):
                open(far(args[1]) + "/Core.lua", "a").write("junk")
        elif words[0] == "rename":
            if os.path.exists(far(args[1])):
                raise OSError("target exists")
            os.rename(far(args[0]), far(args[1]))
        elif words[0] == "rm":
            os.remove(far(args[0]))
        elif words[0] == "rmdir":
            os.rmdir(far(args[0]))
        else:
            raise SystemExit("unknown " + line)
    except OSError as error:
        if not soft:
            print(error, file=sys.stderr)
            sys.exit(1)
'''


class StageTargetsTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.temp)
        fake = self.temp / "bin/sftp"
        fake.parent.mkdir()
        fake.write_text(FAKE)
        fake.chmod(0o755)
        self.pc = {c: self.temp / f"pc/{c}-iface/AddOns" for c in mythic.CLIENTS}
        self.bianca = {c: self.temp / f"bianca/{c}" for c in mythic.CLIENTS}
        self.mirror = {c: self.temp / f"mirror/{c}" for c in mythic.CLIENTS}
        self.mac = self.temp / "pc/mac/Volumes/My Drive/Interface/AddOns"
        for folder in [self.mac, *self.pc.values(), *self.bianca.values(), *self.mirror.values()]:
            folder.mkdir(parents=True)
        config = self.temp / "targets.json"
        config.write_text(json.dumps({
            "mythic": {"host": "pc", "host_key_alias": "pc", "identity": "key",
                       "logins": {c: {"interface": f"{c}-iface", "wtf": f"{c}-wtf"} for c in mythic.CLIENTS}},
            "macbook": {"ssh_host": "mac", "interface": {"forever": "/Volumes/My Drive/Interface"}},
            "bianca": {c: str(p) for c, p in self.bianca.items()}}))
        self.source = self.temp / "src/Demo"
        (self.source / "Art").mkdir(parents=True)
        (self.source / "Art/a [1] b.tga").write_bytes(b"\0art")
        (self.source / "Core.lua").write_text("local x = 1\n")
        for toc in ("Demo.toc", "Demo_Camelot.toc"):
            (self.source / toc).write_text("## Version: 1.2.0\nCore.lua\n")
        clients = {c: (self.mirror[c], stage.CLIENTS[c][1]) for c in mythic.CLIENTS}
        for change in (patch.object(mythic, "TARGETS", config), patch.object(stage, "CLIENTS", clients),
                       patch.object(mythic, "STAGED", self.temp / "state/staged.json"),
                       patch.object(mythic, "ADDON_SOURCES", self.temp / "src"),
                       patch.dict(os.environ, {"PATH": f"{fake.parent}:{os.environ['PATH']}",
                                               "FAKE_SFTP": str(self.temp / "pc")})):
            change.start()
            self.addCleanup(change.stop)

    def stage(self, *extra: str) -> str:
        out = io.StringIO()
        with patch.object(sys, "argv", ["stage.py", str(self.source), *extra]), contextlib.redirect_stdout(out):
            stage.main()
        return out.getvalue()

    def version(self, root: Path, client: str, folder: str = "Demo") -> str | None:
        return mythic.toc_version(root / folder, "Demo", client)

    def test_stages_both_clients_and_leaves_nothing_behind(self):
        for number in (1, 2, 3):
            self.stage("--everywhere")
            for places in (self.pc, self.bianca):
                for client, root in places.items():
                    self.assertEqual(self.version(root, client), f"1.2.0-dev{number}")
        for places in (self.pc, self.bianca):
            for client, root in places.items():
                self.assertEqual(sorted(p.name for p in root.iterdir()), ["Demo"])
                self.assertEqual((root / "Demo/Art/a [1] b.tga").read_bytes(), b"\0art")

    def test_bianca_only_gets_addons_already_there(self):
        self.assertIn("Skipped Bianca retail", self.stage())
        self.assertFalse((self.bianca["retail"] / "Demo").exists())
        shutil.copytree(self.source, self.bianca["forever"] / "Demo")
        self.stage()
        self.assertEqual(self.version(self.bianca["forever"], "forever"), "1.2.0-dev2")
        self.assertFalse((self.bianca["retail"] / "Demo").exists())

    def test_mythic_only_leaves_the_other_computers_alone(self):
        for root in (*self.bianca.values(), self.mac):
            shutil.copytree(self.source, root / "Demo")
        out = self.stage("--mythic-only")
        self.assertEqual(out.count("Staged Demo 1.2.0-dev1 on Mythic"), 2)
        self.assertNotIn("Bianca", out)
        self.assertNotIn("MacBook", out)
        for client, root in (*self.bianca.items(), ("forever", self.mac)):
            self.assertEqual(self.version(root, client), "1.2.0")

    def test_the_macbook_gets_forever_only_and_leaves_nothing_behind(self):
        for number in (1, 2):
            self.assertIn(f"1.2.0-dev{number} on MacBook forever", self.stage())
            self.assertEqual(self.version(self.mac, "forever"), f"1.2.0-dev{number}")
            self.assertEqual([p.name for p in self.mac.iterdir()], ["Demo"])
        self.assertNotIn("MacBook", self.stage("--client", "retail"))
        self.assertEqual(self.version(self.mac, "forever"), "1.2.0-dev2")

    def test_the_macbook_can_be_switched_off(self):
        config = json.loads(mythic.TARGETS.read_text())
        config["macbook"]["enabled"] = False
        mythic.TARGETS.write_text(json.dumps(config))
        self.assertNotIn("MacBook", self.stage())
        self.assertEqual(list(self.mac.iterdir()), [])

    def test_the_macbook_being_away_stops_nothing(self):
        for drive in (self.temp / "pc/mac", self.mac.parent):  # asleep, then its drive unplugged
            away = self.temp / "away"
            drive.rename(away)
            self.assertIn("Skipped MacBook forever", self.stage())
            away.rename(drive)
        self.assertEqual(self.version(self.pc["forever"], "forever"), "1.2.0-dev2")
        self.assertEqual(list(self.mac.iterdir()), [])

    def test_a_macbook_failure_still_stages_the_rest(self):
        self.stage()
        with patch.dict(os.environ, {"FAKE_FAIL": "pc/mac put"}), self.assertRaises(SystemExit) as failed:
            self.stage()
        self.assertIn("MacBook forever", str(failed.exception))
        self.assertEqual(self.version(self.pc["forever"], "forever"), "1.2.0-dev2")
        self.assertEqual(self.version(self.mac, "forever"), "1.2.0-dev1")

    def test_the_mirror_still_reaches_the_macbook_and_counts_it(self):
        (self.mac / "Demo").mkdir()
        (self.mac / "Demo/Demo_Camelot.toc").write_text("## Version: 1.2.0-dev6\n")
        with patch.object(stage, "refresh_search_index"):
            self.stage("--mirror")
        self.assertEqual(self.version(self.mac, "forever"), "1.2.0-dev7")
        self.assertEqual(self.version(self.mirror["forever"], "forever"), "1.2.0-dev7")
        self.assertFalse((self.pc["forever"] / "Demo").exists())

    def test_number_counts_the_pc_the_mirror_and_the_other_client(self):
        for root, number in ((self.pc["forever"], 7), (self.mirror["retail"], 4)):
            (root / "Demo").mkdir()
            (root / "Demo/Demo.toc").write_text(f"## Version: 1.2.0-dev{number}\n")
        self.assertIn("1.2.0-dev8", self.stage("--client", "retail"))

    def test_a_bad_upload_changes_nothing(self):
        self.stage("--everywhere")
        with patch.dict(os.environ, {"FAKE_CORRUPT": "1"}), self.assertRaises(SystemExit) as failed:
            self.stage("--everywhere")
        self.assertIn("Nothing was changed", str(failed.exception))
        for places in (self.pc, self.bianca):
            for client, root in places.items():
                self.assertEqual(self.version(root, client), "1.2.0-dev1")
        self.stage("--everywhere")
        self.assertFalse((self.pc["retail"] / ".Demo.new").exists(), "the failed upload is cleaned up next time")

    def test_a_failed_swap_puts_the_old_copy_back(self):
        self.stage()
        fail = 'retail-iface rename "/AddOns/.Demo.new"'
        with patch.dict(os.environ, {"FAKE_FAIL": fail}), self.assertRaises(SystemExit) as failed:
            self.stage()
        self.assertIn("Mythic retail", str(failed.exception))
        self.assertEqual(self.version(self.pc["retail"], "retail"), "1.2.0-dev1")
        self.assertEqual(self.version(self.pc["forever"], "forever"), "1.2.0-dev2")

    def test_pc_off_says_so(self):
        with patch.dict(os.environ, {"FAKE_FAIL": "ls"}), self.assertRaises(SystemExit) as failed:
            self.stage()
        self.assertIn("--mirror", str(failed.exception))

    def test_unseen_files_stop_a_delete(self):
        self.stage()
        shutil.copytree(self.pc["retail"] / "Demo", self.pc["retail"] / ".Demo.previous")
        share = mythic.interface("retail")
        copy = self.temp / "copy"
        share.fetch("/AddOns/.Demo.previous", copy)
        (self.pc["retail"] / ".Demo.previous/new.txt").write_text("kept")
        with self.assertRaises(mythic.SftpError):
            share.run(*share.delete_commands("/AddOns/.Demo.previous", copy))
        self.assertTrue((self.pc["retail"] / ".Demo.previous/new.txt").exists())

    def test_settings_come_from_every_account(self):
        for path in ("A/SavedVariables", "B/Realm/Char/SavedVariables"):
            folder = self.temp / "pc/retail-wtf/Account" / path
            folder.mkdir(parents=True)
            (folder / "Demo.lua").write_text('DemoDB = {\n["scale"] = 1,\n}\n')
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.assertEqual(mythic.settings("Demo", "retail", "scale", self.temp / "saved"), 0)
        self.assertEqual(out.getvalue().count('["scale"] = 1'), 2)
        self.assertTrue((self.temp / "saved/B/Realm/Char/SavedVariables/Demo.lua").is_file())

    def check(self) -> tuple[int, str]:
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = mythic.check(["Demo"])
        return code, out.getvalue()

    def install(self, version: str) -> None:
        (self.pc["retail"] / "Demo/Demo.toc").write_text(f"## Version: {version}\nCore.lua\n")

    def tag(self, version: str, at: int) -> None:
        git = ["git", "-C", str(self.source), "-c", "user.name=t", "-c", "user.email=t@example.com"]
        dates = {**os.environ, "GIT_COMMITTER_DATE": f"{at} +0000", "GIT_AUTHOR_DATE": f"{at} +0000"}
        subprocess.run([*git, "init", "-q"], check=True)
        subprocess.run([*git, "commit", "-q", "--allow-empty", "-m", version], check=True, env=dates)
        subprocess.run([*git, "tag", f"v{version}"], check=True)

    def test_check_notices_a_replaced_or_missing_build(self):
        self.stage()
        self.assertEqual(self.check(), (0, "Everything staged is still in place.\n"))
        self.tag("1.1.0", 1_000_000_000)
        self.install("1.1.0")
        code, text = self.check()
        self.assertEqual(code, 1)
        self.assertIn("Demo on Mythic retail: 1.2.0-dev1 was staged, 1.1.0 has replaced it", text)
        shutil.rmtree(self.pc["retail"] / "Demo")
        self.assertIn("has gone", self.check()[1])

    def test_check_accepts_the_release_and_mentions_an_old_dev_build(self):
        self.stage()
        self.tag("1.2.0", 4_000_000_000)
        self.install("1.2.0")
        code, text = self.check()
        self.assertEqual(code, 0)
        self.assertNotIn("retail", text)
        self.assertIn("Demo on Mythic forever: still on 1.2.0-dev1, and 1.2.0 is out", text)

    def test_check_accepts_a_dev_build_newer_than_its_base(self):
        self.tag("1.2.0", 1_000_000_000)
        self.stage()
        self.assertEqual(self.check(), (0, "Everything staged is still in place.\n"))

    def test_settings_for_one_character_and_saved_errors(self):
        folder = self.temp / "pc/retail-wtf/Account/A/SavedVariables"
        folder.mkdir(parents=True)
        (folder / "Demo.lua").write_text(
            'DemoDB = {\n["chars"] = {\n["Batty - Frostmourne"] = { ["scale"] = 2 },\n["Other - Frostmourne"] = { ["scale"] = 3 },\n},\n}\n')
        (folder / "!BugGrabber.lua").write_text(
            'BugGrabberDB = { ["errors"] = {\n{ ["message"] = "Demo/Core.lua:7: boom", ["stack"] = "[Interface/AddOns/Demo/Core.lua]:7: in f", ["counter"] = 4, ["time"] = "2026/12/25" },\n'
            '{ ["message"] = "Else/Core.lua:1: other", ["stack"] = "" },\n} }\n')
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            mythic.settings("Demo", "retail", None, self.temp / "saved", "batty")
            mythic.errors("Demo", "retail")
        text = out.getvalue()
        self.assertIn("scale = 2", text)
        self.assertNotIn("scale = 3", text)
        self.assertIn("4x  Demo/Core.lua:7: boom", text)
        self.assertNotIn("other", text)


class UnreadableRoot(unittest.TestCase):
    def test_a_failed_drive_only_stops_a_full_stage(self):
        with tempfile.TemporaryDirectory() as temp:
            good, bad, toc = Path(temp) / "good", Path(temp) / "bad", Path(temp) / "Demo.toc"
            toc.write_text("## Version: 1.0.0\n")
            (good / "Demo").mkdir(parents=True)
            (good / "Demo" / "Demo.toc").write_text("## Version: 1.0.0-dev3\n")
            real = Path.is_dir

            def is_dir(path):
                if bad in path.parents:
                    raise OSError(5, "Input/output error")
                return real(path)

            with patch.object(Path, "is_dir", is_dir), contextlib.redirect_stdout(io.StringIO()) as out:
                self.assertEqual(stage.dev_version(toc, "Demo", [bad, good], skip_unreadable=True), "1.0.0-dev4")
                self.assertIn(str(bad), out.getvalue())
                with self.assertRaises(OSError):
                    stage.dev_version(toc, "Demo", [bad, good])


if __name__ == "__main__":
    unittest.main()
