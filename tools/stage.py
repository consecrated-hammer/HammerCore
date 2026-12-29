#!/usr/bin/env python3
"""Stage a dev build of an addon on Mythic, Kevin's MacBook and in Bianca's Syncthing shares.

Usage: stage.py <addon-dir> [--client retail|forever|both] [--everywhere | --mythic-only] [--discord [--note TEXT]]
       stage.py <addon-dir> --mirror | --output DIR

By default it stages every client the addon ships a TOC for: straight to
Mythic over SFTP, and to Bianca's copy when the addon is already installed
there. The MacBook gets every addon for the clients it has, and is skipped with
a message when it's asleep or away. --everywhere adds the addon for Bianca too. Every copy is read back and
compared before anything installed changes, and `mythic.py check` later says if
something has replaced it. No rollback copy is kept: to go
back, stage an older commit from git.

--mythic-only leaves Bianca's copy and the MacBook alone.
--mirror writes to Kevin's Syncthing folders instead of Mythic, for when it's
off. The MacBook still gets the build.
--output builds into DIR and installs nothing.

Each client receives the whole runtime folder with every TOC, and the TOC
that client loads is stamped with an incrementing -devN version, so an
in-game `/<cmd> version` identifies exactly which build is loaded. The number
is one above the highest found on Mythic, on the MacBook, in the mirror and in
Bianca's shares.
"""

from __future__ import annotations

import argparse
import contextlib
import fcntl
import os
import re
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mythic  # noqa: E402
from stage_targets import FolderTarget, SftpTarget, StageError  # noqa: E402

CLIENTS = {
    "retail": (Path("/mnt/backup/syncthing/kevin/wow-interface/AddOns"), "{name}.toc"),
    "forever": (Path("/mnt/backup/syncthing/kevin/wow-forever-interface/AddOns"), "{name}_Camelot.toc"),
}
ADDON_SOURCES = Path("/mnt/docker/apps/wow-addons")
RUNTIME_SUFFIXES = {".lua", ".xml", ".tga", ".blp", ".ogg", ".mp3", ".wav", ".ttf"}
EXCLUDED_PARTS = {".git", ".github", ".scratch", "tests", "tools", "docs", "data", "media", "__pycache__"}


def copy_runtime(source: Path, destination: Path) -> None:
    for path in source.rglob("*"):
        if not path.is_file():
            continue
        relative = path.relative_to(source)
        if any(part.startswith(".") or part in EXCLUDED_PARTS for part in relative.parts):
            continue
        if path.suffix.lower() not in RUNTIME_SUFFIXES:
            continue
        target = destination / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(path, target)
    for toc in source.glob("*.toc"):
        shutil.copy2(toc, destination / toc.name)


def dev_version(toc: Path, name: str, roots: list[Path], skip_unreadable: bool = False) -> str:
    """The next -devN, one above the highest seen in any client.

    Every TOC of the installed copy and of a set-aside `.Name.previous` copy
    counts, in every client root, so an interrupted swap never resets the
    number and both clients carry the same version. With skip_unreadable, a
    root on a failed drive is reported and left out.
    """
    match = re.search(r"^## Version:\s*(.+?)\s*$", toc.read_text(encoding="utf-8"), re.MULTILINE)
    if not match:
        raise SystemExit(f"TOC has no Version metadata: {toc}")
    base = re.sub(r"-dev-?\d+$", "", match.group(1))
    highest = 0
    pattern = re.compile(r"^## Version:\s*" + re.escape(base) + r"-dev-?(\d+)\s*$", re.MULTILINE)
    for root in roots:
        try:
            for folder in (root / name, root / f".{name}.previous"):
                if not folder.is_dir():
                    continue
                for installed in folder.glob("*.toc"):
                    for found in pattern.findall(installed.read_text(encoding="utf-8", errors="replace")):
                        highest = max(highest, int(found))
        except OSError as exc:
            if not skip_unreadable:
                raise
            print(f"Couldn't read {root}, so its dev number wasn't counted: {exc.strerror}", flush=True)
    return f"{base}-dev{highest + 1}"


