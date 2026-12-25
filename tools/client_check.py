#!/usr/bin/env python3
"""Run a whole addon in a simulated Retail and Forever client and report what breaks.

Usage: client_check.py <addon-dir> [--client retail|forever] [--class NAME] [--quick] [-v]

For each client the addon ships a TOC for, and each class, it loads the addon
as that client would, then logs in, zones, mounts, changes form, enters a
dungeon, fights, dies, releases and reloads. It opens every settings page and
flips every switch as well. It reports:

  error    a Lua error, with the addon's own line
  blocked  a protected action in combat, or without a click behind it
  saved    something in SavedVariables the game can't write
  settings a duplicate label, or a switch the settings search can't find
  reload   a switch that doesn't survive a reload
  fit      a label that's probably too long for its row (an estimate)
  missing  an API or event this client doesn't have, used without a check

Which functions and events exist, and which are secret or protected, comes from
Blizzard's own code for that client (see blizzard_ui.py), so it needs the local
copy. It can't see how anything looks, `if secret then`, or a secret compared
with an ordinary value. Lines in <addon>/tests/client_check_ignore.txt are left
out: each is part of a finding's text, and a # comment says why. It prints how
much of the addon ran (--unrun lists the rest), because code that never ran wasn't checked.
<addon>/tests/client_setup.lua, if there is one, runs first as (wow, client,
request) and can fake another addon or some game data.

Exits 1 if it finds anything except fit.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import blizzard_ui  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
CACHE = Path.home() / ".cache/wow-addon-check"
TOCS = {"retail": "{name}.toc", "forever": "{name}_Camelot.toc"}
CLASSES = {"WARRIOR": 1, "PALADIN": 2, "HUNTER": 3, "ROGUE": 4, "PRIEST": 5, "DEATHKNIGHT": 6, "SHAMAN": 7,
           "MAGE": 8, "WARLOCK": 9, "MONK": 10, "DRUID": 11, "DEMONHUNTER": 12, "EVOKER": 13}
FOREVER_CLASSES = ("WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID")
QUICK = ("PALADIN", "DRUID")
ORDER = ("error", "blocked", "missing", "saved", "reload", "settings", "fit")
DOCS = "Interface/AddOns/Blizzard_APIDocumentationGenerated"
WORKERS = min(6, os.cpu_count() or 1)  # leaves the server room for everything else
LEVELS = {"retail": 90, "forever": 60}


def lua(value: object) -> str:
    """A Lua literal. JSON strings are close enough once \\u escapes are avoided."""
    if value is None:
        return "nil"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return str(value)
    if isinstance(value, dict):
        return "{" + ",".join(f"[{lua(k)}]={lua(v)}" for k, v in value.items()) + "}"
    if isinstance(value, (list, tuple, set, frozenset)):
        return "{" + ",".join(lua(v) for v in value) + "}"
    return json.dumps(str(value), ensure_ascii=False).replace("\\/", "/")


def known_names(client: str) -> set[str]:
    """Global functions Blizzard's own code calls or defines on this client."""
    copy = blizzard_ui.CACHE / blizzard_ui.BRANCHES[client]
    commit = subprocess.run(["git", "-C", str(copy), "rev-parse", "HEAD"], check=True,
                            capture_output=True, text=True).stdout.strip()
    cached = CACHE / f"{client}-{commit[:12]}.txt"
    if cached.is_file():
        return set(cached.read_text(encoding="utf-8").split())
    names: set[str] = set()
    for path in (copy / "Interface").rglob("*.lua"):
        text = path.read_text(encoding="utf-8", errors="replace")
        text = re.sub(r"--[^\n]*", "", text)
        names.update(re.findall(r"(?<![\w.:])([A-Za-z_]\w{3,})\s*\(", text))
        names.update(f"{a}.{b}" for a, b in re.findall(r"(?<![\w.:])(C_\w+)\.(\w+)", text))
    CACHE.mkdir(parents=True, exist_ok=True)
    for old in CACHE.glob(f"{client}-*.txt"):
        old.unlink()
    cached.write_text("\n".join(sorted(names)), encoding="utf-8")
    return names


