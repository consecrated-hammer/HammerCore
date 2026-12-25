#!/usr/bin/env python3
"""Compare an addon's spell lists with the game's own data, per client and class.

Usage: spell_check.py <addon-dir> [--client retail|forever] [--class NAME] [-v]

It loads the addon in the simulated client (see client_check.py), collects
every spell it lists there, and checks them against the current build's tables
from wago.tools:

  gone     no spell with that ID exists, on either client
  label    the addon's label isn't the spell's name
  class    listed for a class that can't learn it
  rank     a list of ranks leaves some out (Forever)
  unlisted a dispel or long buff the class can learn that the addon doesn't list

"unlisted" only covers the kinds of spell the addon already deals with, and is
a list to look through rather than a list of bugs. Settled ones go in
<addon>/tests/spell_check_ignore.txt as "spell ID  reason". With -v it also
lists spells that exist only on the other client.

Exits 1 for anything except unlisted.
"""

from __future__ import annotations

import argparse
import csv
import json
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.error
import urllib.request
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import client_check  # noqa: E402
from client_check import CLASSES, FOREVER_CLASSES, TOCS  # noqa: E402

SITE = "https://wago.tools"
PRODUCTS = {"retail": "wow", "forever": "wowf"}
CACHE = client_check.CACHE / "db2"
TABLES = ("SpellName", "SkillLineAbility", "SpellEffect", "SpellMisc", "SpellDuration", "SkillLine",
          "SpecializationSpells", "ChrSpecialization", "TraitDefinition", "TraitNodeEntry",
          "TraitNodeXTraitNodeEntry", "TraitNode", "SkillLineXTraitTree")
ORDER = ("gone", "label", "class", "rank", "unlisted")

DISPEL, ENCHANT_WEAPON = 38, 54
AURA_EFFECTS = {6, 27, 35, 65, 119, 128, 129, 143, 202}  # on a unit, a party, a raid or an area
DISPEL_TYPES = {1: "Magic", 2: "Curse", 3: "Disease", 4: "Poison", 7: "all types"}
FRIENDLY = {1, 3, 4, 20, 21, 30, 31, 33, 34, 35, 37, 45, 56, 57, 58, 61, 118, 119}  # who the spell lands on
NOT_BUFFS = {16, 36, 44, 45, 78, 151, 207}  # stealth, forms, tracking and mounts
LONG = 10 * 60 * 1000
PASSIVE, HIDDEN = 0x40, 0x80


def fetch(url: str) -> bytes:
    request = urllib.request.Request(url, headers={"User-Agent": "addon-spell-check"})
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            return response.read()
    except urllib.error.HTTPError as exc:
        if exc.code == 400 and b"Table not found" in exc.read():
            return b""  # Forever has no SpecializationSpells, for one
        raise SystemExit(f"can't download {url}: {exc}") from None
    except urllib.error.URLError as exc:
        raise SystemExit(f"can't download {url}: {exc}") from None


def tables(client: str, builds: dict) -> tuple[Path, str]:
    """This client's current tables, downloading them once per build."""
    build = builds[PRODUCTS[client]][0]["version"]
    folder = CACHE / build
    folder.mkdir(parents=True, exist_ok=True)

    def get(table: str) -> None:
        target = folder / f"{table}.csv"
        if not target.is_file():
            part = target.with_suffix(".part")
            part.write_bytes(fetch(f"{SITE}/db2/{table}/csv?build={build}"))
            part.replace(target)
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(get, TABLES))
    return folder, build