def stage(source: Path, name: str, output: Path, toc_name: str, version: str) -> None:
    selected = source / toc_name
    if not selected.is_file():
        raise SystemExit(f"missing {toc_name} in {source}")
    output = output.resolve()
    if output == source or source in output.parents:
        raise SystemExit("output must be outside the source repository")
    destination = output / name
    output.mkdir(parents=True, exist_ok=True)
    stage_root = Path(tempfile.mkdtemp(prefix=f".{name}.stage-", dir=output))
    staged = stage_root / name
    backup = output / f".{name}.previous"
    try:
        staged.mkdir()
        copy_runtime(source, staged)
        staged_toc = staged / toc_name
        staged_toc.write_text(re.sub(r"^## Version:\s*.+?$", f"## Version: {version}",
                                     staged_toc.read_text(encoding="utf-8"), flags=re.MULTILINE),
                              encoding="utf-8")
        if backup.exists():
            shutil.rmtree(backup)
        if destination.exists():
            os.replace(destination, backup)
        try:
            os.replace(staged, destination)
        except BaseException:
            if backup.exists() and not destination.exists():
                os.replace(backup, destination)
            raise
        if backup.exists():
            shutil.rmtree(backup)
    finally:
        if stage_root.exists():
            shutil.rmtree(stage_root)


def refresh_search_index(source: Path) -> None:
    if source.parent != ADDON_SOURCES:
        return
    command = Path.home() / ".local/bin/akw-search-poc"
    # The sync refuses to publish if any indexed file changes while it runs,
    # which other sessions cause, so one more try usually gets there.
    for last in (False, True):
        try:
            subprocess.run([str(command), "code", "sync"], env={**os.environ, "AKW_FASTEMBED_PROVIDER": "cuda"},
                           stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, timeout=300, check=True)
        except (OSError, subprocess.SubprocessError) as exc:
            if last or isinstance(exc, (OSError, subprocess.TimeoutExpired)):
                reason = (getattr(exc, "stderr", None) or str(exc)).strip().splitlines()[-1]
                print(f"Staged successfully. Code search refresh failed ({reason}).", file=sys.stderr)
                return
        else:
            print("Code search index refreshed with CUDA.")
            return