def documented(client: str) -> tuple[set[str], set[str], set[str]]:
    """Documented functions ("C_Spell.GetSpellInfo"), events and restricted events for this client."""
    functions, events, restricted = set(), set(), set()
    for path in (blizzard_ui.CACHE / blizzard_ui.BRANCHES[client] / DOCS).glob("*.lua"):
        text = path.read_text(encoding="utf-8", errors="replace")
        space = re.search(r'^\tNamespace = "(\w+)"', text, re.MULTILINE)
        prefix = f"{space.group(1)}." if space else ""
        functions.update(prefix + n for n in re.findall(r'Name = "(\w+)",\s*Type = "Function"', text))
        for event, details in re.findall(r'LiteralName = "(\w+)",\n((?:\t\t\t\w+ = .*\n)*)', text):
            events.add(event)
            if "HasRestrictions = true" in details:
                restricted.add(event)
    return functions, events, restricted


def toc(path: Path) -> tuple[dict[str, str], list[str]]:
    fields, files = {}, []
    for line in path.read_text(encoding="utf-8-sig").splitlines():
        line = line.strip()
        if match := re.match(r"##\s*([^:]+?)\s*:\s*(.*)", line):
            fields[match.group(1)] = match.group(2)
        elif line and not line.startswith("#"):
            files.append(line.replace("\\", "/"))
    return fields, files


def lua_files(addon: Path, files: list[str]) -> list[Path]:
    """The addon's own Lua files, following XML, without its libraries."""
    found = []
    for name in files:
        path = addon / name
        if name.startswith("Libs/") or not path.is_file():
            continue
        if path.suffix == ".xml":
            folder = path.parent.relative_to(addon)
            inner = re.findall(r'<(?:Script|Include)\s+file="([^"]+)"', path.read_text(encoding="utf-8"))
            found += lua_files(addon, [(folder / n.replace("\\", "/")).as_posix() for n in inner])
        else:
            found.append(path)
    return found


def missing_calls(source: str, functions: set[str], names: set[str], elsewhere: set[str]) -> list[tuple[int, str]]:
    """C_ functions this client lacks and another has, where nothing nearby checks first."""
    lines = source.splitlines()
    found = []
    for number, line in enumerate(lines, 1):
        code = line.split("--", 1)[0]
        for match in re.finditer(r"(?<![\w.:])(C_\w+)\.(\w+)\s*\(", code):
            path = f"{match.group(1)}.{match.group(2)}"
            if path in functions or path in names or path not in elsewhere:
                continue
            # A guard names the function without calling it, on this line or just above.
            nearby = "\n".join(lines[max(0, number - 9):number])
            if re.search(re.escape(path) + r"(?!\s*\(|\w)", nearby) or "pcall" in code:
                continue
            found.append((number, path))
    return found


def functions_in(addon: Path, files: list[str]) -> set[str]:
    """Where each of the addon's functions starts, as file:line, from the Lua compiler."""
    found = set()
    for path in lua_files(addon, files):
        listing = subprocess.run(["luac5.1", "-l", "-p", str(path)], capture_output=True, text=True).stdout
        found.update(f"{path.relative_to(addon).as_posix()}:{n}"
                     for n in re.findall(r"^function <.*:(\d+),\d+>", listing, re.MULTILINE))
    return found


