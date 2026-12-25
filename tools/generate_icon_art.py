#!/usr/bin/env python3
"""Draw the art behind HammerCore's icon styles.

Usage: generate_icon_art.py [--preview OUT.png ICON...]

Writes the masks and frames in src/Textures that src/IconStyle.lua uses. The
art is HammerCore's own. --preview draws every style over the given square
icon images, with the same geometry as the Lua, to check a change without
starting the game. Needs Pillow.
"""

from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

TEXTURES = Path(__file__).resolve().parents[1] / "src" / "Textures"
SIZE = 128          # texture size
SCALE = 4           # supersampling
SOFT_PAD = 16       # room for the shadow; IconStyle.lua's SOFT outset is 16/96
SOFT_RADIUS = 0.21  # of the icon's width
DARK_RADIUS = 0.10


def rounded(pad: float, radius: float, inset: float = 0) -> Image.Image:
    """Coverage of a rounded square, inset from the padded icon area."""
    big = Image.new("L", (SIZE * SCALE, SIZE * SCALE))
    low, high = (pad + inset) * SCALE, (SIZE - pad - inset) * SCALE - 1
    ImageDraw.Draw(big).rounded_rectangle((low, low, high, high), max(0, radius - inset) * SCALE, fill=255)
    return big.resize((SIZE, SIZE), Image.LANCZOS)


def flat(colour: int, alpha: Image.Image) -> Image.Image:
    grey = Image.new("L", (SIZE, SIZE), colour)
    return Image.merge("RGBA", (grey, grey, grey, alpha))


def times(alpha: Image.Image, amount: float) -> Image.Image:
    return alpha.point(lambda value: round(value * amount))


def fade_down(start: float, end: float) -> Image.Image:
    """A vertical ramp of strengths from top to bottom."""
    ramp = Image.new("L", (1, SIZE))
    for y in range(SIZE):
        ramp.putpixel((0, y), round(255 * (start + (end - start) * y / (SIZE - 1))))
    return ramp.resize((SIZE, SIZE))


def soft_frame() -> Image.Image:
    radius = SOFT_RADIUS * (SIZE - 2 * SOFT_PAD)
    shape = rounded(SOFT_PAD, radius)
    shadow = ImageChops.offset(shape.filter(ImageFilter.GaussianBlur(5)), 0, 3)
    # Hollow, so the frame can sit above the icon without dimming it.
    art = flat(0, times(ImageChops.multiply(shadow, ImageChops.invert(shape)), 0.9))
    line = ImageChops.subtract(shape, rounded(SOFT_PAD, radius, 2.2))
    art.alpha_composite(flat(0, times(line, 0.5)))
    sheen = ImageChops.subtract(rounded(SOFT_PAD, radius, 2.2), rounded(SOFT_PAD, radius, 4.6))
    art.alpha_composite(flat(255, ImageChops.multiply(sheen, fade_down(0.5, 0))))
    return art


def dark_frame() -> Image.Image:
    radius = DARK_RADIUS * SIZE
    shape = rounded(0, radius)
    art = flat(0, ImageChops.multiply(shape, fade_down(0.08, 0.5)))
    art.alpha_composite(flat(8, ImageChops.subtract(shape, rounded(0, radius, 6))))
    return art


def art() -> dict[str, Image.Image]:
    return {
        "IconSoftMask": flat(255, rounded(0, SOFT_RADIUS * SIZE)),
        "IconSoftFrame": soft_frame(),
        "IconDarkMask": flat(255, rounded(0, DARK_RADIUS * SIZE)),
        "IconDarkFrame": dark_frame(),
    }


def styled(icon: Image.Image, style: str, size: int, pieces: dict[str, Image.Image]) -> Image.Image:
    room = size // 4
    cell = Image.new("RGBA", (size + 2 * room, size + 2 * room))
    crop = icon.convert("RGBA")
    edge = round(crop.width * 0.08)
    crop = crop.crop((edge, edge, crop.width - edge, crop.height - edge))

    def place(image: Image.Image, inset: int, mask: Image.Image | None = None) -> None:
        image = image.resize((size - 2 * inset,) * 2, Image.LANCZOS)
        layer = Image.new("RGBA", cell.size)
        layer.paste(image, (room + inset,) * 2, mask and mask.getchannel("A").resize(image.size, Image.LANCZOS))
        cell.alpha_composite(layer)

    def box(x: int, y: int, w: int, h: int, colour: tuple[int, ...]) -> None:
        cell.paste(colour, (room + x, room + y, room + x + w, room + y + h))

    if style in ("Soft", "Dark"):
        place(crop, 0, pieces[f"Icon{style}Mask"])
        place(pieces[f"Icon{style}Frame"], -round(size / 6) if style == "Soft" else 0)
        return cell
    line = {"Thin": 1, "Pixel": max(2, int(size / 20 + 0.5)), "Class colour": 2, "Bold": 3}[style]
    colour = (255, 124, 10, 255) if style == "Class colour" else (0, 0, 0, 255)
    place(crop, line)
    notch = line if style == "Pixel" else 0
    for x, y, w, h in ((notch, 0, size - 2 * notch, line), (notch, size - line, size - 2 * notch, line),
                       (0, notch, line, size - 2 * notch), (size - line, notch, line, size - 2 * notch)):
        box(x, y, w, h, colour)
    if notch:
        for x in (line, size - 2 * line):
            for y in (line, size - 2 * line):
                box(x, y, line, line, colour)
    return cell


def preview(out: Path, icons: list[Path], pieces: dict[str, Image.Image]) -> None:
    styles, size, zoom = ["Soft", "Thin", "Pixel", "Dark", "Class colour", "Bold"], 40, 3
    images = [Image.open(path) for path in icons]
    row = 74
    sheet = Image.new("RGBA", (90 + len(images) * 46 + 24, row * len(styles) + 8), (92, 104, 84, 255))
    draw = ImageDraw.Draw(sheet)
    for index, style in enumerate(styles):
        draw.text((10, index * row + 32), style, fill=(255, 255, 255, 255))
        for column, image in enumerate(images):
            sheet.alpha_composite(styled(image, style, size, pieces), (84 + column * 46, index * row + 10))
    sheet.resize((sheet.width * zoom, sheet.height * zoom), Image.NEAREST).save(out)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--preview", type=Path, metavar="OUT")
    parser.add_argument("icons", nargs="*", type=Path)
    args = parser.parse_args()
    pieces = art()
    if args.preview:
        preview(args.preview, args.icons, pieces)
        print(f"Wrote {args.preview}")
        return 0
    for name, image in pieces.items():
        image.save(TEXTURES / f"{name}.tga")
        print(f"Wrote {name}.tga")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
