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
    "stable": dict(name="Stable", lift=1.12, logo=70, title=282, glow=(255, 176, 84), amount=.40, cross=(244, 214, 160)),
    "ivy": dict(name="Ivy", lift=1.3, logo=44, title=268, glow=(150, 175, 95), amount=.42, cross=(232, 206, 160)),
    "forge": dict(name="Forge", lift=1.45, logo=70, title=282, glow=(255, 110, 40), amount=.46, cross=(255, 168, 84)),
    "crypt": dict(name="Crypt", lift=1.2, logo=70, title=282, glow=(140, 180, 120), amount=.36),
    "tusk": dict(name="Tusk", lift=1.2, logo=70, title=282, glow=(225, 140, 75), amount=.38),
    "castle": dict(name="Castle", lift=1.2, logo=70, title=282, glow=(215, 185, 125), amount=.36),
    "moonwell": dict(name="Moonwell", lift=1.2, logo=86, title=298, glow=(130, 185, 200), amount=.36, cross=(205, 222, 232)),
}
WOOD = ("stable", "ivy", "forge")
# These headers stop short of the window's edge, so the side posts lean in to
# meet the corners: how far on the left and right, and over what height.
# A window taller than HEIGHT mirrors the top of its posts, so it would need its own bend.
LEAN = {"moonwell": (13, -8, 70), "crypt": (6, -5, 300), "tusk": (8, -5, 90)}
TUCK = 14   # units a post carries on up behind the header frame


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
            found[name] = np.dstack([colour[y0:y1, x0:x1], alpha[y0:y1, x0:x1] * 255])
    if "cross" in SKINS[skin]:   # the painted X is too faint until it's repainted light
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