class Game:
    """What one client's tables say about spells and who learns them."""

    def __init__(self, folder: Path) -> None:
        self.folder = folder
        self.names = {int(r["ID"]): r["Name_lang"] for r in self.read("SpellName")}
        self.classes: dict[int, set[str]] = defaultdict(set)
        by_bit = {1 << (number - 1): name for name, number in CLASSES.items()}
        by_number = {number: name for name, number in CLASSES.items()}
        by_label = {name.replace(" ", "").upper(): name for name in CLASSES}
        lines = {r["ID"]: by_label.get(r["DisplayName_lang"].replace(" ", "").upper()) for r in self.read("SkillLine")}
        for row in self.read("SkillLineAbility"):
            spell, mask = int(row["Spell"]), int(row["ClassMask"])
            for bit, name in by_bit.items():
                if mask & bit:
                    self.classes[spell].add(name)
            if not mask and lines.get(row["SkillLine"]):
                self.classes[spell].add(lines[row["SkillLine"]])
        specs = {r["ID"]: by_number.get(int(r["ClassID"])) for r in self.read("ChrSpecialization")}
        for row in self.read("SpecializationSpells"):
            if specs.get(row["SpecID"]):
                self.classes[int(row["SpellID"])].add(specs[row["SpecID"]])
        trees = {r["TraitTreeID"]: lines.get(r["SkillLineID"]) for r in self.read("SkillLineXTraitTree")}
        nodes = {r["ID"]: trees.get(r["TraitTreeID"]) for r in self.read("TraitNode")}
        entries = defaultdict(set)
        for row in self.read("TraitNodeXTraitNodeEntry"):
            if nodes.get(row["TraitNodeID"]):
                entries[row["TraitNodeEntryID"]].add(nodes[row["TraitNodeID"]])
        definitions = defaultdict(set)
        for row in self.read("TraitNodeEntry"):
            definitions[row["TraitDefinitionID"]] |= entries.get(row["ID"], set())
        for row in self.read("TraitDefinition"):
            for column in ("SpellID", "VisibleSpellID"):
                if int(row[column]):
                    self.classes[int(row[column])] |= definitions.get(row["ID"], set())

    def read(self, table: str):
        with (self.folder / f"{table}.csv").open(newline="", encoding="utf-8") as handle:
            yield from csv.DictReader(handle)

    def kinds(self) -> dict[int, set[str]]:
        """Which learnable spells dispel a friend, or put up a long buff."""
        durations = {r["ID"]: int(r["Duration"]) for r in self.read("SpellDuration")}
        long: set[int] = set()
        for row in self.read("SpellMisc"):
            spell = int(row["SpellID"])
            if spell in self.classes and not int(row["Attributes_0"]) & (PASSIVE | HIDDEN):
                duration = durations.get(row["DurationIndex"], 0)
                if duration < 0 or duration >= LONG:
                    long.add(spell)
        found: dict[int, set[str]] = defaultdict(set)
        other: set[int] = set()
        for row in self.read("SpellEffect"):
            spell = int(row["SpellID"])
            # Racials and shared oddities belong to every class; engravings are
            # Season of Discovery leftovers in Forever's tables.
            if not 0 < len(self.classes.get(spell, ())) <= 2 or self.names.get(spell, "").startswith("Engrave "):
                continue
            if int(row["EffectAura"]) in NOT_BUFFS:
                other.add(spell)
            effect, target = int(row["Effect"]), int(row["ImplicitTarget_0"])
            if effect == DISPEL and target in FRIENDLY and int(row["EffectMiscValue_0"]) in DISPEL_TYPES:
                found[spell].add("dispel")
            elif effect in AURA_EFFECTS and spell in long and target in FRIENDLY:
                found[spell].add("buff")
            elif effect == ENCHANT_WEAPON:
                found[spell].add("buff")
        for spell in other:
            found[spell].discard("buff")
        return {spell: kinds for spell, kinds in found.items() if kinds}


def listed(addon: Path, client: str) -> list[dict]:
    """The spells an addon lists on this client: class, ids, label, where, ranks."""
    fields, files = client_check.toc(addon / TOCS[client].format(name=addon.name))
    interface = int(re.split(r"\s*,\s*", fields["Interface"])[0])
    docs = sorted(str(p) for p in (client_check.blizzard_ui.CACHE / client_check.blizzard_ui.BRANCHES[client]
                                   / client_check.DOCS).glob("*.lua"))
    setup = addon / "tests" / "client_setup.lua"
    found: dict[tuple, dict] = {}
    with tempfile.TemporaryDirectory(prefix="spell-check-") as temp:
        # Every class, because an addon may only build the player's own list.
        for who in CLASSES if client == "retail" else FOREVER_CLASSES:
            request = Path(temp) / f"{who}.lua"
            request.write_text("return " + client_check.lua({
                "mode": "spells", "addon": str(addon), "name": addon.name, "tests": str(client_check.ROOT / "tests"),
                "files": files, "metadata": {addon.name: fields}, "interface": interface, "class": who,
                "classID": CLASSES[who], "version": f"{interface // 10000}.{interface // 100 % 100}.{interface % 100}",
                "level": client_check.LEVELS[client], "knowsSpells": True, "docs": docs,
                "names": {n: True for n in client_check.known_names(client)},
                "setup": str(setup) if setup.is_file() else None}) + "\n", encoding="utf-8")
        def run(path: Path) -> str:
            return subprocess.run(["lua5.1", str(client_check.ROOT / "tools/client_run.lua"), str(path)], check=True,
                                  capture_output=True, text=True, errors="replace", timeout=60).stdout
        with ThreadPoolExecutor(client_check.WORKERS) as pool:
            outputs = list(pool.map(run, sorted(Path(temp).glob("*.lua"))))
    for line in "\n".join(outputs).splitlines():
        row = line.split("\t")
        if row[0] == "spell":
            ids = tuple(dict.fromkeys(int(n) for n in row[2].split(",")))
            found.setdefault((row[1], ids, row[3]), {"class": row[1], "ids": ids, "label": row[3], "where": row[4],
                                                     "ranks": row[5] == "ranks"})
    return list(found.values())


