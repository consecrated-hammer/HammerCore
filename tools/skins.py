#!/usr/bin/env python3
"""Which addons carry the painted window themes.

An addon opts in with `skins = { default = "stable" }` in its HC:Init spec, in
any of its own Lua files.
sync.py then vendors skins/ into Libs/HammerCore/Skins, and check.py expects
it there. Everyone else is spared the 11 MB.
"""

from __future__ import annotations

import re
from pathlib import Path

SPEC = re.compile(r"\bskins\s*=\s*\{[^{}]*\bdefault\s*=")
COMMENT = re.compile(r"--\[(=*)\[.*?\]\1\]|--[^\n]*", re.DOTALL)
NOT_OURS = {"Libs", "tests", "node_modules"}


def offers_skins(addon: Path) -> bool:
    for path in sorted(addon.rglob("*.lua")):
        parts = path.relative_to(addon).parts[:-1]
        if any(part in NOT_OURS or part.startswith(".") for part in parts):
            continue
        if SPEC.search(COMMENT.sub("", path.read_text(encoding="utf-8"))):
            return True
    return False