def header(skin):
    art = load(f"{skin}-header")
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
    else:   # true proportions: plain frame comes out of the middle, where the join shows least
        head = resize(strip, round(strip.shape[1] * H / strip.shape[0]), H)
        spare, fade = head.shape[1] - W, 24 * Z
        assert spare >= 0, (skin, "the header art is too tall for its width")
        if spare:
            starts = range(W // 4, W * 3 // 4)
            x = min(starts, key=lambda x: np.abs(head[:, x:x + fade] - head[:, x + spare:x + spare + fade]).mean())
            t = np.linspace(0, 1, fade)[None, :, None]
            join = head[:, x:x + fade] * (1 - t) + head[:, x + spare:x + spare + fade] * t
            head = np.concatenate([head[:, :x], join, head[:, x + spare + fade:]], 1)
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
    strands = load(f"{'ivy' if skin in WOOD else skin}-header")
    strands = strands[186:] if skin in WOOD else strands[seam + 14:]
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


def lean(art, wide, by, over, hold=None, empty=False):
    """Slide the top of a side piece sideways, easing back to nothing lower down.

    wide is its width in units.  Past hold units the art stays where it is.
    """
    h, w = art.shape[:2]
    t = np.clip(1 - np.arange(h) * BODY / h / over, 0, 1)
    slide = by * (t * t * (3 - 2 * t))[:, None]
    x = (np.arange(w) + .5)[None, :] * wide / w
    if hold:
        slide = slide * np.clip((hold * 3 - x) / (hold * 2), 0, 1)
    source = np.broadcast_to((x - slide) * w / wide - .5, (h, w))
    near = np.clip(np.floor(source).astype(int), 0, w - 1)
    far, part = np.minimum(near + 1, w - 1), np.clip(source - near, 0, 1)[..., None]
    row = np.arange(h)[:, None]
    colour, alpha = art[..., :3], (art[..., 3:] if art.shape[2] == 4 else np.full((h, w, 1), 255.))
    if empty:
        alpha = np.where(((source < 0) | (source > w - 1))[..., None], 0, alpha[row, near] * (1 - part) + alpha[row, far] * part)
    else:
        alpha = alpha[row, near] * (1 - part) + alpha[row, far] * part
    colour = colour[row, near] * (1 - part) + colour[row, far] * part
    return np.dstack([colour, alpha]) if art.shape[2] == 4 else colour


def natural(colour, skin):
    """Take the last of the key colour out of a thin strand, and the green it leaves behind."""
    c = colour.copy()
    if skin != "moonwell":   # whose flowers are meant to be purple
        c[..., 2] = np.minimum(c[..., 2], c[..., 1] * .95)
    if skin == "tusk":
        c[..., 1] = np.minimum(c[..., 1], c[..., 0] * .8)
    c[..., 1] = np.minimum(c[..., 1], np.maximum(c[..., 0], c[..., 2]) * 1.12)
    return c


def tuck(head, pieces):
    """Carry the side pieces up behind the header's lower frame.

    pieces are (art with alpha, x in units, width in units, brightness, height).
    """
    tall = TUCK * Z
    low = head[-tall:]
    solid = blur(low.max(2) / 255, .8) * 255 > 46
    under = ~np.maximum.accumulate(solid[::-1], 0)[::-1]      # below the lowest bit of frame
    depth = np.cumsum(under, 0)                               # how far below it
    shade = np.clip(.35 + depth / (4 * Z), 0, 1)
    shade = np.where(under.all(0), np.linspace(0, 1, tall)[:, None], shade)
    for art, x, wide, light, height in pieces:
        rows = round(art.shape[0] * TUCK / height)
        top = resize_alpha(art[:rows, :, :3], art[:rows, :, 3] / 255, round(wide * Z), tall)[::-1]
        a = round(x * Z)
        b = min(low.shape[1], a + top.shape[1])
        top = top[:, :b - a]
        cover = top[..., 3:] / 255 * blur(under[:, a:b].astype(float), .6)[..., None]
        low[:, a:b] = low[:, a:b] * (1 - cover) + top[..., :3] * light * shade[:, a:b, None] * cover


def pad(a, w, h):
    """Into a power-of-two sheet, repeating the last pixels so nothing bleeds in."""
    return np.pad(a, ((0, h - a.shape[0]), (0, w - a.shape[1]), (0, 0)), mode="edge")


def build(skin):
    spec, out = SKINS[skin], OUTPUT / skin
    head, strands = header(skin)
    limit = 38 if skin == "stable" else 30

    panel = load(f"{skin}-rail")
    key = np.minimum(panel[..., 0], panel[..., 2]) - panel[..., 1]
    wide = int(np.argmax((key > 60).mean(0) > .5)) - 2
    tall = round(panel.shape[0] * RAIL / wide)
    units = resize(panel[:, :wide], 512, round(tall * 1024 / BODY))
    top = units.shape[0] - 1024
    units = units[top:] if top >= 0 else np.concatenate([units[:-top][::-1], units])
    board = np.median(units[:, 100:430].reshape(-1, 3), 0)
    strip = np.dstack([units[:, :64], frame_matte(units[:, :64], limit, 1, board) * 255])
    left, right, over = LEAN.get(skin, (0, 0, 1))
    tucked, plain = [], units.copy()
    if left:
        spill = np.clip(np.minimum(units[:, 490:, 0], units[:, 490:, 2]) - units[:, 490:, 1], 0, None)
        units[:, 490:, 0] -= spill   # the key colour beside the divider
        units[:, 490:, 2] -= spill
        post = np.dstack([units, blur((blur(np.abs(units - board).max(2) / 255, .8) * 255 > limit).astype(float), .7) * 255])
        post[:, 64:470, 3] = 0
        post = lean(post, RAIL, left, over, 26)
        units, strip = post[..., :3], lean(strip, RAIL / 8, left, over)
        tucked.append((post, 0, RAIL, .6, BODY))
    blp(out / "Rail.blp", units, False)
    blp(out / "RailFrame.blp", strip, True)

    kx, ky = 512 / RAIL, 1024 / BODY
    tile = plain[int(20 * ky):int(420 * ky), int(24 * kx):int(190 * kx)]
    tile = resize(tile, 256, 512)
    mean = tile.mean((0, 1))
    tile = np.clip((mean + (tile - mean) * .8) * spec["lift"] + 3, 0, 255)
    blp(out / "Board.blp", tile, False)

    colour, alpha = unkey(load(f"{skin}-edge"))
    if skin == "ivy":   # purple bark to brown, leaves left alone
        w = np.zeros(alpha.shape)
        w[:, -24:] = w[-24:] = 1
        w[colour[..., 1] > colour[..., 0] * 1.12] = 0
        brown = grey(colour)[..., None] * np.array([1.5, .98, .55]) * .72
        colour = np.clip(colour * (1 - w[..., None]) + brown * w[..., None], 0, 255)
    if skin in LEAN:
        colour = natural(colour, skin)
    ew = round(colour.shape[1] * BODY / colour.shape[0])   # units
    per = colour.shape[1] / ew
    side = slice(round((ew - 60) * per), None)
    edge = resize_alpha(colour[:, side], alpha[:, side], 128, 1024)
    if right:
        edge = lean(edge, 60, right, over)
        tucked.append((edge, WIDTH - 60, 60, 1, BODY))
    blp(out / "Edge.blp", edge, True)
    foot = slice(-round(16 * colour.shape[0] / BODY), None)
    bar = resize_alpha(colour[foot, :side.start], alpha[foot, :side.start], 512, 32)
    blp(out / "Bar.blp", bar, True)

    colour, alpha = unkey(strands)
    if skin in LEAN:
        colour = natural(colour, skin)
    per = colour.shape[1] / WIDTH
    hang = round(colour.shape[0] / per * (1.12 if skin in WOOD else 1))   # units
    if hang > BODY:
        colour, alpha, hang = colour[:int(colour.shape[0] * BODY / hang)], alpha[:int(alpha.shape[0] * BODY / hang)], BODY
    band = round(40 * per)
    both = np.concatenate([colour[:, :band], colour[:, -band:]], 1), np.concatenate([alpha[:, :band], alpha[:, -band:]], 1)
    both = resize_alpha(*both, 128, 1024)
    if left:   # hang is this sheet's height, not the whole side
        scale = over * BODY / hang
        both = np.concatenate([lean(both[:, :64], 40, left, scale, None, True), lean(both[:, 64:], 40, right, scale, None, True)], 1)
        tucked += [(both[:, :64], 0, 40, 1, hang), (both[:, 64:], WIDTH - 40, 40, 1, hang)]
    blp(out / "Strands.blp", both, True)

    if tucked:
        tuck(head, tucked)
    blp(out / "Header.blp", pad(head, 2048, 256), False)
    low = head[HEADER * Z // 2:]
    # judge each stretch of the frame against the board right above it
    step, matte = 75 * Z, np.zeros(low.shape[:2])
    for x in range(0, low.shape[1], step):
        a, b = max(0, x - step // 2), min(low.shape[1], x + step + step // 2)
        above = np.median(low[8 * Z:28 * Z, a:b].reshape(-1, 3), 0)
        matte[:, x:x + step] = frame_matte(low[:, a:b], limit, 0, above)[:, x - a:x - a + step]
    blp(out / "HeaderFrame.blp", pad(np.dstack([low, matte * 255]), 2048, 128), True)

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
    clear = {"body": bright(tile), "rail": bright(plain[:, int(26 * kx):int(196 * kx)][:int(420 * ky)]),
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
                  f"        logo = {spec['logo']}, title = {spec['title']},",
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
