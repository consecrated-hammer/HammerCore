#!/usr/bin/env python3
"""Cut the painted window skins from their masters.

Usage: build_skins.py

Reads art/skins/<skin>-{header,rail,edge,controls}.webp and writes the BLP
textures in skins/<skin>/ plus the measurements in src/SkinArt.lua.  Needs
Pillow and NumPy.  Everything is measured in window units, with the art kept at
its own proportions: only plain boards are ever repeated or mirrored.

Magenta (#FF00FF) in a master is empty space.  The build fails if any words
would sit on art too bright to read them against.
"""

from __future__ import annotations

import argparse
import io
import struct
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
MASTERS, OUTPUT = ROOT / "art" / "skins", ROOT / "skins"
WIDTH, HEADER, RAIL, HEIGHT = 1016, 128, 214, 736   # the window the art was laid out for
BODY = HEIGHT - HEADER
Z = 2                                               # header pixels per unit
CONTRAST = 4.5
MAGENTA = np.array([255, 0, 255])

# lift: how far the body board is brightened. logo/title/inset: where the brand and
# the page title start and how far the header tools stay off the right-hand art.
SKINS = {
    "stable": dict(name="Stable timber", lift=1.12, logo=70, title=282, inset=66, glow=(255, 176, 84), amount=.40, cross=(244, 214, 160)),
    "ivy": dict(name="Ivy and bark", lift=1.3, logo=44, title=268, inset=26, glow=(150, 175, 95), amount=.42, cross=(232, 206, 160)),
    "forge": dict(name="Forge iron", lift=1.45, logo=70, title=282, inset=66, glow=(255, 110, 40), amount=.46, cross=(255, 168, 84)),
    "crypt": dict(name="Crypt bone", lift=1.1, logo=120, title=316, inset=112, glow=(120, 215, 110), amount=.27,
                  keep=((15, 132), (200, 480), (594, 1077), (1145, 1262))),
    "tusk": dict(name="Tusk and hide", lift=.95, logo=124, title=320, inset=112, glow=(255, 120, 55), amount=.40,
                 keep=((0, 498), (781, 1280))),
    "castle": dict(name="Castle gold", lift=1.15, logo=142, title=336, inset=132, glow=(255, 208, 120), amount=.34,
                   keep=((28, 167), (276, 636), (645, 1004), (1113, 1252))),
    "moonwell": dict(name="Moonwell silver", lift=1.1, logo=134, title=328, inset=122, glow=(110, 205, 235), amount=.30),
}
WOOD = ("stable", "ivy", "forge")
# Plain board copied over art that would sit behind words: x0, x1, y0, y1, copy from.
PATCH = {"moonwell": ((140, 228, 28, 84, 380), (772, 858, 28, 72, 560)),
         "crypt": ((280, 346, 24, 68, 400), (696, 782, 24, 70, 590))}


# ---------------------------------------------------------------- image helpers

def load(name): return np.asarray(Image.open(MASTERS / f"{name}.webp").convert("RGB")).astype(float)
def picture(a): return Image.fromarray(np.clip(a, 0, 255).round().astype("uint8"))
def resize(a, w, h): return np.asarray(picture(a).resize((w, h), Image.LANCZOS)).astype(float)
def blur(a, r): return np.asarray(picture(a * 255).filter(ImageFilter.GaussianBlur(r))) / 255.
def grow(a, n): return np.asarray(picture(a * 255).filter(ImageFilter.MaxFilter(n))) / 255.
def grey(c): return c @ np.array([.3, .59, .11])


def luminance(c):
    c = np.asarray(c, float) / 255
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4) @ np.array([.2126, .7152, .0722])


def unkey(e):
    """Magenta master -> colour and alpha, with the pink taken out of the edges."""
    m = np.clip((np.minimum(e[..., 0], e[..., 2]) - e[..., 1]) / 215, 0, 1)
    m[m < .12] = 0
    alpha = 1 - m
    alpha[alpha < .12] = 0
    return np.clip((e - m[..., None] * MAGENTA) / np.maximum(alpha, .05)[..., None], 0, 255), alpha


