#!/usr/bin/env python3
"""Rank Kevin's addons by CurseForge downloads per day, for the More addons page.

Usage: rank_addons.py            show the ranking, change nothing
       rank_addons.py --write    save the new order and rebuild the page's list

Downloads per day is total downloads divided by days since launch, counting at
least one day. Pinned addons stay on top whatever their numbers. To add an
addon, give it an entry like the others with its CurseForge project ID, and a
logo in data/logos/; --write fills in the launch date from its first file.

Counts come from api.cfwidget.com, a public lookup that needs no key. If any
addon can't be read, nothing is saved, so a bad lookup can't shuffle the page.
"""

from __future__ import annotations

import argparse
import json
import sys
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import date, datetime, timezone
from pathlib import Path

import generate_addons

DATA = Path(__file__).resolve().parents[1] / "data" / "addons.json"
URL = "https://api.cfwidget.com/{}"


class RankError(RuntimeError):
    pass


def fetch(project: int) -> dict:
    request = urllib.request.Request(URL.format(project), headers={"User-Agent": "addon-rank"})
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.load(response)


def read_stats(addon: dict, fetcher=fetch) -> tuple[int, str]:
    """Total downloads and launch date. A saved launch date is kept."""
    try:
        page = fetcher(addon["project"])
        if page["id"] != addon["project"]:
            raise ValueError("wrong project returned")
        total = page["downloads"]["total"]
        if type(total) is not int or total < 0:
            raise ValueError("no download count")
        launched = addon.get("launched") or min(file["uploaded_at"] for file in page["files"])[:10]
        date.fromisoformat(launched)
    except (OSError, ValueError, KeyError, TypeError) as error:
        raise RankError(f"{addon['name']}: {type(error).__name__}: {error}") from error
    return total, launched


def rank(addons: list[dict], today: date, fetcher=fetch) -> list[tuple[dict, int, float]]:
    """(addon, downloads, downloads per day), pinned first and then fastest."""
    with ThreadPoolExecutor(4) as pool:
        stats = list(pool.map(lambda addon: read_stats(addon, fetcher), addons))
    rows = []
    for addon, (total, launched) in zip(addons, stats):
        days = max((today - date.fromisoformat(launched)).days, 1)
        rows.append(({**addon, "launched": launched}, total, total / days))
    return sorted(rows, key=lambda row: (not row[0].get("pinned", False), -row[2]))


def main(argv: list[str] | None = None, fetcher=fetch, path: Path = DATA, today: date | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--write", action="store_true", help="save the new order")
    args = parser.parse_args(argv)
    addons = json.loads(path.read_text(encoding="utf-8"))
    try:
        rows = rank(addons, today or datetime.now(timezone.utc).date(), fetcher)
    except RankError as error:
        print(f"Nothing saved. {error}", file=sys.stderr)
        return 1

    before = [addon["name"] for addon in addons]
    for place, (addon, total, rate) in enumerate(rows, 1):
        moved = before.index(addon["name"]) + 1 - place
        note = "pinned" if addon.get("pinned") else f"up {moved}" if moved > 0 else f"down {-moved}" if moved else ""
        print(f"{place:>2}  {addon['name']:<12} {rate:>7.1f}/day {total:>8,}  since {addon['launched']}  {note}".rstrip())

    ranked = [addon for addon, _, _ in rows]
    if ranked == addons:
        print("No change.")
    elif args.write:
        path.write_text("[\n" + ",\n".join("  " + json.dumps(addon) for addon in ranked) + "\n]\n", encoding="utf-8")
        if path == DATA:
            generate_addons.write()
        print(f"Saved {path.name}.")
    else:
        print("Out of date. Run with --write to save it.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