def plain(name: str) -> str:
    return re.sub(r"[^a-z0-9]", "", re.sub(r"\(.*?\)|\brank \d+", "", name.lower()))


def compare(entries: list[dict], game: Game, kinds: dict[int, set[str]], everywhere: set[int], available,
            ranked: bool) -> tuple[list[tuple], list[tuple]]:
    """(findings, other-client spells), each finding as (kind, class, spell ID, text)."""
    findings, elsewhere = [], []
    names_listed: dict[str, set[str]] = defaultdict(set)
    ids_listed: set[int] = set()
    families: dict[tuple[str, str], set[int]] = defaultdict(set)
    for spell, classes in game.classes.items():
        for who in classes:
            families[(who, game.names.get(spell, ""))].add(spell)
    for entry in entries:
        who, label = entry["class"], entry["label"]
        here = [i for i in entry["ids"] if i in game.names]
        ids_listed.update(here)
        for spell in entry["ids"]:
            if spell not in everywhere:
                findings.append(("gone", who, spell, f"{label or 'unnamed'}: no such spell"))
        if not here:
            elsewhere.append(("elsewhere", who, entry["ids"][0], label))
            continue
        for spell in here:
            names_listed[who].add(game.names[spell])
        name = game.names[here[0]]
        names = [plain(game.names[i]) for i in here]
        if label and who and not any(plain(label) in n or n in plain(label) for n in names):
            findings.append(("label", who, here[0], f"the addon says {label}, the game says {name}"))
        learns = set().union(*(game.classes.get(i, set()) for i in here))
        if who and learns and who not in learns:
            findings.append(("class", who, here[0], f"{name} belongs to {', '.join(sorted(learns)).lower()}"))
        if ranked and entry["ranks"] and who:
            missing = sorted(families[(who, name)] - set(entry["ids"]))
            if missing:
                findings.append(("rank", who, missing[0], f"{name} is missing {', '.join(map(str, missing))}"))
    # Look for others of a kind only where the addon already lists several.
    counts: dict[str, int] = defaultdict(int)
    for spell in ids_listed:
        for kind in kinds.get(spell, ()):
            counts[kind] += 1
    wanted = {kind for kind, count in counts.items() if count >= 3}
    seen = set()
    for spell in sorted(kinds):
        name = game.names.get(spell, "")
        for who in sorted(game.classes[spell]):
            kind = kinds[spell] & wanted
            if kind and who in available and name not in names_listed[who] | names_listed[""] and (who, name) not in seen:
                seen.add((who, name))
                findings.append(("unlisted", who, spell, f"{name} ({'/'.join(sorted(kind))})"))
    return findings, elsewhere


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("addon", type=Path)
    parser.add_argument("--client", choices=TOCS, help="default: every client the addon has a TOC for")
    parser.add_argument("--class", dest="only", choices=CLASSES, metavar="NAME")
    parser.add_argument("-v", "--verbose", action="store_true")
    args = parser.parse_args()
    addon = args.addon.resolve()
    clients = [c for c in ([args.client] if args.client else TOCS)
               if (addon / TOCS[c].format(name=addon.name)).is_file()]
    if not clients:
        raise SystemExit(f"{addon.name} has no TOC for that client")
    builds = json.loads(fetch(f"{SITE}/api/builds"))
    client_check.blizzard_ui.refresh(sorted(set(client_check.blizzard_ui.BRANCHES.values())), False)
    folders = {c: tables(c, builds) for c in TOCS}
    for old in CACHE.iterdir():  # one build per client is enough to keep
        if old not in {folder for folder, _ in folders.values()}:
            shutil.rmtree(old)
    games = {c: Game(folder) for c, (folder, _) in folders.items()}
    everywhere = set().union(*(game.names for game in games.values()))
    ignore_file = addon / "tests" / "spell_check_ignore.txt"
    ignored = set()
    if ignore_file.is_file():
        ignored = {int(m) for m in re.findall(r"^(\d+)", ignore_file.read_text(encoding="utf-8"), re.MULTILINE)}

    failed = False
    for client in clients:
        entries = listed(addon, client)
        available = CLASSES if client == "retail" else FOREVER_CLASSES
        findings, elsewhere = compare(entries, games[client], games[client].kinds(), everywhere, available,
                                      client == "forever")
        findings = sorted({f for f in findings if f[2] not in ignored and args.only in (None, f[1])},
                          key=lambda f: (ORDER.index(f[0]), f[1:]))
        print(f"{addon.name} on {client} {folders[client][1]}: {len(entries)} spell entries, {len(findings)} finding(s)")
        for kind, who, spell, text in findings:
            failed |= kind != "unlisted"
            print(f"  {kind:8} {who.lower() or '-':12} {spell:<8} {text}")
        if args.verbose and elsewhere:
            print("  only on the other client: " + ", ".join(sorted({f"{i[3] or ''} {i[2]}".strip() for i in elsewhere})))
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