def resize_alpha(colour, alpha, w, h):
    """Resize premultiplied so empty space never bleeds into the edges."""
    a = np.asarray(Image.fromarray((alpha * 255).round().astype("uint8")).resize((w, h), Image.LANCZOS)) / 255.
    return np.dstack([np.clip(resize(colour * alpha[..., None], w, h) / np.maximum(a, .02)[..., None], 0, 255), a * 255])


def tone(x, skin):
    if skin == "tusk":    # calm the brightest reds
        k = np.clip((x[..., 0] - 2.6 * np.maximum(x[..., 1], x[..., 2])) / 40, 0, 1)[..., None]
        return x * (1 - k) + (x * .56 + grey(x)[..., None] * np.array([.42, .30, .26])) * k
    if skin == "crypt":
        return x * (1 - .24 * np.clip((70 - grey(x)) / 25, 0, 1)[..., None])
    return x


def runs(v, shortest=12):
    v = np.concatenate([[False], v, [False]]).astype(int)
    starts, ends = np.where(np.diff(v) == 1)[0], np.where(np.diff(v) == -1)[0]
    return [(s, e) for s, e in zip(starts, ends) if e - s >= shortest]


# ---------------------------------------------------------------- texture files

def blp(path, rgba, alpha):
    """BLP2 with DXT1 or DXT5 and no smaller copies."""
    h, w = rgba.shape[:2]
    assert (w & (w - 1), h & (h - 1)) == (0, 0), (path, w, h)
    if alpha:   # give empty pixels their neighbours' colour, or the blocks go dark at the edges
        solid = rgba[..., 3:] > 24
        spread = rgba[..., :3] * solid
        weight = solid.astype(float)
        for _ in range(3):
            c = np.stack([blur(spread[..., i] / 255, 2) for i in range(3)], 2) * 255
            n = blur(weight[..., 0], 2)[..., None]
            fill = np.where(n > .004, c / np.maximum(n, .004), spread)
            spread, weight = np.where(weight > 0, spread, fill), np.maximum(weight, n > .004)
        rgba = np.dstack([spread, rgba[..., 3]])
    else:
        rgba = np.dstack([rgba[..., :3], np.full((h, w), 255.)])
    buffer = io.BytesIO()
    picture(rgba).save(buffer, "DDS", pixel_format="DXT5" if alpha else "DXT1")
    data = buffer.getvalue()[128:]
    assert len(data) == w * h // (1 if alpha else 2)
    header = struct.pack("<4sIBBBBII", b"BLP2", 1, 2, 8 if alpha else 0, 7 if alpha else 0, 0, w, h)
    header += struct.pack("<16I", 148 + 1024, *[0] * 15) + struct.pack("<16I", len(data), *[0] * 15) + bytes(1024)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(header + data)


# ---------------------------------------------------------------- cutting

def sprites(skin):
    colour, alpha = unkey(load(f"{skin}-controls"))
    solid, found = alpha > .5, {}
    names = [["menu"], ["button"], ["field"], ["tab", "x", "knob"], ["card"], ["cardsel"]]
    rows = runs(solid.sum(1) > 40)
    assert len(rows) == len(names), (skin, rows)
    for (y0, y1), row in zip(rows, names):
        columns = runs(solid[y0:y1].sum(0) > 6)
        assert len(columns) == len(row), (skin, row, columns)
        for (x0, x1), name in zip(columns, row):
            found[name] = np.dstack([tone(colour[y0:y1, x0:x1], skin), alpha[y0:y1, x0:x1] * 255])
    if skin in WOOD:   # the wooden X is too faint until it's repainted light
        x = found["x"]
        h, w = x.shape[:2]
        yy, xx = np.mgrid[:h, :w]
        level = grey(x[..., :3])
        if skin != "stable":
            limit = 75 if skin == "ivy" else 70
            level = np.where(grow(level / 255, 7 if skin == "ivy" else 3) * 255 > limit, 0, 255)
        middle = (abs(yy - h / 2) < h * .31) & (abs(xx - w / 2) < w * .31)
        ink = (np.clip((52 - blur(level / 255., 3) * 255) / 18, 0, 1) * middle)[..., None]
        x[..., :3] = x[..., :3] * (1 - ink) + np.array(SKINS[skin]["cross"]) * ink
    return found


