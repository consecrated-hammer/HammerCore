"""Where stage.py installs a build: a PC or Mac over SFTP, or a Syncthing share.

Both work in two steps. prepare() copies the build to .<Name>.new beside the
installed addon and compares every byte. swap() then makes it live by renaming
folders, and deletes the old copy once the new one checks out. Until then the
old copy is .<Name>.previous, so a failed swap can put it back.
Nothing installed changes until every target has prepared.
"""

from __future__ import annotations

import os
import shutil
import tempfile
from pathlib import Path

from mythic import SftpError, Share, fetch_tocs, toc_version


class StageError(RuntimeError):
    pass


def contents(folder: Path) -> dict[str, bytes]:
    return {p.relative_to(folder).as_posix(): p.read_bytes() for p in folder.rglob("*") if p.is_file()}


def check_copy(package: Path, copy: Path) -> None:
    want, got = contents(package), contents(copy)
    wrong = sorted(name for name in want.keys() | got.keys() if want.get(name) != got.get(name))
    if wrong:
        raise StageError(f"{len(wrong)} file(s) differ after copying, starting with {wrong[0]}")


class SftpTarget:
    def __init__(self, label: str, client: str, share: Share) -> None:
        self.label, self.client, self.share = label, client, share
        self.remove_previous: list[str] = []
        self.installed = False

    def _delete_commands(self, folder: str) -> list[str]:
        with tempfile.TemporaryDirectory() as temp:
            self.share.fetch(folder, Path(temp) / "copy")
            return self.share.delete_commands(folder, Path(temp) / "copy")

    def prepare(self, package: Path) -> None:
        name = package.name
        new, previous = f"{self.share.addons}/.{name}.new", f"{self.share.addons}/.{name}.previous"
        present = self.share.names(self.share.addons)
        self.installed = name in present
        if f".{name}.new" in present:
            self.share.run(*self._delete_commands(new))
        self.share.run(f'put -r "{package}" "{new}"')
        with tempfile.TemporaryDirectory() as temp:
            self.share.fetch(new, Path(temp) / "copy")
            check_copy(package, Path(temp) / "copy")
        if self.installed and f".{name}.previous" in present:
            self.remove_previous = self._delete_commands(previous)

    def swap(self, package: Path, version: str) -> None:
        name = package.name
        live, new, previous = f'"{self.share.addons}/{name}"', f'"{self.share.addons}/.{name}.new"', f'"{self.share.addons}/.{name}.previous"'
        if self.installed:
            self.share.run(*self.remove_previous, f"rename {live} {previous}")
        try:
            self.share.run(f"rename {new} {live}")
        except SftpError:
            if self.installed and name not in self.share.names(self.share.addons):
                self.share.run(f"rename {previous} {live}")
            raise
        with tempfile.TemporaryDirectory() as temp:
            fetch_tocs(self.share, [name], Path(temp))
            confirm(Path(temp) / name, name, self.client, version)
        if self.installed:
            self.share.run(*self._delete_commands(f"{self.share.addons}/.{name}.previous"))


class FolderTarget:
    def __init__(self, label: str, client: str, root: Path) -> None:
        self.label, self.client, self.root = label, client, root

    def prepare(self, package: Path) -> None:
        # Never create the root: a missing one means the share isn't mounted.
        if not self.root.is_dir():
            raise StageError(f"{self.root} is missing; is the Syncthing share mounted?")
        new = self.root / f".{package.name}.new"
        if new.exists():
            shutil.rmtree(new)
        shutil.copytree(package, new)
        check_copy(package, new)

    def swap(self, package: Path, version: str) -> None:
        name = package.name
        live, new, previous = self.root / name, self.root / f".{name}.new", self.root / f".{name}.previous"
        if live.exists():
            if previous.exists():
                shutil.rmtree(previous)
            os.replace(live, previous)
        try:
            os.replace(new, live)
        except OSError:
            if previous.exists() and not live.exists():
                os.replace(previous, live)
            raise
        confirm(live, name, self.client, version)
        if previous.exists():
            shutil.rmtree(previous)


def confirm(folder: Path, name: str, client: str, version: str) -> None:
    found = toc_version(folder, name, client)
    if found != version:
        raise StageError(f"installed copy says {found}, expected {version}")
