#!/usr/bin/env python3
"""Find addon code that only works when the game is in English.

Usage: locale_check.py <addon-dir> [...] [--offline]

Item names, types, tooltips, aura names and chat all arrive in the player's
language, so code that looks for an English word in them quietly does nothing
for everyone else. This reads the addon's shipped Lua and reports:

  global   GLOBAL or "English", where neither client has a GLOBAL, so the
           English is all there ever is
  match    find, match, gmatch or gsub looking for an English word
  compare  == or ~= between something named like game text and an English word

Use an ID (item class and subclass, spell, aura, item), a list generated from
the game's data, or a global that exists. English text the addon wrote itself is
fine, and so is a last resort behind an ID. Settled ones go in
<addon>/tests/locale_check_ignore.txt as: File.lua "text"  reason

--offline skips the global check, which needs the game's string tables. A
finding is a line to look at, since this can't tell where a string came from.
Exits 1 on any finding, including an ignore line that no longer matches.
"""

from __future__ import annotations

import argparse
import csv
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import spell_check  # noqa: E402  (downloads and cache)

SKIP = {"Libs", "tests", ".git", ".scratch", "tools", "data", "docs"}
STRING = r'"((?:[^"\\\n]|\\.)*)"|\'((?:[^\'\\\n]|\\.)*)\''
# find(text, "word"), text:find("word") and their relatives.
CALL = re.compile(r"(?:\bstring\.|\bstr|:)(find|match|gmatch|gsub)\(")
COMPARE = re.compile(rf"([\w.\]\[:()]+)\s*[=~]=\s*(?:{STRING})")
FALLBACK = re.compile(rf"\b([A-Z][A-Z0-9]*_[A-Z0-9_]+)\s+or\s+(?:{STRING})")
# Variables that usually hold text from the game rather than a key of ours.
GAME_TEXT = re.compile(r"(?i)(item|spell|aura|sub|creature|zone|unit)_?(type|name|class|text)\w*$|(^|[.:])(name|text|title|tooltip|lefttext|righttext|subtype)$")
WORD = re.compile(r"[A-Za-z]{3,}")
DISPLAYED = re.compile(r"[A-Z][a-z][^\\_]*$")  # "Food & Drink", not a path, a key or a frame name
# Parts of links, GUIDs, unit tokens, anchors and markup, the same in every language.
FIXED = {
    "item", "spell", "quest", "player", "creature", "vehicle", "pet", "gameobject", "party", "partypet", "raid",
    "raidpet", "nameplate", "target", "focus", "boss", "arena", "mouseover", "npc", "enchant", "currency", "toy", "mount",
    "battlepet", "achievement", "journal", "talent", "trade", "garrmission", "interface", "addons", "textures", "blizzard",
    "top", "bottom", "left", "right", "center", "middle", "topleft", "topright", "bottomleft", "bottomright", "button",
    "shift", "ctrl", "alt", "meta", "lshift", "rshift", "lctrl", "rctrl", "lalt", "ralt", "numpad", "mousewheel",
    "hbnplayer", "bnplayer", "playerlink", "http", "https", "www", "com", "lua", "tga", "blp", "ttf", "cff", "atlas",
}


def lines(source: str):
    """(number, line) with comments taken out, long ones included."""
    source = re.sub(r"--\[(=*)\[.*?\]\1\]", lambda m: "\n" * m[0].count("\n"), source, flags=re.S)
    for number, line in enumerate(source.split("\n"), 1):
        yield number, re.sub(rf"({STRING})|--.*", lambda m: m[1] or "", line)


def english(text: str) -> bool:
    """Whether a pattern contains a word, rather than a token or a character class."""
    # Links, colours, {placeholders}, frame_names and character classes.
    text = re.sub(r"https?:\S*|\|c[0-9a-fA-F]{8}|\|[HTtAarhn]|\{\w+\}|%f|%.|\\\d+|\\.|\[[^\]]*\]", " ", text)
    text = re.sub(r"\w*_\w*", " ", text)
    # All capitals is an event, a key or an addon message, not something the game shows.
    return any(word.lower() not in FIXED and not word.isupper() for word in WORD.findall(text))