@contextlib.contextmanager
def only_one(name: str):
    """Two sessions staging one addon would pick the same number."""
    with open(Path(tempfile.gettempdir()) / f"hammercore-stage-{name}.lock", "a") as stream:
        try:
            fcntl.flock(stream, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise SystemExit(f"{name} is already being staged") from None
        yield


def each(work, targets: list) -> list[str]:
    """Run work on every target at once and return what failed."""
    def attempt(target):
        try:
            work(target)
        except (StageError, mythic.SftpError, OSError) as exc:
            return f"{target.label} {target.client}: {exc}"
    with ThreadPoolExecutor() as pool:
        return [problem for problem in pool.map(attempt, targets) if problem]


def macbook_targets(name: str, clients: list[str], temp: Path) -> tuple[list, list[Path]]:
    """The MacBook's targets if it answers, and copies of its TOCs for the dev number."""
    found, roots = [], []
    for client in CLIENTS:
        share = mythic.macbook(client)
        if not share:
            continue
        root = temp / f"macbook-{client}"
        try:
            mythic.fetch_tocs(share, [name, f".{name}.previous"], root)
        except mythic.SftpError as exc:
            if client in clients:
                print(f"Skipped MacBook {client}: {exc}", flush=True)
            continue
        roots.append(root)
        if client in clients:
            found.append(SftpTarget("MacBook", client, share))
    return found, roots


def stage_macbook(name: str, version: str, targets: list, packages: dict[str, Path]) -> list[str]:
    """Stage to the MacBook on its own, so it can't hold up the other copies."""
    def work(target):
        target.prepare(packages[target.client] / name)
        target.swap(packages[target.client] / name, version)
    problems = each(work, targets)
    done = [t for t in targets if not any(p.startswith(f"{t.label} {t.client}:") for p in problems)]
    mythic.record_staged(name, version, [f"{t.label} {t.client}" for t in done])
    for target in done:
        print(f"Staged {name} {version} on {target.label} {target.client}", flush=True)
    return problems


def install(source: Path, name: str, clients: list[str], everywhere: bool, packages: Path,
            mythic_only: bool = False) -> str:
    """Stage to Mythic, Bianca and the MacBook, or just Mythic. Leaves the build in packages/<client>/<name>."""
    config = mythic.targets()
    targets = [SftpTarget("Mythic", c, mythic.interface(c)) for c in clients]
    skipped = []
    for client in [] if mythic_only else clients:
        root = config.get("bianca", {}).get(client)
        if root and (everywhere or (Path(root) / name).is_dir()):
            targets.append(FolderTarget("Bianca", client, Path(root)))
        elif root:
            skipped.append(client)
    with tempfile.TemporaryDirectory() as temp, ThreadPoolExecutor() as pool:
        # Both clients share one number, so both count even when staging one.
        jobs = [pool.submit(mythic.fetch_tocs, mythic.interface(c), [name, f".{name}.previous"], Path(temp) / c)
                for c in CLIENTS]
        laptop, laptop_roots = macbook_targets(name, clients, Path(temp))
        for job in jobs:
            job.result()
        roots = [Path(temp) / c for c in CLIENTS] + [root for root, _ in CLIENTS.values()]
        roots += [Path(root) for root in config.get("bianca", {}).values()] + laptop_roots
        version = dev_version(source / CLIENTS[clients[0]][1].format(name=name), name, roots,
                              skip_unreadable=mythic_only)
    for client in clients:
        stage(source, name, packages / client, CLIENTS[client][1].format(name=name), version)
    problems = each(lambda t: t.prepare(packages / t.client / name), targets)
    if problems:
        raise SystemExit("Nothing was changed.\n" + "\n".join(problems))
    problems = each(lambda t: t.swap(packages / t.client / name, version), targets)
    done = [t for t in targets if not any(p.startswith(f"{t.label} {t.client}:") for p in problems)]
    mythic.record_staged(name, version, [f"{t.label} {t.client}" for t in done])
    for target in done:
        print(f"Staged {name} {version} on {target.label} {target.client}", flush=True)
    for client in skipped:
        print(f"Skipped Bianca {client}: {name} isn't installed there (--everywhere adds it)")
    if not mythic_only:
        problems += stage_macbook(name, version, laptop, {c: packages / c for c in clients})
    if problems:
        raise SystemExit("Not staged everywhere:\n" + "\n".join(problems))
    return version


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("addon", type=Path)
    parser.add_argument("--client", choices=["retail", "forever", "both"],
                        help="default: every client the addon has a TOC for")
    where = parser.add_mutually_exclusive_group()
    where.add_argument("--everywhere", action="store_true", help="also install it for Bianca where it's missing")
    where.add_argument("--mythic-only", action="store_true", help="leave Bianca's copy and the MacBook alone")
    where.add_argument("--mirror", action="store_true", help="write to Kevin's Syncthing folders instead of Mythic")
    where.add_argument("--output", type=Path, help="build into DIR and install nothing")
    parser.add_argument("--discord", action="store_true", help="then post the build zip to the Discord dev-builds channel")
    parser.add_argument("--note", default="", help="with --discord, one line about what changed")
    args = parser.parse_args()
    source = args.addon.resolve()
    name = source.name
    if args.client in (None, "both"):
        clients = [c for c in ("retail", "forever") if (source / CLIENTS[c][1].format(name=name)).is_file()]
        if args.client == "both" and len(clients) < 2:
            raise SystemExit(f"{name} does not ship TOCs for both clients")
        if not clients:
            raise SystemExit(f"{name} has no client TOC")
    else:
        clients = [args.client]
        if not (source / CLIENTS[args.client][1].format(name=name)).is_file():
            raise SystemExit(f"{name} has no {args.client} TOC")
    if args.discord and args.output:
        raise SystemExit("--discord posts an installed build; drop --output")
    if not (args.mirror or args.output):
        with only_one(name), tempfile.TemporaryDirectory() as packages:
            try:
                install(source, name, clients, args.everywhere, Path(packages), args.mythic_only)
            except mythic.SftpError as exc:
                raise SystemExit(f"Nothing was changed. Mythic: {exc}\nIf it's off, --mirror stages through Syncthing.")
            if args.discord:
                from discord_dev import publish
                publish(source, args.note, clients=clients, roots={c: Path(packages) / c for c in clients})
        refresh_search_index(source)
        return 0
    roots = [args.output] if args.output else [CLIENTS[c][0] for c in ("retail", "forever")]
    laptop = []
    with tempfile.TemporaryDirectory() as temp:
        if args.mirror:
            laptop, laptop_roots = macbook_targets(name, clients, Path(temp))
            roots += laptop_roots
        version = dev_version(source / CLIENTS[clients[0]][1].format(name=name), name, roots)
    staged_to_client = False
    for client in clients:
        folder, toc = CLIENTS[client]
        # Never create a client folder: a missing one means the Syncthing
        # share is not mounted, and staging would write into the bare mount point.
        if not args.output and not folder.is_dir():
            raise SystemExit(f"{folder} is missing; is the Syncthing share mounted?")
        output = args.output or folder
        stage(source, name, output, toc.format(name=name), version)
        staged_to_client |= output.resolve() == folder.resolve()
        print(f"Staged {name} {version} for {client} at {output / name}", flush=True)
    problems = stage_macbook(name, version, laptop, {c: CLIENTS[c][0] for c in clients}) if laptop else []
    if staged_to_client:
        refresh_search_index(source)
    if args.discord:
        from discord_dev import publish
        publish(source, args.note, clients=clients)
    if problems:
        raise SystemExit("Not staged everywhere:\n" + "\n".join(problems))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