class Checker:
    def __init__(self, addon: Path, work: Path) -> None:
        self.addon, self.work = addon, work
        self.found: dict[tuple[str, str, str], dict] = {}
        self.counting: tuple[str, ...] = QUICK  # classes whose runs count which functions ran
        self.ran: dict[str, set[str]] = defaultdict(set)
        ignore = addon / "tests" / "client_check_ignore.txt"
        lines = ignore.read_text(encoding="utf-8").splitlines() if ignore.is_file() else []
        self.ignored = [line.strip() for line in lines if line.strip() and not line.startswith("#")]

    def add(self, client: str, who: str, kind: str, step: str, where: str, text: str) -> None:
        if any(part in f"{where} {text}" for part in self.ignored):
            return
        entry = self.found.setdefault((kind, where, text), {"clients": defaultdict(set), "steps": []})
        entry["clients"][client].add(who)
        if step and step not in entry["steps"]:
            entry["steps"].append(step)

    def static(self, client: str, files: list[str], api: dict) -> None:
        functions, events = api[client]["functions"], api[client]["events"]
        other = "forever" if client == "retail" else "retail"
        for path in lua_files(self.addon, files):
            source = path.read_text(encoding="utf-8")
            where = path.relative_to(self.addon).as_posix()
            for number, name in missing_calls(source, functions, api[client]["names"],
                                              api[other]["functions"] | api[other]["names"]):
                self.add(client, "", "missing", "", f"{where}:{number}", f"{name} doesn't exist here")
            for number, line in enumerate(source.splitlines(), 1):
                for event in re.findall(r':Register(?:Unit)?Event\(\s*"(\w+)"', line.split("--", 1)[0]):
                    if event not in events:
                        self.add(client, "", "missing", "", f"{where}:{number}",
                                 f"{event} isn't an event here, so registering it raises an error")
                    elif event in api[client]["restricted"]:
                        self.add(client, "", "blocked", "", f"{where}:{number}",
                                 f"addons can't register {event} (ADDON_ACTION_FORBIDDEN)")

    def run(self, client: str, who: str, base: dict, mode: str) -> list[tuple]:
        folder = Path(tempfile.mkdtemp(prefix=f"{client}-{who}-{mode}-", dir=self.work))
        passes = [{"mode": mode, "save": str(folder / "saved.lua"), "saveStates": str(folder / "states.lua")},
                  {"mode": mode, "saved": str(folder / "saved.lua"),
                   "states": str(folder / "states.lua") if mode == "settings" else None}]
        results = []
        for index, extra in enumerate(passes):
            if extra.get("states") and not Path(extra["states"]).is_file():
                break
            request = folder / f"request{index}.lua"
            request.write_text("local request = " + lua({**base, "class": who, "classID": CLASSES[who], "count": who in self.counting, **extra})
                               + f"\nrequest.docs = dofile({lua(self.work / (client + '-docs.lua'))})"
                               + f"\nrequest.names = dofile({lua(self.work / (client + '-names.lua'))})\nreturn request\n",
                               encoding="utf-8")
            try:
                done = subprocess.run(["lua5.1", str(ROOT / "tools/client_run.lua"), str(request)], cwd=self.work,
                                      capture_output=True, text=True, errors="replace", timeout=120)
            except subprocess.TimeoutExpired:
                results.append((client, who, "error", mode, "", "never finished: probably an endless loop"))
                break
            again = "after a reload: " if index else ""
            self.ran[client].update(line[4:] for line in done.stdout.splitlines() if line.startswith("ran\t"))
            rows = [line.split("\t") for line in done.stdout.splitlines()]
            for row in rows:
                if len(row) == 4 and row[0] in ORDER:
                    results.append((client, who, row[0], again + row[1], row[2], row[3]))
            if done.returncode or not rows or rows[-1][0] != "done":
                results.append((client, who, "error", mode, "", f"the simulated client stopped: {done.stderr.strip()[-300:]}"))
                break
        return results


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("addon", type=Path)
    parser.add_argument("--client", choices=TOCS, help="default: every client the addon has a TOC for")
    parser.add_argument("--class", dest="only", choices=CLASSES, metavar="NAME", help="one class instead of all of them")
    parser.add_argument("--quick", action="store_true", help=f"only {' and '.join(QUICK)}")
    parser.add_argument("-v", "--verbose", action="store_true", help="show when each finding happened")
    parser.add_argument("--unrun", action="store_true", help="list the functions that never ran")
    args = parser.parse_args()
    addon = args.addon.resolve()
    if not shutil.which("lua5.1"):
        raise SystemExit("lua5.1 isn't installed")
    clients = [c for c in ([args.client] if args.client else TOCS)
               if (addon / TOCS[c].format(name=addon.name)).is_file()]
    if not clients:
        raise SystemExit(f"{addon.name} has no TOC for that client")
    blizzard_ui.refresh(sorted(set(blizzard_ui.BRANCHES.values())), False)

    with tempfile.TemporaryDirectory(prefix="client-check-") as temp:
        checker = Checker(addon, Path(temp))
        if args.only:
            checker.counting = (args.only,)
        api = {}
        for client in TOCS:
            functions, events, restricted = documented(client)
            api[client] = {"functions": functions, "events": events, "restricted": restricted, "names": known_names(client)}
        jobs, defined = [], {}
        for client in clients:
            fields, files = toc(addon / TOCS[client].format(name=addon.name))
            checker.static(client, files, api)
            defined[client] = functions_in(addon, files)
            docs = sorted(str(p) for p in (blizzard_ui.CACHE / blizzard_ui.BRANCHES[client] / DOCS).glob("*.lua"))
            (checker.work / f"{client}-docs.lua").write_text(f"return {lua(docs)}\n", encoding="utf-8")
            (checker.work / f"{client}-names.lua").write_text(
                "return " + lua({n: True for n in api[client]["names"]}) + "\n", encoding="utf-8")
            interface = int(re.split(r"\s*,\s*", fields["Interface"])[0])
            saved = [n for key in ("SavedVariables", "SavedVariablesPerCharacter")
                     for n in re.split(r"[\s,]+", fields.get(key, "")) if n]
            setup = addon / "tests" / "client_setup.lua"
            base = {"addon": str(addon), "name": addon.name, "tests": str(ROOT / "tests"), "files": files,
                    "metadata": {addon.name: fields}, "interface": interface, "savedVariables": saved,
                    "version": f"{interface // 10000}.{interface // 100 % 100}.{interface % 100}",
                    "level": LEVELS[client], "knowsSpells": True, "setup": str(setup) if setup.is_file() else None}
            available = CLASSES if client == "retail" else FOREVER_CLASSES
            for who in [args.only] if args.only else QUICK if args.quick else available:
                if who in available:
                    jobs += [(client, who, base, "lifecycle"), (client, who, base, "settings")]
        with ThreadPoolExecutor(WORKERS) as pool:
            for results in pool.map(lambda job: checker.run(*job), jobs):
                for result in results:
                    checker.add(*result)

    failed = False
    for (kind, where, text), entry in sorted(checker.found.items(), key=lambda i: (ORDER.index(i[0][0]), i[0][1:])):
        failed |= kind != "fit"
        who = []
        for client, classes in sorted(entry["clients"].items(), reverse=True):
            classes.discard("")
            total = len(CLASSES if client == "retail" else FOREVER_CLASSES)
            who.append(client + (f" ({', '.join(sorted(classes)).lower()})" if classes and len(classes) <= 3 and total > 3
                                 and not (args.only or args.quick) else ""))
        print(f"{kind:8} {where or '-'}  {text}  [{', '.join(who)}]")
        if args.verbose and entry["steps"]:
            print(f"{'':8} during {'; '.join(entry['steps'][:6])}")
    for client in clients:
        share = len(defined[client] & checker.ran[client]) * 100 // max(len(defined[client]), 1)
        print(f"{client}: ran {share}% of its {len(defined[client])} functions")
        if args.unrun:
            print("  " + "\n  ".join(sorted(defined[client] - checker.ran[client])))
    count = len(checker.found)
    print(f"{addon.name}: {'nothing found' if not count else f'{count} finding(s)'}, "
          f"{len(jobs)} runs across {' and '.join(clients)}")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