def squeeze(head, columns, depth, fixed):
    """Flatten an ornament (moonwell's silver peaks) towards the edge it hangs from."""
    source, height = head.copy(), head.shape[0]
    for x, w in columns:
        kept = depth * (1 - w)
        if fixed == "bottom":
            top = height - depth
            y = np.arange(top, height)
            q = top + (y - (height - kept)) * depth / kept
            low = np.clip(np.floor(q), top, height - 1).astype(int)
            high, f = np.clip(low + 1, top, height - 1), (q - np.floor(q))[:, None]
            head[top:, x] = np.where((q < top)[:, None], source[top - 1, x], source[low, x] * (1 - f) + source[high, x] * f)
        else:
            q = np.arange(depth) * depth / kept
            low = np.clip(np.floor(q), 0, depth).astype(int)
            high, f = np.clip(low + 1, 0, depth), (q - np.floor(q))[:, None]
            head[:depth, x] = np.where((q > depth)[:, None], source[depth, x], source[low, x] * (1 - f) + source[high, x] * f)


def header(skin):
    art = tone(load(f"{skin}-header"), skin)
    key = np.minimum(art[..., 0], art[..., 2]) - art[..., 1]
    middle = art.shape[1] // 2
    seam = int(np.argmax((key[:, middle - 20:middle + 20] > 180).all(1)))
    strip = art[:seam - 5].copy()
    spill = np.clip(np.minimum(strip[..., 0], strip[..., 2]) - strip[..., 1], 0, None)
    spill[spill < 14] = 0
    strip[..., 0] -= spill
    strip[..., 2] -= spill
    H, W = HEADER * Z, WIDTH * Z
    if skin in WOOD:
        head = resize(strip, W, H)
    else:   # true proportions: plain board comes out of the middle instead
        full = resize(strip, round(strip.shape[1] * H / strip.shape[0]), H)
        if skin == "moonwell":
            keep = ((28, 28 + 222 + 0), None, (full.shape[1] // Z - 250, full.shape[1] // Z - 28))
            left, right = (full[:, slice(*(v * Z for v in keep[i]))] for i in (0, 2))
            centre = full[:, keep[0][1] * Z:keep[2][0] * Z]
            head = np.concatenate([left, resize(centre, W - left.shape[1] - right.shape[1], H), right], 1)
        else:
            fade, head = 8 * Z, None
            for x0, x1 in SKINS[skin]["keep"]:
                x0, x1 = x0 * Z, min(x1 * Z, full.shape[1])
                if head is None:
                    head = full[:, x0:x1]
                    continue
                t = np.linspace(0, 1, fade)[None, :, None]
                head = np.concatenate([head[:, :-fade], head[:, -fade:] * (1 - t) + full[:, x0 - fade:x0] * t, full[:, x0:x1]], 1)
            # make up the difference in the plain middle, never at the ends
            spare = W - head.shape[1]
            if spare > 0:
                cut = head.shape[1] // 2
                copy = head[:, cut - spare // 2:cut][:, ::-1]
                head = np.concatenate([head[:, :cut], copy, copy[:, ::-1], head[:, cut + spare % 2 * 0:]], 1)
                head = resize(head, W, H) if head.shape[1] != W else head
            elif spare < 0:
                cut = head.shape[1] // 2 + spare // 2
                t = np.linspace(0, 1, fade)[None, :, None]
                tail = head[:, cut - spare:]
                head = np.concatenate([head[:, :cut - fade], head[:, cut - fade:cut] * (1 - t) + head[:, cut - spare - fade:cut - spare] * t, tail], 1)
    head = head.copy()
    if skin in ("stable", "forge"):   # lift the sprigs that would sit behind words
        green = (head[..., 1] > head[..., 0] * .93) & (head[..., 1] > head[..., 2] * 1.25) & (head.max(2) > 28)
        allowed = np.zeros((H, W), bool)
        allowed[38 * Z:104 * Z, 34 * Z:112 * Z] = 1
        allowed[:104 * Z, (WIDTH - 127) * Z:(WIDTH - 33) * Z] = 1
        g = blur(grow((green & allowed).astype(float), 9 * Z // 2 * 2 + 1), 1.5 * Z)
        g[:, :34 * Z] = 0
        fill = head.copy()
        fill[:, :200 * Z] = head[:, 150 * Z:350 * Z]
        fill[:, 816 * Z:] = head[:, 600 * Z:800 * Z]
        head = head * (1 - g[..., None]) + fill * g[..., None]
    if skin == "moonwell":
        squeeze(head, [(x, .60 * np.clip((200 - abs(x / Z - 507)) / 110., 0, 1)) for x in range(309 * Z, 709 * Z)], 54 * Z, "bottom")
        squeeze(head, [(x, .56 * np.clip(min(x / Z - 234, 794 - x / Z) / 70., 0, 1)) for x in range(235 * Z, 794 * Z)], 50 * Z, "top")
    if skin == "crypt":   # two tusks lost their other half in the cut: carry the rock behind them instead
        seam_right = W - 117 * Z
        for x0, x1, fold in ((95 * Z, 119 * Z, 119 * Z), (seam_right - 10 * Z, seam_right + 3 * Z, seam_right - 10 * Z)):
            g = np.zeros((H, W))
            g[86 * Z:, x0:x1] = 1
            g = blur(g, 1.2 * Z)[..., None]
            mirrored = head[:, np.clip(2 * fold - 1 - np.arange(W), 0, W - 1) if fold == x1 else np.minimum(np.arange(W), fold)]
            head = head * (1 - g) + mirrored * g
    for x0, x1, y0, y1, source in PATCH.get(skin, ()):
        g = np.zeros((H, W))
        g[y0 * Z:y1 * Z, x0 * Z:x1 * Z] = 1
        g = blur(g, 4 * Z)[..., None]
        head = head * (1 - g) + np.roll(head, (x0 - source) * Z, 1) * g
    strands = load(f"{'ivy' if skin in WOOD else skin}-header")
    strands = strands[186:] if skin in WOOD else tone(strands, skin)[seam + 14:]
    return head, strands


def frame_matte(art, limit, axis, board):
    """The frame along the bottom (axis 0) or left (axis 1) that a glow goes behind."""
    d = np.abs(art - board).max(2)
    k = blur(d / 255, .8) * 255 > limit
    if axis == 0:
        k[:int(k.shape[0] * .37)] = 0
        k = np.maximum.accumulate(k, 0)
    else:
        k[:, int(k.shape[1] * .68):] = 0
        k = np.maximum.accumulate(k[:, ::-1], 1)[:, ::-1]
    return blur(k.astype(float), .7)


def pad(a, w, h):
    """Into a power-of-two sheet, repeating the last pixels so nothing bleeds in."""
    return np.pad(a, ((0, h - a.shape[0]), (0, w - a.shape[1]), (0, 0)), mode="edge")


def build(skin):
    spec, out = SKINS[skin], OUTPUT / skin
    head, strands = header(skin)
    limit = 38 if skin == "stable" else 30
    blp(out / "Header.blp", pad(head, 2048, 256), False)
    low = head[HEADER * Z // 2:]
    # judge each stretch of the frame against the board right above it
    step, matte = 75 * Z, np.zeros(low.shape[:2])
    for x in range(0, low.shape[1], step):
        a, b = max(0, x - step // 2), min(low.shape[1], x + step + step // 2)
        board = np.median(low[8 * Z:28 * Z, a:b].reshape(-1, 3), 0)
        matte[:, x:x + step] = frame_matte(low[:, a:b], limit, 0, board)[:, x - a:x - a + step]
    blp(out / "HeaderFrame.blp", pad(np.dstack([low, matte * 255]), 2048, 128), True)

    panel = tone(load(f"{skin}-rail"), skin)
    key = np.minimum(panel[..., 0], panel[..., 2]) - panel[..., 1]
    wide = int(np.argmax((key > 60).mean(0) > .5)) - 2
    tall = round(panel.shape[0] * RAIL / wide)
    units = resize(panel[:, :wide], 512, round(tall * 1024 / BODY))
    top = units.shape[0] - 1024
    units = units[top:] if top >= 0 else np.concatenate([units[:-top][::-1], units])
    blp(out / "Rail.blp", units, False)
    board = np.median(units[:, 100:430].reshape(-1, 3), 0)
    strip = units[:, :64]
    blp(out / "RailFrame.blp", np.dstack([strip, frame_matte(strip, limit, 1, board) * 255]), True)

    kx, ky = 512 / RAIL, 1024 / BODY
    tile = units[int(20 * ky):int(420 * ky), int(24 * kx):int(190 * kx)]
    tile = resize(tile, 256, 512)
    mean = tile.mean((0, 1))
    tile = np.clip((mean + (tile - mean) * .8) * spec["lift"] + 3, 0, 255)
    blp(out / "Board.blp", tile, False)

    colour, alpha = unkey(load(f"{skin}-edge"))
    colour = tone(colour, skin)
    if skin == "ivy":   # purple bark to brown, leaves left alone
        w = np.zeros(alpha.shape)
        w[:, -24:] = w[-24:] = 1
        w[colour[..., 1] > colour[..., 0] * 1.12] = 0
        brown = grey(colour)[..., None] * np.array([1.5, .98, .55]) * .72
        colour = np.clip(colour * (1 - w[..., None]) + brown * w[..., None], 0, 255)
    ew = round(colour.shape[1] * BODY / colour.shape[0])   # units
    per = colour.shape[1] / ew
    side = slice(round((ew - 60) * per), None)
    blp(out / "Edge.blp", resize_alpha(colour[:, side], alpha[:, side], 128, 1024), True)
    foot = slice(-round(16 * colour.shape[0] / BODY), None)
    bar = resize_alpha(colour[foot, :side.start], alpha[foot, :side.start], 512, 32)
    blp(out / "Bar.blp", bar, True)

    colour, alpha = unkey(strands)
    per = colour.shape[1] / WIDTH
    hang = round(colour.shape[0] / per * (1.12 if skin in WOOD else 1))   # units
    if hang > BODY:
        colour, alpha, hang = colour[:int(colour.shape[0] * BODY / hang)], alpha[:int(alpha.shape[0] * BODY / hang)], BODY
    band = round(40 * per)
    both = np.concatenate([colour[:, :band], colour[:, -band:]], 1), np.concatenate([alpha[:, :band], alpha[:, -band:]], 1)
    blp(out / "Strands.blp", resize_alpha(*both, 128, 1024), True)

    parts = sprites(skin)
    sheet, rects, y = np.zeros((512, 512, 4)), {}, 0
    for name, tall in (("card", 128), ("cardsel", 128), ("button", 64), ("field", 64), ("x", 64), ("knob", 64)):
        art = parts[name]
        w = round(art.shape[1] * tall / art.shape[0])
        x = 0
        if name in ("x", "knob"):
            y, x = 392, (0 if name == "x" else 128)
        if w > 508:   # drop plain middle rather than squash it
            full = resize_alpha(art[..., :3], art[..., 3] / 255, w, tall)
            art = np.concatenate([full[:, :254], full[:, w - 254:]], 1)
            w = 508
        else:
            art = resize_alpha(art[..., :3], art[..., 3] / 255, w, tall)
        sheet[y:y + tall, x:x + w] = art
        rects[name] = (x, y, w, tall)
        y += tall + 2
    assert y <= 512
    blp(out / "Controls.blp", sheet, True)

    def middle(name):
        a = parts[name]
        h, w = a.shape[:2]
        return np.median(a[int(h * .4):int(h * .6), int(w * .3):int(w * .7), :3].reshape(-1, 3), 0)
    rim = parts["card"][:max(3, parts["card"].shape[0] // 22), 60:-60]
    rim = np.median(rim[rim[..., 3] > 200][:, :3], 0)
    lit = parts["cardsel"][:6, 60:-60, :3].reshape(-1, 3)
    bright = lambda a: np.percentile(luminance(a), 99)
    clear = {"body": bright(tile), "rail": bright(units[:, int(26 * kx):int(196 * kx)][:int(420 * ky)]),
             "title": bright(head[30 * Z:74 * Z, spec["title"] * Z:(spec["title"] + 330) * Z]),
             "tabs": bright(head[84 * Z:100 * Z, spec["title"] * Z:(spec["title"] + 420) * Z]),
             "brand": bright(head[40 * Z:80 * Z, (spec["logo"] + 60) * Z:(spec["logo"] + 162) * Z]),
             "card": bright(parts["card"][int(parts["card"].shape[0] * .2):int(parts["card"].shape[0] * .8), 60:-60, :3]),
             "field": bright(parts["field"][int(parts["field"].shape[0] * .3):int(parts["field"].shape[0] * .7), 60:-60, :3]),
             "button": bright(parts["button"][int(parts["button"].shape[0] * .3):int(parts["button"].shape[0] * .7), 60:-60, :3])}
    return skin, dict(rects=rects, hang=hang, bar=ew - 60, clear=clear,
                      colours=dict(content=tile.mean((0, 1)), rail=board, raised=middle("card"), field=middle("field"),
                                   edge=rim, lit=np.median(lit, 0)))


def lights():
    """The shared lights behind the selected tab and menu entry, added in the theme's colour."""
    yy, xx = np.mgrid[:64, :128]
    x, y = (xx + .5) * 150 / 128 - 75, 66 + (yy + .5) * 62 / 64
    tab = np.exp(-(x / 36) ** 2) * np.exp(-np.clip(108 - y, 0, None) / 15) * np.clip((y - 66) / 12, 0, 1)
    tab *= np.clip((75 - abs(x)) / 12, 0, 1)
    yy, xx = np.mgrid[:64, :256]
    r, y = np.clip((xx + .5) * 200 / 256 - 9, 0, None), (yy + .5) * 68 / 64 - 34
    menu = (.42 * np.exp(-r / 24) + .58 * np.exp(-(r / 118) ** 2.4)) * np.exp(-np.abs(y / (12.5 + r * .012)) ** 2.6)
    for name, g in (("TabGlow", tab), ("MenuGlow", menu)):
        picture(np.repeat(g[..., None] * 255, 3, 2)).convert("RGBA").save(OUTPUT / f"{name}.tga", compression=None)


# ---------------------------------------------------------------- measurements

def ratio(text, background): return (float(luminance(text)) + .05) / (background + .05)


def lua(results):
    lines = ["-- Written by tools/build_skins.py. Don't edit by hand.", "local HC = select(2, ...).HammerCore", "", "HC.SkinArt = {"]
    colour = lambda c: "{ " + ", ".join(f"{v / 255:.3f}" for v in c) + " }"
    for skin, spec in SKINS.items():
        r = results[skin]
        lines += [f"    {skin} = {{", f'        name = "{spec["name"]}",',
                  f"        logo = {spec['logo']}, title = {spec['title']}, inset = {spec['inset']},",
                  f"        hang = {r['hang']}, bar = {r['bar']}, amount = {spec['amount']},",
                  f"        glow = {colour(spec['glow'])},", "        colours = {"]
        lines += [f"            {k} = {colour(v)}," for k, v in r["colours"].items()]
        lines += ["        },", "        parts = {"]
        lines += [f"            {k} = {{ {', '.join(map(str, v))} }}," for k, v in r["rects"].items()]
        lines += ["        },", "    },"]
    return "\n".join(lines + ["}", ""])


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.parse_args()
    with ProcessPoolExecutor(4) as pool:
        results = dict(pool.map(build, SKINS))
    lights()
    (ROOT / "src" / "SkinArt.lua").write_text(lua(results), encoding="utf-8")
    # the colours Skin.lua and Theme.lua write in, against the brightest art behind them
    words = {"text": (244, 239, 231), "muted": (179, 171, 161), "accent": (234, 187, 107)}
    faint = []
    for skin, r in results.items():
        ratios = {(place, word): ratio(c, v) for place, v in r["clear"].items() for word, c in words.items()
                  if place != "button" or word == "text"}   # button labels are only ever bright
        lowest = min(ratios, key=ratios.get)
        print(f"{skin:9} lowest contrast {ratios[lowest]:.1f} ({lowest[1]} on {lowest[0]})")
        faint += [f"{skin}: {word} on {place} is {v:.1f}" for (place, word), v in ratios.items() if v < CONTRAST]
    if faint:
        raise SystemExit(f"Needs at least {CONTRAST}:\n" + "\n".join(faint))


if __name__ == "__main__":
    main()
