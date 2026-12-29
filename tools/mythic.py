#!/usr/bin/env python3
"""Read addon versions, settings and errors straight from the gaming PC. Read-only.

Usage: mythic.py versions [Addon ...]
       mythic.py check [Addon ...]
       mythic.py settings <Addon> [--client retail|forever] [--character NAME] [--find TEXT] [--output DIR]
       mythic.py errors <Addon> [--client retail|forever]

versions lists what is installed for each client, beside the other person's
Syncthing copy. With no names it covers every addon in the source folder.

check compares what is installed on both PCs with what stage.py last put there,
and exits 1 when a dev build has been replaced, usually by CurseForge updating
the addon, or has gone. It also says when a dev build's release is out.

settings copies the addon's SavedVariables (account and per-character) to DIR,
or a new temporary folder, and prints each path and when the game last wrote
it. WoW writes them only on logout, exit or /reload. --find prints the matching
lines, and --character prints what is saved under that character's name. It
works for any installed addon.

errors prints the Lua errors BugGrabber has saved that involve the addon.

Host, logins and shares come from TARGETS, which lives in a private repository.
"""

from __future__ import annotations

import argparse
import fcntl
import json
import re
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
from pathlib import Path

TARGETS = Path("/mnt/docker/infra/config/wow-addons/stage-targets.json")
ADDON_SOURCES = Path("/mnt/docker/apps/wow-addons")
STAGED = Path.home() / ".local/state/wow-addons/staged.json"
SAVED_LUA = Path(__file__).resolve().parent / "saved.lua"
CLIENTS = ("retail", "forever")
DEV = re.compile(r"-dev-?\d+$")
VERSION = re.compile(r"^## Version:\s*(.+?)\s*$", re.MULTILINE)


class SftpError(RuntimeError):
    pass


def targets() -> dict:
    try:
        return json.loads(TARGETS.read_text(encoding="utf-8"))
    except OSError as exc:
        raise SystemExit(f"can't read the stage targets: {exc}") from None


def quote(path: object) -> str:
    text = str(path)
    # Inside quotes sftp takes everything else literally, globs included.
    if re.search(r'["\\\r\n]', text):
        raise SftpError(f"unsupported character in path: {text!r}")
    return f'"{text}"'


def plain_name(name: str) -> str:
    """A folder name that is safe unquoted, for the commands that need a glob."""
    if not re.fullmatch(r"[\w.!+-]+", name):
        raise SftpError(f"unsupported addon folder name: {name!r}")
    return name


class Share:
    """One SFTP login on the PC. Commands run as one batch and stop on failure."""

    addons = "/AddOns"
    start: tuple[str, ...] = ()

    def __init__(self, config: dict, login: str) -> None:
        self.command = ["sftp", "-q", "-b", "-", "-o", "StrictHostKeyChecking=yes",
                        "-o", f"HostKeyAlias={config['host_key_alias']}", "-o", "IdentitiesOnly=yes",
                        "-o", "ConnectTimeout=10", "-i", config["identity"], f"{login}@{config['host']}"]

    def run(self, *commands: str, timeout: int = 300) -> str:
        try:
            result = subprocess.run(self.command, input="\n".join([*self.start, *commands]) + "\n",
                                    capture_output=True, text=True, timeout=timeout)
        except subprocess.TimeoutExpired:
            raise SftpError(f"no answer from the PC after {timeout}s") from None
        if result.returncode:
            lines = [line for line in result.stderr.splitlines() if line.strip()]
            raise SftpError(lines[-1] if lines else f"sftp exited {result.returncode}")
        return result.stdout

    def names(self, folder: str) -> set[str]:
        out = self.run(f"ls -1a {quote(folder)}")
        return {line.strip().rsplit("/", 1)[-1] for line in out.splitlines()
                if line.strip() and not line.startswith("sftp>")} - {".", ".."}

    def fetch(self, folder: str, destination: Path) -> None:
        self.run(f"get -r {quote(folder)} {quote(destination)}")

    def delete_commands(self, folder: str, listing: Path) -> list[str]:
        """Remove exactly the files in a local copy of folder, then its directories.

        Anything the copy missed makes rmdir fail, so nothing unseen is deleted.
        """
        entries = sorted(listing.rglob("*"), key=lambda p: len(p.parts), reverse=True)
        remote = [(p, quote(f"{folder}/{p.relative_to(listing).as_posix()}")) for p in entries]
        return ([f"rm {name}" for path, name in remote if not path.is_dir()]
                + [f"rmdir {name}" for path, name in remote if path.is_dir()] + [f"rmdir {quote(folder)}"])


