#!/usr/bin/env python3
"""Which addons carry the painted window themes.

An addon opts in with `skins = { default = "stable" }` in its HC:Init spec.
sync.py then vendors skins/ into Libs/HammerCore/Skins, and check.py expects
it there. Everyone else is spared the 11 MB.
"""

from __future__ import annotations

import re
from pathlib import Path

SPEC = re.compile(r"^\s*skins\s*=\s*\{", re.MULTILINE)


def offers_skins(addon: Path) -> bool:
    return any(SPEC.search(path.read_text(encoding="utf-8")) for path in sorted(addon.glob("*.lua")))