def literal(match, start: int = 1) -> str:
    return match[start] if match[start] is not None else match[start + 1] or ""


def argument(line: str, start: int, method: bool) -> str | None:
    """The pattern passed to a call whose arguments begin at start, if it's a plain string."""
    if not method:  # skip the text being searched, which may contain its own calls
        depth = 0
        for match in re.finditer(rf"{STRING}|[(),]", line[start:]):
            if match[0] == "(":
                depth += 1
            elif match[0] == ")":
                depth -= 1
                if depth < 0:
                    return None
            elif match[0] == "," and depth == 0:
                start += match.end()
                break
        else:
            return None
    found = re.match(rf"\s*(?:{STRING})", line[start:])
    return literal(found) if found else None


def scan(addon: Path, known: set[str] | None):
    """(file, line, kind, text, message) for everything suspicious."""
    for path in sorted(addon.rglob("*.lua")):
        relative = path.relative_to(addon)
        if any(part in SKIP for part in relative.parts):
            continue
        source = path.read_text(encoding="utf-8", errors="replace")
        for number, line in lines(source):
            for match in FALLBACK.finditer(line):
                name, text = match[1], literal(match, 2)
                if known is not None and name not in known and DISPLAYED.match(text) and not re.search(rf"\b{name}\s*=[^=]", source):
                    yield str(relative), number, "global", text, f'neither client has {name}, so it is always "{text}"'
            for match in CALL.finditer(line):
                text = argument(line, match.end(), match[0].startswith(":"))
                if text and english(text):
                    yield str(relative), number, "match", text, f'{match[1]} looks for "{text}"'
            for match in COMPARE.finditer(line):
                text = literal(match, 2)
                if DISPLAYED.match(text) and GAME_TEXT.search(match[1]):
                    yield str(relative), number, "compare", text, f'compares {match[1].lstrip('(')} with "{text}"'


def ignored(addon: Path) -> dict[tuple[str, str], str]:
    path, found = addon / "tests" / "locale_check_ignore.txt", {}
    for number, line in enumerate(path.read_text().splitlines() if path.is_file() else [], 1):
        if not line.strip() or line.startswith("#"):
            continue
        match = re.match(r'(\S+) "(.*)"\s+(\S.*)$', line)
        if not match:
            raise SystemExit(f'{path}:{number}: expected File.lua "text"  reason')
        found[match[1], match[2]] = match[3]
    return found


def game_strings() -> set[str]:
    """Every string global either client has."""
    spell_check.TABLES = ("GlobalStrings",)
    builds = json.loads(spell_check.fetch(f"{spell_check.SITE}/api/builds"))
    names: set[str] = set()
    for client in spell_check.PRODUCTS:
        folder, build = spell_check.tables(client, builds)
        with (folder / "GlobalStrings.csv").open(newline="", encoding="utf-8") as handle:
            found = {row["BaseTag"] for row in csv.DictReader(handle)}
        if len(found) < 5000:
            raise SystemExit(f"only {len(found)} strings for {client} {build}; not a full download")
        names |= found
    return names


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("addons", nargs="+", type=Path, metavar="addon-dir")
    parser.add_argument("--offline", action="store_true", help="skip the global check")
    args = parser.parse_args()
    for addon in args.addons:
        if not addon.is_dir():
            raise SystemExit(f"{addon} isn't a folder")
    known = None if args.offline else game_strings()
    failed = False
    for addon in args.addons:
        addon = addon.resolve()
        settled, used, count = ignored(addon), set(), 0
        for file, number, kind, text, message in scan(addon, known):
            if (file, text) in settled:
                used.add((file, text))
                continue
            count += 1
            print(f"{addon.name}: {file}:{number}  {kind}  {message}")
        for file, text in settled.keys() - used:
            if known is not None:  # offline can't see the global findings
                count += 1
                print(f'{addon.name}: locale_check_ignore.txt has {file} "{text}", which no longer matches anything')
        print(f"{addon.name}: {count or 'no'} finding{'' if count == 1 else 's'}, {len(used)} settled")
        failed = failed or count > 0
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