class AliasShare(Share):
    """A login that ~/.ssh/config describes, working inside one folder there."""

    addons = "AddOns"

    def __init__(self, host: str, folder: str) -> None:
        # The keepalives give up on a laptop that goes to sleep partway.
        self.command = ["sftp", "-q", "-b", "-", "-o", "ConnectTimeout=5", "-o", "ServerAliveInterval=5",
                        "-o", "ServerAliveCountMax=3", host]
        self.start = (f"cd {quote(folder)}",)


def macbook(client: str) -> Share | None:
    """Kevin's MacBook, for the clients it has. It may be asleep or away."""
    config = targets().get("macbook", {})
    folder = config.get("enabled", True) and config.get("interface", {}).get(client)
    return AliasShare(config["ssh_host"], folder) if folder else None


def interface(client: str) -> Share:
    config = targets()["mythic"]
    return Share(config, config["logins"][client]["interface"])


def toc_version(folder: Path, name: str, client: str) -> str | None:
    """The version that client shows: _Camelot is WoW Forever's TOC."""
    order = [f"{name}_Camelot.toc", f"{name}.toc"] if client == "forever" else [f"{name}.toc", f"{name}_Mainline.toc"]
    for toc in order:
        if (folder / toc).is_file():
            found = VERSION.search((folder / toc).read_text(encoding="utf-8", errors="replace"))
            return found.group(1) if found else "no version"
    return None


def fetch_tocs(share: Share, folders: list[str], destination: Path) -> dict[str, Path]:
    """Copy the TOCs of the AddOns folders that exist, in one connection."""
    present = share.names(share.addons)
    found, commands = {}, []
    for folder in folders:
        if folder in present:
            found[folder] = destination / folder
            found[folder].mkdir(parents=True)
            commands.append(f"-get {share.addons}/{plain_name(folder)}/*.toc {quote(found[folder])}")
    if commands:
        share.run(*commands)
    return found


def own_addons() -> list[str]:
    return sorted(p.name for p in ADDON_SOURCES.iterdir() if (p / ".git").is_dir()
                  and any((p / f"{p.name}{suffix}.toc").is_file() for suffix in ("", "_Camelot")))


def installed(names: list[str]) -> dict[str, dict[str, str | None]]:
    """{addon: {"Mythic retail": version, ...}} for both PCs."""
    others = targets().get("bianca", {})
    with tempfile.TemporaryDirectory() as temp, ThreadPoolExecutor() as pool:
        jobs = {c: pool.submit(fetch_tocs, interface(c), names, Path(temp) / c) for c in CLIENTS}
        found = {c: job.result() for c, job in jobs.items()}
        rows = {}
        for name in names:
            rows[name] = {f"Mythic {c}": toc_version(found[c][name], name, c) if name in found[c] else None
                          for c in CLIENTS}
            rows[name].update({f"Bianca {c}": toc_version(Path(others[c]) / name, name, c) if c in others else None
                               for c in CLIENTS})
    return rows


def versions(names: list[str]) -> int:
    rows = [["Addon", "Mythic Retail", "Mythic Forever", "Bianca Retail", "Bianca Forever"]]
    for name, found in installed(names or own_addons()).items():
        rows.append([name] + [version or "-" for version in found.values()])
    widths = [max(len(row[i]) for row in rows) for i in range(len(rows[0]))]
    for row in rows:
        print("  ".join(cell.ljust(width) for cell, width in zip(row, widths)).rstrip())
    return 0


def staged() -> dict:
    return json.loads(STAGED.read_text(encoding="utf-8")) if STAGED.is_file() else {}


def record_staged(name: str, version: str, places: list[str]) -> None:
    """Remember what stage.py put where, for check."""
    STAGED.parent.mkdir(parents=True, exist_ok=True)
    with (STAGED.parent / "staged.lock").open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        record = staged()
        for place in places:
            record.setdefault(name, {})[place] = {"version": version, "at": int(time.time())}
        part = STAGED.with_suffix(".part")
        part.write_text(json.dumps(record, indent=1, sort_keys=True) + "\n", encoding="utf-8")
        part.replace(STAGED)


def released_at(name: str, version: str) -> int | None:
    """When that version was tagged, or None if it hasn't been."""
    result = subprocess.run(["git", "-C", str(ADDON_SOURCES / name), "for-each-ref", "--format=%(creatordate:unix)",
                             f"refs/tags/v{version}"], capture_output=True, text=True)
    return int(result.stdout) if result.stdout.strip() else None


