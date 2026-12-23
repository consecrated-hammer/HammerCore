#!/usr/bin/env python3
"""Search Blizzard's own interface code, kept locally for Retail and WoW Forever.

Usage: blizzard_ui.py <pattern> [--client retail|forever] [--path GLOB] [-i] [-l] [-C N]
       blizzard_ui.py --refresh

<pattern> is an extended regular expression. --path narrows the files, such as
'*APIDocumentationGenerated*' for the API reference. Results are capped by
--limit. The copies are shallow clones of Gethe/wow-ui-source in CACHE and
update themselves when they're over a day old. Safe to delete; the next search
downloads them again.
"""

from __future__ import annotations

import argparse
import fcntl
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

CACHE = Path.home() / ".cache/wow-ui-source"
SOURCE = "https://github.com/Gethe/wow-ui-source.git"
BRANCHES = {"retail": "live", "forever": "forever"}
MAX_AGE = 24 * 3600


def git(*args: str) -> None:
    subprocess.run(["git", *args], check=True, capture_output=True, text=True, timeout=300)


def update(branch: str) -> None:
    copy = CACHE / branch
    if not (copy / ".git").is_dir():
        git("clone", "-q", "--depth", "1", "--single-branch", "--branch", branch, SOURCE, str(copy))
    else:
        git("-C", str(copy), "fetch", "-q", "--depth", "1", "origin", branch)
        git("-C", str(copy), "reset", "-q", "--hard", "FETCH_HEAD")
    (CACHE / f".{branch}-checked").touch()


def refresh(branches: list[str], force: bool) -> None:
    CACHE.mkdir(parents=True, exist_ok=True)
    with (CACHE / ".lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        def stale(branch: str) -> bool:
            stamp = CACHE / f".{branch}-checked"
            return force or not stamp.is_file() or time.time() - stamp.stat().st_mtime > MAX_AGE
        due = [b for b in branches if stale(b)]
        def attempt(branch: str) -> None:
            try:
                update(branch)
            except (subprocess.CalledProcessError, subprocess.TimeoutExpired) as exc:
                if not (CACHE / branch / "version.txt").is_file():
                    raise SystemExit(f"can't download {branch}: {(exc.stderr or str(exc)).strip()}")
                print(f"Couldn't update {branch}; searching the copy already here.", file=sys.stderr)
        with ThreadPoolExecutor() as pool:
            list(pool.map(attempt, due))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("pattern", nargs="?")
    parser.add_argument("--client", choices=BRANCHES, help="default: both")
    parser.add_argument("--path", metavar="GLOB")
    parser.add_argument("-i", "--ignore-case", action="store_true")
    parser.add_argument("-l", "--files", action="store_true", help="file names only")
    parser.add_argument("-C", "--context", type=int, default=0, metavar="N")
    parser.add_argument("--limit", type=int, default=60, help="lines per client (default 60)")
    parser.add_argument("--refresh", action="store_true", help="update now, whatever the age")
    args = parser.parse_args()
    if not args.pattern and not args.refresh:
        parser.error("give a pattern, or --refresh")
    clients = [args.client] if args.client else list(BRANCHES)
    refresh([BRANCHES[c] for c in clients], args.refresh)
    found = False
    for client in clients:
        copy = CACHE / BRANCHES[client]
        print(f"== {client} {(copy / 'version.txt').read_text().strip()}  {copy}")
        if not args.pattern:
            continue
        command = ["git", "-C", str(copy), "grep", "-nIE", f"-C{args.context}"]
        command += (["-i"] if args.ignore_case else []) + (["-l"] if args.files else [])
        command += ["-e", args.pattern, "--"] + ([args.path] if args.path else [])
        result = subprocess.run(command, capture_output=True, text=True, errors="replace")
        if result.returncode > 1:
            raise SystemExit(result.stderr.strip())
        lines = result.stdout.splitlines()
        found = found or bool(lines)
        print("\n".join(line[:300] for line in lines[:args.limit]) or "no matches")
        if len(lines) > args.limit:
            print(f"... {len(lines) - args.limit} more lines; narrow it with --path or raise --limit")
    return 0 if found or not args.pattern else 1


if __name__ == "__main__":
    raise SystemExit(main())
