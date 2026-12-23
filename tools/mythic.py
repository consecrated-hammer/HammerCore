#!/usr/bin/env python3
"""Read addon versions and saved settings straight from the gaming PC. Read-only.

Usage: mythic.py versions [Addon ...]
       mythic.py settings <Addon> [--client retail|forever] [--find TEXT] [--output DIR]

versions lists what is installed for each client, beside the other person's
Syncthing copy. With no names it covers every addon in the source folder.

settings copies the addon's SavedVariables (account and per-character) to DIR,
or a new temporary folder, and prints each path and when the game last wrote
it. WoW writes them only on logout, exit or /reload. --find prints the matching
lines. It works for any installed addon.

Host, logins and shares come from TARGETS, which lives in a private repository.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
from pathlib import Path

TARGETS = Path("/mnt/docker/infra/config/wow-addons/stage-targets.json")
ADDON_SOURCES = Path("/mnt/docker/apps/wow-addons")
CLIENTS = ("retail", "forever")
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

    def __init__(self, config: dict, login: str) -> None:
        self.command = ["sftp", "-q", "-b", "-", "-o", "StrictHostKeyChecking=yes",
                        "-o", f"HostKeyAlias={config['host_key_alias']}", "-o", "IdentitiesOnly=yes",
                        "-o", "ConnectTimeout=10", "-i", config["identity"], f"{login}@{config['host']}"]

    def run(self, *commands: str, timeout: int = 300) -> str:
        try:
            result = subprocess.run(self.command, input="\n".join(commands) + "\n",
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
    """Copy the TOCs of the /AddOns folders that exist, in one connection."""
    present = share.names("/AddOns")
    found, commands = {}, []
    for folder in folders:
        if folder in present:
            found[folder] = destination / folder
            found[folder].mkdir(parents=True)
            commands.append(f"-get /AddOns/{plain_name(folder)}/*.toc {quote(found[folder])}")
    if commands:
        share.run(*commands)
    return found


def own_addons() -> list[str]:
    return sorted(p.name for p in ADDON_SOURCES.iterdir() if (p / ".git").is_dir()
                  and any((p / f"{p.name}{suffix}.toc").is_file() for suffix in ("", "_Camelot")))


def versions(names: list[str]) -> int:
    names = names or own_addons()
    others = targets().get("bianca", {})
    with tempfile.TemporaryDirectory() as temp, ThreadPoolExecutor() as pool:
        jobs = {c: pool.submit(fetch_tocs, interface(c), names, Path(temp) / c) for c in CLIENTS}
        found = {c: job.result() for c, job in jobs.items()}
        rows = [["Addon", "Mythic Retail", "Mythic Forever", "Bianca Retail", "Bianca Forever"]]
        for name in names:
            row = [name] + [toc_version(found[c][name], name, c) if name in found[c] else None for c in CLIENTS]
            row += [toc_version(Path(others[c]) / name, name, c) if c in others else None for c in CLIENTS]
            rows.append([cell or "-" for cell in row])
    widths = [max(len(row[i]) for row in rows) for i in range(len(rows[0]))]
    for row in rows:
        print("  ".join(cell.ljust(width) for cell, width in zip(row, widths)).rstrip())
    return 0


def settings(name: str, client: str, find: str | None, output: Path | None) -> int:
    plain_name(name)
    config = targets()["mythic"]
    share = Share(config, config["logins"][client]["wtf"])
    listing = share.run(*(f"-ls -1 /Account/{depth}/SavedVariables/{name}.lua" for depth in ("*", "*/*/*")))
    paths = [line.strip() for line in listing.splitlines() if line.startswith("/Account/")]
    if not paths:
        print(f"No saved settings for {name} on {client}.")
        return 1
    output = output or Path(tempfile.mkdtemp(prefix=f"{name}-{client}-settings-"))
    local = [output / path.removeprefix("/Account/") for path in paths]
    for path in local:
        path.parent.mkdir(parents=True, exist_ok=True)
    share.run(*(f"get -p {quote(remote)} {quote(path)}" for remote, path in zip(paths, local)))
    for path in local:
        saved = datetime.fromtimestamp(path.stat().st_mtime).strftime("%Y-%m-%d %H:%M")
        print(f"{path}  saved {saved}, {path.stat().st_size:,} bytes")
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
    saved = commands.add_parser("settings", help="copy an addon's saved settings here")
    saved.add_argument("addon")
    saved.add_argument("--client", choices=CLIENTS, default="retail")
    saved.add_argument("--find", metavar="TEXT", help="print lines containing TEXT")
    saved.add_argument("--output", type=Path)
    args = parser.parse_args()
    try:
        if args.command == "versions":
            return versions(args.addons)
        return settings(args.addon, args.client, args.find, args.output)
    except SftpError as exc:
        print(f"Mythic: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
