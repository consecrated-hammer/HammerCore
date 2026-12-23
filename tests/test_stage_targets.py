#!/usr/bin/env python3
"""stage.py's default mode and mythic.py, against a stand-in sftp on local folders."""

from __future__ import annotations

import contextlib
import io
import json
import os
import shutil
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
far = lambda p: root + p
for line in sys.stdin.read().splitlines():
    print("sftp> " + line)
    soft, line = line.startswith("-"), line.lstrip("-")
    words = shlex.split(line)
    args = [w for w in words[1:] if not w.startswith("-")]
    try:
        if os.environ.get("FAKE_FAIL") and os.environ["FAKE_FAIL"] in root + " " + line:
            raise OSError("told to fail")
        if words[0] == "ls":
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
        for folder in [*self.pc.values(), *self.bianca.values(), *self.mirror.values()]:
            folder.mkdir(parents=True)
        config = self.temp / "targets.json"
        config.write_text(json.dumps({
            "mythic": {"host": "pc", "host_key_alias": "pc", "identity": "key",
                       "logins": {c: {"interface": f"{c}-iface", "wtf": f"{c}-wtf"} for c in mythic.CLIENTS}},
            "bianca": {c: str(p) for c, p in self.bianca.items()}}))
        self.source = self.temp / "src/Demo"
        (self.source / "Art").mkdir(parents=True)
        (self.source / "Art/a [1] b.tga").write_bytes(b"\0art")
        (self.source / "Core.lua").write_text("local x = 1\n")
        for toc in ("Demo.toc", "Demo_Camelot.toc"):
            (self.source / toc).write_text("## Version: 1.2.0\nCore.lua\n")
        clients = {c: (self.mirror[c], stage.CLIENTS[c][1]) for c in mythic.CLIENTS}
        for change in (patch.object(mythic, "TARGETS", config), patch.object(stage, "CLIENTS", clients),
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


if __name__ == "__main__":
    unittest.main()