def verdict(name: str, now: str | None, last: dict | None) -> tuple[str, bool] | None:
    """What to say about one installed copy, and whether it's a problem."""
    if last and now != last["version"]:
        if now is None:
            return f"{last['version']} was staged and has gone", True
        released = None if DEV.search(now) else released_at(name, now)
        if released is None or released < last["at"]:
            return f"{last['version']} was staged, {now} has replaced it", True
        return None  # the release that came after the dev build
    base = DEV.sub("", now or "")
    if now and base != now and released_at(name, base):
        # A dev build staged after its base was released is newer than it.
        if not last or released_at(name, base) > last["at"]:
            return f"still on {now}, and {base} is out", False
    return None


def check(names: list[str]) -> int:
    record, wrong, said = staged(), False, False
    for name, places in installed(names or own_addons()).items():
        for place, now in places.items():
            found = verdict(name, now, record.get(name, {}).get(place))
            if found:
                said, wrong = True, wrong or found[1]
                print(f"{'!' if found[1] else ' '} {name} on {place}: {found[0]}")
    if not said:
        print("Everything staged is still in place.")
    return 1 if wrong else 0


def saved_files(name: str, client: str, output: Path) -> list[Path]:
    """Copy an addon's SavedVariables, from every account and character."""
    plain_name(name)
    config = targets()["mythic"]
    share = Share(config, config["logins"][client]["wtf"])
    listing = share.run(*(f"-ls -1 /Account/{depth}/SavedVariables/{name}.lua" for depth in ("*", "*/*/*")))
    paths = [line.strip() for line in listing.splitlines() if line.startswith("/Account/")]
    local = [output / path.removeprefix("/Account/") for path in paths]
    for path in local:
        path.parent.mkdir(parents=True, exist_ok=True)
    if paths:
        share.run(*(f"get -p {quote(remote)} {quote(path)}" for remote, path in zip(paths, local)))
    return local


def read_saved(mode: str, path: Path, wanted: str) -> str:
    result = subprocess.run(["lua5.1", str(SAVED_LUA), mode, str(path), wanted], capture_output=True, text=True,
                            errors="replace")
    if result.returncode:
        raise SystemExit(f"can't read {path}: {result.stderr.strip()}")
    return result.stdout


def when(path: Path) -> str:
    return datetime.fromtimestamp(path.stat().st_mtime).strftime("%Y-%m-%d %H:%M")


def errors(name: str, client: str) -> int:
    plain_name(name)
    with tempfile.TemporaryDirectory() as temp:
        files = saved_files("!BugGrabber", client, Path(temp))
        if not files:
            print(f"BugGrabber has saved nothing on {client}.")
            return 1
        for path in files:
            text = read_saved("errors", path, name)
            print(f"{path.relative_to(temp).parts[0]} on {client}, saved {when(path)}: "
                  + ("" if text else f"no {name} errors"))
            print(text, end="")
    return 0


def settings(name: str, client: str, find: str | None, output: Path | None, character: str | None = None) -> int:
    output = output or Path(tempfile.mkdtemp(prefix=f"{plain_name(name)}-{client}-settings-"))
    files = saved_files(name, client, output)
    if not files:
        print(f"No saved settings for {name} on {client}.")
        return 1
    for path in files:
        print(f"{path}  saved {when(path)}, {path.stat().st_size:,} bytes")
        if character:
            parts = path.relative_to(output).parts  # account, realm, character, ...
            if len(parts) == 5 and parts[2].lower() == character.lower():
                print(path.read_text(encoding="utf-8", errors="replace"), end="")
            elif len(parts) == 3:
                print(read_saved("character", path, character), end="")
        if find:
            for number, line in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
                if find.lower() in line.lower():
                    print(f"  {number}: {line.strip()[:300]}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    listing = commands.add_parser("versions", help="installed versions on both PCs")
    listing.add_argument("addons", nargs="*")
    checking = commands.add_parser("check", help="has anything replaced a staged build?")
    checking.add_argument("addons", nargs="*")
    broken = commands.add_parser("errors", help="Lua errors BugGrabber saved for an addon")
    broken.add_argument("addon")
    broken.add_argument("--client", choices=CLIENTS, help="default: both")
    saved = commands.add_parser("settings", help="copy an addon's saved settings here")
    saved.add_argument("addon")
    saved.add_argument("--client", choices=CLIENTS, default="retail")
    saved.add_argument("--character", metavar="NAME", help="print what is saved under this character's name")
    saved.add_argument("--find", metavar="TEXT", help="print lines containing TEXT")
    saved.add_argument("--output", type=Path)
    args = parser.parse_args()
    try:
        if args.command == "versions":
            return versions(args.addons)
        if args.command == "check":
            return check(args.addons)
        if args.command == "errors":
            return min(errors(args.addon, client) for client in ([args.client] if args.client else CLIENTS))
        return settings(args.addon, args.client, args.find, args.output, args.character)
    except SftpError as exc:
        print(f"Mythic: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
