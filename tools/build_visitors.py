#!/usr/bin/env python3
"""Packs art/visitors.webp into src/Textures/Visitors.blp, the little visitors beside More addons.

The art is a 4 by 3 grid on magenta with the axe beside it; the wisp and the glint are drawn here.
Each cell is 64 px and its picture stays within 26 px of the middle, so src/Visitor.lua can turn it."""
import sys
from pathlib import Path
import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from build_skins import blp  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
CELL, REACH = 64, 25.5


def cut(art):
    """RGBA from a picture on magenta."""
    a = np.asarray(art.convert("RGB")).astype(float)
    key = np.clip((np.minimum(a[..., 0], a[..., 2]) - a[..., 1] - 30) / 150, 0, 1)
    alpha = np.clip(1 - key * 1.15, 0, 1)
    spill = np.clip(np.minimum(a[..., 0], a[..., 2]) - a[..., 1], 0, None) * (alpha < .98)
    colour = a - np.dstack([spill, np.zeros_like(spill), spill])
    return np.dstack([np.clip(colour, 0, 255), alpha * 255])


def fit(rgba):
    """The picture centred in a cell, as large as its reach allows."""
    ys, xs = np.where(rgba[..., 3] > 60)
    cx, cy = (xs.min() + xs.max()) / 2, (ys.min() + ys.max()) / 2
    reach = np.hypot(xs - cx, ys - cy).max()
    r = int(np.ceil(reach * CELL / 2 / REACH))
    pre = rgba.copy()
    pre[..., :3] *= pre[..., 3:] / 255
    out = np.zeros((2 * r, 2 * r, 4))
    x0, y0 = int(round(cx)) - r, int(round(cy)) - r
    h, w = rgba.shape[:2]
    out[max(0, -y0):h - y0, max(0, -x0):w - x0] = pre[max(0, y0):y0 + 2 * r, max(0, x0):x0 + 2 * r]
    planes = [np.asarray(Image.fromarray(out[..., i].astype("float32")).resize((CELL, CELL), Image.LANCZOS)) for i in range(4)]
    alpha = np.clip(planes[3], 0, 255)
    colour = np.dstack(planes[:3]) * 255 / np.maximum(alpha, 1)[..., None]
    # Lifted a touch, since it's small and sits on a dark board.
    return np.dstack([np.clip(colour * 1.18, 0, 255), alpha])


def light(kind):
    y, x = np.mgrid[:CELL, :CELL] - (CELL - 1) / 2
    d = np.hypot(x, y)
    if kind == "wisp":
        level = np.exp(-(d / 5.5) ** 2) + .42 * np.exp(-(d / 12) ** 2)
        core = np.exp(-(d / 5) ** 2)[..., None]
        colour = np.array([120, 185, 255]) * (1 - core) + np.array([240, 250, 255]) * core
    else:
        ray = lambda a, b, n: np.exp(-np.abs(a) / n) * np.exp(-(b / 1.7) ** 2)
        level = 1.1 * ray(x, y, 9) + 1.1 * ray(y, x, 9) + np.exp(-(d / 4) ** 2) + .16 * np.exp(-(d / 11) ** 2)
        core = np.exp(-(d / 5) ** 2)[..., None]
        colour = np.array([255, 205, 105]) * (1 - core) + np.array([255, 246, 215]) * core
    level = np.clip(level, 0, 1) * np.clip((REACH - d) / 6, 0, 1)
    return np.dstack([colour, level * 255])


def main():
    art = cut(Image.open(ROOT / "art/visitors.webp"))
    height, width = art.shape[0], art.shape[1] * 4 // 5
    cells = [fit(art[r * height // 3:(r + 1) * height // 3, c * width // 4:(c + 1) * width // 4])
             for r in range(3) for c in range(4)]
    cells += [fit(art[:, width:]), light("wisp"), light("glint")]
    sheet = np.zeros((256, 256, 4))
    for index, cell in enumerate(cells):
        y, x = index // 4 * CELL, index % 4 * CELL
        sheet[y:y + CELL, x:x + CELL] = cell
    blp(ROOT / "src/Textures/Visitors.blp", sheet, True)


if __name__ == "__main__":
    main()
