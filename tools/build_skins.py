#!/usr/bin/env python3
"""Cut the painted window skins from their masters.

Usage: build_skins.py

Reads art/skins/<skin>-{header,rail,edge,controls,parts}.webp and writes the BLP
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
    "cog": dict(name="Cog", lift=1.2, logo=70, title=282, glow=(230, 160, 80), amount=.36, cross=(226, 208, 178)),
    "voodoo": dict(name="Voodoo", lift=1.2, logo=70, title=282, glow=(95, 180, 165), amount=.36),
    "totem": dict(name="Totem", lift=1.2, logo=70, title=282, glow=(225, 155, 80), amount=.36),
    "zephyr": dict(name="Zephyr", lift=1.2, logo=84, title=296, glow=(150, 190, 215), amount=.34),
    "winterveil": dict(name="Winter Veil", lift=1.2, logo=84, title=296, glow=(235, 175, 95), amount=.34),
}
WOOD = ("stable", "ivy", "forge")
# These headers stop short of the window's edge, so the side posts lean in to
# meet the corners: how far on the left and right, and over what height.
# A window taller than HEIGHT mirrors the top of its posts, so it would need its own bend.
LEAN = {"moonwell": (13, -8, 70), "crypt": (6, -5, 300), "tusk": (8, -5, 90),
        "cog": (.1, -.1, 90), "voodoo": (.1, -.1, 90), "totem": (.1, -.1, 90), "zephyr": (.1, -.1, 90),
        "winterveil": (.1, -.1, 90)}
TUCK = 14   # units a post carries on up behind the header frame


# What moves in each theme (src/SkinLife.lua), in units of the piece it's painted on.
# glows: piece, kind, middle x and y, width and height, strength.
# bends: piece, kind, left, top, right, bottom, the point that moves, how far it moves.
#        A flame's point goes just above its tip; any lower and the tip folds over.
#        Everything on the outline stays put, so there's no join to see.
# moving: parts cut out of the header and rail masters into <skin>-parts.webp.
#        piece, kind, the point it turns on, the box drawn round that point (left, top, right,
#        bottom), the same point in the sheet in pixels, pixels a unit, then two numbers:
#        gear: degrees a second. needle: resting angle, seconds a cycle. swing: degrees, pace.
#        drift: how far, seconds a cycle. rise: a puff, how far up, seconds; list it twice in a
#        row and the two take turns. wisp: a light that wanders, added over the art, degrees a
#        second, seconds behind the others on its path.
#        Later parts are drawn over earlier ones. The box must hold the part however far it turns.
# heap: leaves that drop off the vines and pile up (src/SkinHeap.lua), read from the same sheet.
#        scale: pixels a unit. leaves: each one's middle in the sheet, then where its stem ends
#        from there, in units. vines: where stems hang from. floor: the hollow they settle in,
#        left to right. fox: its two pictures in the sheet, where it stands, width, height.
#        caps: each toadstool's middle, foot, width, height and picture.
# scene: what builds up at the foot of the menu (src/SkinScenes.lua, SkinScenes2.lua). theme: whose. sprites: each
#        one's left, top, right and bottom in the sheet, the point it's placed by, pixels a unit.
# motes: x, y and width they start from, how far they rise, seconds, how many, size, strength, colour.
LIFE = {
    "ivy": dict(glows=[("Header", "breath", 48, 12, 92, 56, .5), ("Rail", "breath", 37, 562, 60, 64, .6),
                       ("Edge", "breath", 45, 576, 26, 52, .6)],
                bends=[],
                moving=[("Rail", "swing", 14.6, 461.3, -12.6, -4.3, 14.0, 19.6, 112.4, 295.7, 2, 12, 1.7),
                        ("Rail", "swing", 21.9, 482.9, -10.1, -6.7, 17.9, 18.3, 379.7, 222.1, 2, 11, 1.5),
                        ("Rail", "swing", 39.8, 522.7, -18.2, -7.9, 25.6, 30.9, 320.5, 26.9, 2, 10, 1.2),
                        ("Rail", "swing", 18.3, 502.8, -18.3, -4.9, 18.7, 26.3, 47.0, 217.9, 2, 10, 1.35),
                        ("Rail", "swing", 63.0, 541.7, -12.0, -5.0, 20.7, 20.7, 213.4, 220.1, 2, 12, 1.6),
                        ("Rail", "swing", 79.6, 559.2, -15.2, -5.0, 17.5, 21.1, 305.5, 218.7, 2, 12, 1.45),
                        ("Rail", "swing", 17.2, 562.5, -11.7, -5.1, 9.5, 16.7, 182.2, 295.3, 2, 11, 1.75),
                        ("Rail", "swing", 195.6, 477.0, -23.0, -6.0, 17.4, 27.4, 277.3, 128.7, 2, 10, 1.4),
                        ("Rail", "swing", 189.6, 526.7, -28.2, -7.1, 20.2, 35.7, 69.1, 25.3, 2, 9, 1.15),
                        ("Rail", "swing", 193.6, 559.8, -14.7, -1.3, 13.4, 24.0, 39.6, 288.8, 2, 11, 1.6),
                        ("Rail", "swing", 157.1, 557.9, -25.1, -6.0, 21.2, 29.9, 61.8, 129.2, 2, 10, 1.3),
                        ("Rail", "swing", 122.6, 577.7, -22.8, -4.5, 21.0, 27.2, 380.1, 125.8, 2, 10, 1.35),
                        ("Header", "swing", 56.2, 25.1, -19.4, -7.1, 20.7, 28.6, 166.8, 130.6, 2, 11, 1.4),
                        ("Header", "swing", 25.1, 44.3, -22.3, -8.7, 19.7, 30.1, 441.1, 27.3, 2, 11, 1.6),
                        ("Header", "swing", 11.9, 68.1, -13.9, -3.5, 15.9, 28.2, 135.2, 214.3, 2, 10, 1.3),
                        ("Header", "swing", 986.2, 1.3, -34.7, -7.0, 28.2, 33.1, 202.5, 26.6, 2, 9, 1.2)],
                heap=dict(scale=2.1, leaves=[(51, 423, 3.8, -14.0), (153, 423, -12.6, -10.3), (255, 423, -15.7, -2.3), (357, 423, 12.0, -10.5), (459, 423, 4.0, -14.5)],
                          vines=[(15, 397), (207, 424), (13.5, 429), (203, 453), (14, 445), (207, 398)],
                          floor=[(40, 505), (60, 533), (80, 555), (112, 573), (135, 563), (155, 546), (170, 526), (180, 505)],
                          fox=dict(open=(520, 4, 670, 204), shut=(676, 4, 826, 204), y=542, wide=63, tall=84),
                          caps=[(96, 562, 17, 46, (520, 230, 552, 318)), (124, 567, 36, 24, (558, 230, 636, 282)),
                                (146, 556, 30, 32, (642, 230, 707, 300)), (72, 551, 12, 32, (520, 230, 552, 318)),
                                (164, 540, 24, 16, (558, 230, 636, 282))]),
                motes=(24, 566, 40, 70, 9, 5, 5, .7, (120, 235, 220))),
    "stable": dict(glows=[("Rail", "flame", 178, 543, 62, 66, .42)],
                   bends=[("Header", "leaf", 60, 3, 100, 42, 77, 33, 1.5, .6)],
                   motes=(140, 560, 62, 80, 11, 5, 3.5, .5, (255, 205, 120)),
                  scene=dict(theme="stable", sprites=dict(
                      wheel=(91, 91, 267, 267, 179.0, 179.0, 1.6), chew=(401, 48, 554, 184, 554.5, 88.8, 1.4),
                      horse=(640, 45, 780, 179, 780.0, 85.2, 1.4), front=(826, 3, 1015, 244, 826.0, 3.0, 1.7),
                      shoe=(639, 263, 711, 340, 675.0, 265.7, 2), henup=(387, 256, 464, 351, 429.3, 321.0, 1.8),
                      hen=(788, 280, 856, 353, 824.9, 352.4, 1.8), back=(894, 250, 1006, 362, 950.0, 306.0, 1),
                      hendown=(21, 382, 100, 449, 59.0, 420.8, 1.8), puff=(149, 387, 200, 437, 174.5, 412.0, 1.7),
                      stretch=(234, 365, 333, 443, 284.0, 441.7, 1.8), mouse1=(505, 271, 577, 288, 546.6, 286.3, 2.4),
                      mouse2=(505, 365, 575, 383, 546.0, 381.3, 2.4), awake=(897, 372, 987, 444, 942.2, 443.2, 1.8),
                      tuft=(354, 408, 414, 431, 384.0, 419.5, 2.3), asleep=(593, 386, 683, 450, 638.0, 449.1, 1.8),
                      halo=(692, 389, 756, 453, 724.0, 421.0, 6.4), wall=(432, 378, 482, 434, 457.0, 406.0, 1),
                      straw2=(765, 406, 798, 411, 781.5, 408.5, 3), straw1=(809, 406, 842, 410, 825.5, 408.0, 3),
                      nail=(850, 389, 877, 416, 863.5, 402.5, 2.6)
                  ))),
    "forge": dict(glows=[("Rail", "coal", 55, 566, 56, 48, .8), ("Rail", "coal", 153, 562, 50, 46, .8),
                         ("Rail", "coal", 131, 586, 64, 28, .8), ("Edge", "coal", 44, 574, 28, 34, .7),
                         ("Header", "coal", 82, 104, 74, 44, .9)],
                  bends=[("Header", "leaf", 59, 2, 104, 42, 78, 33, 1.5, .6)],
                  motes=(44, 582, 118, 85, 4.5, 7, 3.5, 1, (255, 140, 50)),
                 scene=dict(theme="forge", sprites=dict(
                     hammer=(39, 102, 237, 173, 232.6, 137.8, 2.2), axe=(339, 29, 391, 149, 365.0, 89.0, 2.0),
                     axehot=(517, 29, 569, 149, 543.0, 89.0, 2.0), sword=(656, 67, 784, 109, 720.0, 88.0, 2.0),
                     swordhot=(832, 67, 960, 109, 896.0, 88.0, 2.0), shoe=(655, 197, 731, 278, 693.0, 278.0, 2.0),
                     shoehot=(777, 197, 853, 278, 815.0, 278.0, 2.0), tankard=(898, 198, 978, 275, 938.0, 275.0, 2.0),
                     tankardhot=(298, 200, 378, 277, 338.0, 277.0, 2.0), crown=(412, 197, 480, 234, 446.0, 234.0, 2.0),
                     crownhot=(504, 197, 572, 234, 538.0, 234.0, 2.0), halo=(403, 256, 467, 320, 435.0, 288.0, 6.4),
                     bar=(473, 256, 581, 292, 527.0, 292.0, 2.0), barhot=(3, 278, 111, 314, 57.0, 314.0, 2.0)
                 ))),
    "castle": dict(glows=[("Header", "flame", 42.5, 14, 76, 60, .42), ("Rail", "flame", 180, 564, 44, 52, .75),
                          ("Edge", "flame", 38.5, 574, 30, 40, .6)],
                   bends=[("Header", "flame", 34, 0, 52, 20.5, 42.5, 3, 2.2, 1.2), ("Rail", "flame", 175, 553, 185, 567.5, 180, 558, 1.1, .9),
                          ("Edge", "flame", 34, 565, 43, 575.5, 38.5, 569, 1, .8)],
                  scene=dict(theme="castle", sprites=dict(
                      sword=(109, 28, 158, 240, 133.5, 240.0, 2.2), trip=(336, 40, 413, 178, 365.7, 177.3, 1.9),
                      hilt=(549, 28, 598, 156, 573.5, 92.0, 2.2), gryphon=(684, 42, 850, 109, 795.6, 93.8, 1.8),
                      down=(682, 193, 847, 251, 793.4, 223.5, 1.8), ghost=(879, 7, 981, 184, 933.5, 180.3, 1.7),
                      salute=(492, 191, 594, 367, 546.4, 364.0, 1.7), stride=(883, 201, 943, 353, 913.2, 352.4, 1.9),
                      pace=(286, 226, 329, 377, 307.5, 376.3, 1.9), puff=(376, 247, 427, 297, 401.5, 272.0, 1.7),
                      stump=(16, 278, 65, 372, 40.5, 372.0, 2.2), flat=(87, 284, 210, 312, 140.7, 311.4, 1.9),
                      halo=(607, 296, 671, 360, 639.0, 328.0, 6.4), helmet=(692, 310, 720, 339, 706.0, 324.5, 2.4)
                  ))),
    "crypt": dict(glows=[("Header", "breath", 63, 18, 86, 44, .6), ("Rail", "flame", 187, 559, 40, 44, .9),
                         ("Rail", "flame", 172.5, 574, 36, 38, .9), ("Edge", "flame", 36.5, 580, 26, 34, .4)],
                  bends=[("Rail", "flame", 181, 548, 193, 564.5, 186.7, 552.5, 1.3, 1), ("Rail", "flame", 166.5, 563, 178.5, 578, 172.5, 567.5, 1.2, .9)],
                 scene=dict(theme="crypt", sprites=dict(
                     ghoul=(18, 28, 254, 163, 252.6, 96.7, 1.9), arm=(316, 21, 376, 160, 346.0, 160.0, 2.1),
                     ghost=(440, 11, 514, 167, 477.0, 89.0, 1.9), mist=(537, 3, 737, 83, 637.0, 43.0, 2),
                     front=(743, 3, 861, 137, 743.0, 3.0, 2.1), up=(884, 32, 972, 84, 926.1, 69.1, 2),
                     skull=(557, 106, 628, 190, 592.5, 148.0, 2.1), flap=(882, 147, 969, 191, 925.3, 159.4, 2),
                     mound=(654, 143, 806, 193, 730.0, 193.0, 2), jaw=(434, 195, 490, 238, 462.0, 216.5, 2.1),
                     halo=(275, 184, 339, 248, 307.0, 216.0, 6.4), bone=(351, 209, 401, 220, 376.0, 214.5, 2.1),
                     clod=(663, 98, 681, 115, 672.0, 106.5, 3)
                 ))),
    "tusk": dict(glows=[("Rail", "coal", 106.5, 573, 62, 34, .9), ("Header", "coal", 46, 28, 96, 64, .45)],
                 bends=[("Rail", "leaf", 160, 484, 180, 524, 169, 512, 2.2, .8)],
                 motes=(90, 578, 32, 75, 5, 5, 3.5, .9, (255, 130, 50)),
                scene=dict(theme="tusk", sprites=dict(
                    rock=(26, 95, 210, 140, 187.4, 117.9, 2), axe=(308, 33, 368, 171, 360.3, 60.9, 2),
                    fly=(463, 15, 578, 204, 494.8, 202.5, 2), howl=(614, 14, 758, 149, 694.5, 147.0, 2),
                    boar2=(784, 27, 957, 98, 880.5, 96.1, 2), boar1=(784, 152, 957, 221, 881.2, 220.2, 2),
                    hang=(624, 173, 688, 362, 656.0, 360.5, 2), snarl=(246, 218, 404, 316, 326.8, 314.2, 2),
                    flame1=(453, 238, 505, 358, 479.0, 358.0, 2.0), flame2=(39, 254, 91, 374, 65.0, 374.0, 2.0),
                    flame3=(750, 267, 802, 387, 776.0, 387.0, 2.0), flame4=(880, 267, 932, 387, 906.0, 387.0, 2.0),
                    puff=(160, 359, 211, 412, 185.5, 385.5, 1.7), log=(254, 371, 329, 390, 291.5, 380.5, 2.2),
                    char=(557, 412, 632, 431, 594.5, 421.5, 2.2), halo=(133, 238, 197, 302, 165.0, 270.0, 6.4)
                ))),
    "moonwell": dict(glows=[("Rail", "breath", 111, 579, 84, 32, .9), ("Header", "breath", 60, 33, 58, 52, .4)],
                     bends=[("Rail", "water", 78, 570, 146, 590, 111, 579, 2.6, .7)],
                     moving=[("Rail", "wisp", 107, 514, -9, -9, 9, 9, 420, 128, 4.2, 0, 1.1),
                             ("Rail", "wisp", 107, 514, -12, -12, 12, 12, 420, 128, 3.2, 0, .7),
                             ("Rail", "wisp", 107, 514, -16, -16, 16, 16, 420, 128, 2.4, 0, .35),
                             ("Rail", "wisp", 107, 514, -25, -25, 25, 25, 90, 128, 2.45, 14, 0),
                             ("Rail", "wisp", 107, 514, -25, -25, 25, 25, 256, 128, 2.45, -23, 0)],
                     motes=(30, 575, 150, 70, 10, 6, 4.5, .7, (170, 220, 235)),
                    scene=dict(theme="moonwell", sprites=dict(
                        deer=(550, 75, 774, 181, 773.1, 126.2, 1.9), front=(815, 3, 958, 242, 815.0, 3.0, 2.1),
                        owl=(17, 302, 196, 360, 113.1, 336.0, 1.9), down=(832, 278, 957, 349, 899.0, 300.6, 1.9),
                        ring=(216, 259, 344, 387, 280.0, 323.0, 12.8), moon=(350, 259, 470, 379, 410.0, 319.0, 2.4),
                        petal=(502, 286, 523, 305, 512.5, 295.5, 3), flower=(571, 276, 605, 307, 588.0, 291.5, 3.4),
                        halo=(627, 259, 691, 323, 659.0, 291.0, 6.4)
                    ))),
    "cog": dict(glows=[("Header", "breath", 53, 38, 84, 76, .45), ("Rail", "breath", 196, 552, 48, 62, .6),
                       ("Edge", "breath", 45, 545, 26, 44, .6)],
                # Teeth: 36, 32 and 24, so each pair keeps in step.
                moving=[("Rail", "gear", 34.7, 562.1, -30, -30, 30, 30, 104, 104, 2.4, 14, 0),
                        ("Rail", "gear", 57.6, 571.8, -21, -21, 21, 21, 284, 76, 2.4, -15.75, 0),
                        ("Rail", "gear", 70.9, 582.7, -12, -12, 12, 12, 396, 44, 2.4, 21, 0),
                        ("Rail", "needle", 176.1, 534, -12, -12, 12, 12, 458, 206, 2.4, 45, 14),
                        ("Header", "gear", 29.7, 74.6, -20.5, -20.5, 20.5, 20.5, 104, 104, 3.5, -14, 0),
                        ("Header", "gear", 55, 98.8, -17.5, -17.5, 17.5, 17.5, 284, 76, 2.88, 15.75, 0),
                        ("Header", "gear", 981.7, 74.6, -21, -21, 21, 21, 104, 104, 3.42, 14, 0),
                        ("Header", "gear", 947.8, 98.6, -17.5, -17.5, 17.5, 17.5, 284, 76, 2.88, -15.75, 0)],
               scene=dict(theme="cog", sprites=dict(
                   jet=(602, 46, 699, 245, 647.9, 242.7, 1.7), hen1=(814, 30, 929, 122, 874.4, 121.7, 2.1),
                   hen2=(816, 178, 912, 276, 863.6, 275.1, 2.1), wheel=(33, 289, 93, 349, 63.0, 319.0, 2.4),
                   puff=(154, 285, 205, 335, 179.5, 310.0, 1.7), halo=(957, 3, 1021, 67, 989.0, 35.0, 6.4),
                   paper=(965, 102, 980, 111, 972.5, 106.5, 3)
               ))),
    "voodoo": dict(glows=[("Rail", "breath", 50.5, 571, 50, 34, .8), ("Rail", "flame", 190, 554, 40, 46, .7),
                          ("Rail", "flame", 176, 562, 34, 40, .7), ("Header", "breath", 58, 30, 116, 60, .4),
                          ("Rail", "breath", 105.5, 564, 40, 24, .8)],
                   bends=[("Rail", "flame", 185, 546, 195, 561, 190, 551, 1.1, 1), ("Rail", "flame", 171, 555, 181, 569, 176, 560, 1.1, .9)],
                   moving=[("Rail", "swing", 9.9, 515.4, -4.2, -30.9, 34.7, 2.1, 339.8, 251.6, 2, 6, 1.3),
                           ("Rail", "swing", 8.6, 526.0, -3.1, -18.6, 37.8, 5.9, 83.3, 340.8, 2, 6, 1.55),
                           ("Rail", "swing", 23.9, 538.6, -1.7, -6.6, 26.1, 14.3, 334.4, 316.7, 2, 9, 1.8),
                           ("Rail", "swing", 14.6, 526.0, -9.1, -1.0, 18.5, 28.3, 25.9, 301.8, 2, 6, 1.45),
                           ("Rail", "swing", 202.9, 518.1, -29.3, -24.3, 4.0, 1.8, 230.5, 350.4, 2, 6, 1.35),
                           ("Rail", "swing", 185.6, 524.7, -25.4, -13.6, -0.3, 4.4, 55.7, 399.8, 2, 8, 1.7),
                           ("Rail", "swing", 205.5, 534.0, -34.3, -17.4, 2.5, 9.9, 492.2, 225.3, 2, 6, 1.5),
                           ("Rail", "swing", 167.1, 555.9, -28.9, -4.7, 0.6, 15.7, 456.3, 313.0, 2, 8, 1.6),
                           ("Rail", "swing", 110.7, 551.2, -15.0, -16.0, 22.2, 2.2, 96.7, 401.5, 2, 5, 1.5),
                           ("Header", "swing", 37.2, 11.6, -14.2, 4.8, 21.6, 50.3, 157.5, 178.1, 2, 6, 1.45),
                           ("Header", "swing", 51.2, 9.9, -9.1, 4.7, 30.4, 56.9, 331.0, -0.5, 2, 6, 1.2),
                           ("Header", "swing", 70.2, 9.9, -6.9, 3.9, 36.4, 44.5, 239.3, 182.5, 2, 6, 1.6),
                           ("Header", "swing", 100.7, 8.3, -6.8, 1.7, 24.9, 27.1, 267.6, 298.1, 2, 6, 1.8),
                           ("Header", "swing", 964.8, 8.3, -57.4, -5.7, -7.6, 38.6, 123.4, 204.0, 2, 5, 1.35),
                           ("Header", "swing", 983.0, 7.4, -40.3, -4.9, 4.9, 48.5, 279.0, 18.7, 2, 5, 1.6),
                           ("Header", "swing", 33.0, 9.0, -16.4, -1.7, 16.6, 83.6, 51.0, 9.0, 2, 5.5, 1.25),
                           ("Header", "swing", 988.0, 9.0, -13.5, -1.6, 12.7, 61.3, 145.5, 9.0, 2, 7, 1.5),
                           ("Rail", "rise", 52, 549, -13.3, -23.7, 14, 21.7, 435.3, 441.7, 2.6, 34, 6),
                           ("Rail", "rise", 52, 549, -13.3, -23.7, 14, 21.7, 435.3, 441.7, 2.6, 34, 6)],
                   motes=(42, 568, 18, 70, 7, 4, 3.5, .6, (120, 225, 205)),
                  scene=dict(theme="voodoo", sprites=dict(
                      leap=(430, 56, 536, 104, 487.8, 88.2, 2.2), skull=(583, 20, 701, 142, 648.0, 118.2, 2),
                      mask=(747, 19, 839, 153, 794.0, 146.7, 2.1), frog=(891, 39, 963, 85, 929.0, 84.9, 2.2),
                      puff=(895, 153, 946, 206, 920.5, 179.5, 1.7), jaw=(522, 177, 606, 224, 563.9, 197.0, 2),
                      chin=(628, 175, 683, 225, 655.9, 176.7, 2.1), bone=(716, 192, 749, 228, 732.5, 210.0, 3),
                      herbs=(792, 190, 822, 228, 807.0, 209.0, 3), shroom=(865, 253, 895, 289, 880.0, 271.0, 3),
                      halo=(919, 238, 983, 302, 951.0, 270.0, 6.4), lizard=(273, 127, 303, 153, 288.0, 140.0, 3),
                      coin=(633, 255, 660, 283, 646.5, 269.0, 3.4), froth=(322, 134, 384, 161, 353.0, 161.0, 2.4),
                      bubble=(979, 127, 1011, 160, 995.0, 143.5, 3.6), drip=(992, 3, 1016, 26, 1004.0, 3.0, 3)
                  ))),
    "totem": dict(glows=[("Header", "breath", 60, 35, 120, 70, .35), ("Rail", "coal", 118, 558, 40, 28, .5)],
                  bends=[("Rail", "water", 110, 500, 142, 552, 118, 526, 2.2, .5)],
                  moving=[("Header", "swing", 19.5, 80.1, -3.0, -57.8, 78.6, 1.9, 114.6, 110.0, 1.7, 4.5, 1.3),
                          ("Header", "swing", 20.1, 80.9, -0.9, -39.9, 72.7, 3.7, 322.9, 334.2, 1.7, 5, 1.7),
                          ("Header", "swing", 28.1, 75.1, -8.4, -9.4, 44.3, 43.6, 240.8, 164.2, 1.7, 9, 1.5),
                          ("Header", "swing", 27.3, 78.0, -9.4, -5.9, 37.0, 49.8, 429.0, 23.2, 1.7, 11, 1.8),
                          ("Header", "swing", 994.5, 80.1, -70.1, -57.2, -0.7, 1.2, 385.9, 108.0, 1.7, 4.5, 1.35),
                          ("Header", "swing", 994.2, 80.9, -69.3, -38.8, 0.0, 3.4, 124.7, 446.8, 1.7, 5, 1.6),
                          ("Header", "swing", 986.3, 73.5, -43.0, -7.5, 7.9, 45.0, 85.8, 279.4, 1.7, 9, 1.45),
                          ("Header", "swing", 989.6, 79.3, -36.8, -5.5, 10.8, 48.5, 176.7, 157.6, 1.7, 11, 1.7),
                          ("Rail", "swing", 19.9, 561.8, -18.2, -66.9, 34.8, -5.7, 369.6, 253.9, 1.7, 4, 1.25),
                          ("Rail", "swing", 23.9, 569.8, -9.7, -57.8, 39.0, 0.7, 139.8, 359.0, 1.7, 5, 1.6),
                          ("Rail", "swing", 198.1, 561.8, -33.0, -68.8, 13.1, -5.8, 65.7, 257.3, 1.7, 4, 1.3),
                          ("Rail", "swing", 190.1, 569.8, -39.3, -52.3, 7.2, 0.8, 292.2, 350.5, 1.7, 5, 1.55),
                          ("Rail", "rise", 126.5, 522.9, -20.7, -36.3, 21.9, 33.2, 49.3, 70.1, 1.7, 46, 7),
                          ("Rail", "rise", 126.5, 522.9, -20.7, -36.3, 21.9, 33.2, 49.3, 70.1, 1.7, 46, 7)],
                  motes=(108, 556, 24, 60, 6, 4, 3, .6, (255, 175, 95)),
                 scene=dict(theme="totem", sprites=dict(
                     serpent=(510, 27, 736, 77, 623.0, 52.0, 1.6), eagle1=(765, 26, 897, 121, 836.8, 95.2, 1.6),
                     eagle2=(519, 130, 653, 215, 590.8, 146.1, 1.6), kodo2=(678, 157, 855, 245, 769.6, 245.1, 1.6),
                     kodo1=(471, 251, 648, 338, 563.1, 340.2, 1.6), wolf2=(661, 265, 844, 336, 771.7, 336.7, 1.6),
                     bear1=(661, 355, 833, 433, 754.1, 433.6, 1.6), wolf1=(366, 358, 553, 425, 476.7, 427.4, 1.6),
                     bear2=(856, 264, 1015, 347, 939.6, 342.6, 1.6), puff=(869, 385, 920, 438, 894.5, 411.5, 1.7),
                     halo=(920, 3, 984, 67, 952.0, 35.0, 6.4)
                 ))),
    "zephyr": dict(glows=[("Header", "breath", 90, 30, 110, 60, .35), ("Rail", "breath", 88, 567, 70, 30, .8)],
                   bends=[("Rail", "leaf", 6, 508, 42, 548, 24, 526, 3.2, .8), ("Rail", "leaf", 30, 522, 80, 570, 60, 551, 1.8, 1.2),
                          ("Rail", "leaf", 146, 519, 170, 547, 158, 531, 2.4, .6), ("Edge", "leaf", 34, 398, 52, 540, 44, 442, 2.6, .5)],
                   moving=[("Header", "swing", 13.6, 14.5, -9.1, -5.1, 40.9, 59.9, 144.8, 242.2, 2, 6, 1.45),
                           ("Header", "swing", 12.0, 20.6, -13.7, -1.5, 35.0, 97.2, 56.2, 15.0, 2, 4, 1.25),
                           ("Header", "swing", 61.9, 37.8, -23.4, -4.5, 22.6, 64.0, 227.5, 19.9, 2, 8, 1.9),
                           ("Header", "swing", 997.4, 12.8, -64.9, -8.1, -0.6, 31.9, 384.0, 253.2, 2, 5, 1.5),
                           ("Header", "swing", 1004.0, 16.5, -47.3, -6.3, 8.0, 65.2, 412.8, 28.0, 2, 5, 1.3),
                           ("Rail", "swing", 184.0, 498.3, -17.1, -2.3, 17.0, 57.4, 53.9, 231.3, 2, 8, 1.9),
                           ("Rail", "drift", 14, 512, -12.5, -12.5, 12.5, 12.5, 429.4, 255.6, 2, 180, 19)],
                  scene=dict(theme="zephyr", sprites=dict(
                      isle=(527, 15, 695, 184, 608.1, 96.9, 1.5579999999999998), gust=(721, 56, 921, 86, 821.0, 71.0, 2),
                      whirl=(738, 158, 829, 335, 785.4, 333.6, 1.23), roar=(870, 153, 977, 289, 927.7, 288.5, 1.107),
                      bolt2=(515, 202, 592, 396, 554.6, 396.0, 1.148), calm=(608, 207, 679, 344, 646.5, 343.8, 1.107),
                      bolt1=(860, 303, 922, 505, 904.5, 505.0, 1.148), puff=(720, 380, 771, 430, 745.5, 405.0, 1.7),
                      blue=(964, 10, 978, 67, 971.0, 38.5, 2.2), white=(957, 310, 971, 367, 964.0, 338.5, 2.2),
                      halo=(598, 355, 662, 419, 630.0, 387.0, 6.4), rock2=(12, 371, 54, 420, 33.0, 395.5, 1.9),
                      rock3=(77, 371, 119, 415, 98.0, 393.0, 1.9), rock1=(943, 88, 985, 130, 964.0, 109.0, 1.9),
                      down=(817, 361, 831, 390, 824.0, 375.5, 2.2)
                  ))),
    "winterveil": dict(glows=[("Header", "flame", 59.5, 11, 80, 60, .42), ("Rail", "flame", 181.5, 531, 64, 74, .6)],
                       bends=[("Header", "flame", 53, 0, 66, 19, 59.5, 2.5, 2, 1), ("Rail", "flame", 177, 522, 187, 535.5, 181.7, 525, 1, .9),
                              ("Header", "leaf", 74, 6, 118, 32, 102, 18, 1.8, .7), ("Header", "leaf", 896, 6, 946, 36, 924, 21, 1.8, .6),
                              ("Edge", "leaf", 24, 521, 44, 548, 32, 536, 1.5, .7)],
                       moving=[("Rail", "swing", 48, 474.5, -9, -2, 9, 20.3, 43.3, 23.7, 2.526, 5, 1.3),
                               ("Rail", "swing", 23.7, 501.5, -9, -2, 9, 22.0, 148.9, 23.9, 2.526, 4, 1.05),
                               ("Rail", "swing", 64.4, 526, -9, -2, 9, 21.3, 253.7, 23.8, 2.526, 6, 1.55)],
                      scene=dict(theme="winterveil", sprites=dict(
                          sleigh=(345, 35, 577, 115, 460.9, 75.0, 1.9), body=(608, 19, 723, 111, 664.3, 110.3, 2.0),
                          lid=(761, 40, 834, 78, 797.4, 77.5, 2.0), up=(876, 25, 943, 76, 921.8, 64.2, 2.4),
                          down=(873, 127, 944, 170, 916.9, 136.8, 2.4), robot=(19, 127, 78, 195, 43.6, 195.1, 2.4),
                          drift=(100, 113, 268, 157, 184.0, 157.0, 2), star=(764, 139, 805, 188, 784.5, 186.0, 2.4),
                          head=(612, 146, 658, 207, 635.1, 194.2, 2.0), box=(283, 162, 347, 221, 315.0, 221.1, 2.0),
                          stand=(369, 162, 432, 212, 411.6, 210.6, 2.4), hat=(458, 171, 504, 204, 480.9, 200.9, 2.0),
                          peck=(108, 171, 165, 222, 138.2, 220.4, 2.4), halo=(523, 153, 587, 217, 555.0, 185.0, 6.4),
                          ball=(977, 14, 999, 35, 988.0, 24.5, 2.4)
                      ))),
}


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


# How red each theme's own thin pieces get beside their green.  Anything redder
# that's also too blue has the key colour showing through it.
REDDEST = {"cog": 1.45, "totem": 1.3, "voodoo": 1.05}


def natural(colour, skin):
    """Take the last of the key colour out of a thin strand, and the green it leaves behind."""
    c = colour.copy()
    if skin in REDDEST:
        spill = np.clip(np.minimum(c[..., 0] - c[..., 1] * REDDEST[skin], c[..., 2] - c[..., 1] * .6), 0, None)
        c[..., 0] -= spill
        c[..., 2] -= spill
    if skin == "zephyr":   # sky blue and cream, never lilac
        blue = c[..., 2] > c[..., 0] * 1.06
        c[..., 1] = np.maximum(c[..., 1], c[..., 2] * np.where(blue, .85, .8))
        c[..., 0] = np.where(blue, np.minimum(c[..., 0], c[..., 1] * .82), np.minimum(c[..., 0], c[..., 1] * 1.25))
    elif skin != "moonwell":   # whose flowers are meant to be purple
        c[..., 2] = np.minimum(c[..., 2], c[..., 1] * .95)
    if skin == "tusk":
        c[..., 1] = np.minimum(c[..., 1], c[..., 0] * .8)
    c[..., 1] = np.minimum(c[..., 1], np.maximum(c[..., 0], c[..., 2]) * 1.12)
    if skin in ("cog", "totem"):   # copper, rawhide and dry grass: brown, never scarlet or green
        red = c[..., 0] > c[..., 1] * 1.75
        c[..., 1] = np.where(red, c[..., 0] / 1.75, c[..., 1])
        c[red] *= .72
        green = (c[..., 2] < c[..., 1] * .8) & (c[..., 1] > c[..., 0] * .84)
        c[..., 1] = np.where(green, c[..., 0] * .84, c[..., 1])
    if skin == "totem":            # its white feathers pick up a pink cast
        pale = c.min(-1) > 90
        c[..., 1] = np.where(pale, np.maximum(c[..., 1], c[..., 0] * .94), c[..., 1])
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
    if skin == "cog":   # its pipe stops in mid air, so it fades out instead of ending in a cut
        high = np.clip((np.arange(edge.shape[0]) / edge.shape[0] * 608 - 468) / 46, 0, 1)
        edge[:, :round(edge.shape[1] * 50 / 60), 3] *= high[:, None]
    blp(out / "Edge.blp", edge, True)
    foot = slice(-round(16 * colour.shape[0] / BODY), None)
    bar = resize_alpha(colour[foot, :side.start], alpha[foot, :side.start], 512, 32)
    blp(out / "Bar.blp", bar, True)

    colour, alpha = unkey(strands)
    if skin in WOOD:   # the pink its thin stem and small leaves picked up from the key, to bark
        w = np.clip((colour[..., 0] / np.maximum(colour[..., 1], 1) - 1.1) / .3, 0, 1)[..., None]
        colour = colour * (1 - w) + grey(colour)[..., None] * np.array([1.25, 1.02, .5]) * w
        colour[..., 1] = np.minimum(colour[..., 1], colour[..., 0] * 1.25)
        colour[..., 2] = np.minimum(colour[..., 2], colour[..., 1] * .6)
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

    glows(skin, out, {"Header": (np.dstack([head, np.full(head.shape[:2], 255.)]), WIDTH),
                      "Rail": (np.dstack([units, np.full(units.shape[:2], 255.)]), RAIL), "Edge": (edge, 60)})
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
    return skin, dict(rects=rects, sheet=moving(skin, out), hang=hang, bar=ew - 60, clear=clear,
                      colours=dict(content=tile.mean((0, 1)), rail=board, raised=middle("card"), field=middle("field"),
                                   edge=rim, lit=np.median(lit, 0)))


def moving(skin, out):
    """The cut-out parts, drawn at the sheet's own size. Returns its width and height."""
    if not {"moving", "scene"} & LIFE[skin].keys():
        return None
    art = np.asarray(Image.open(MASTERS / f"{skin}-parts.webp").convert("RGBA")).astype(float)
    high, wide = art.shape[:2]
    for name, kind, _, _, left, top, right, bottom, u, v, scale, amount, _ in LIFE[skin].get("moving", ()):
        # as far as the box reaches when turned: past the sheet would show
        most = np.radians(amount if kind == "swing" else 12 if kind == "rise" else 180)
        for angle in np.linspace(-most, most, 73):
            for x in (left, right):
                for y in (top, bottom):
                    across = u + (x * np.cos(angle) + y * np.sin(angle)) * scale
                    down = v + (y * np.cos(angle) - x * np.sin(angle)) * scale
                    assert 0 <= across <= wide and 0 <= down <= high, (skin, kind, u, v, "turns off its sheet")
    heap = LIFE[skin].get("heap")
    for u, v, *_ in heap["leaves"] if heap else ():
        # Turned right round and tipped towards you, a leaf reads this far (HALF and THIN in SkinHeap.lua).
        across, down = 17 * 2 ** .5 * heap["scale"], 17 * 2 ** .5 * heap["scale"] / .57
        assert 0 <= u - across and u + across <= wide and 0 <= v - down and v + down <= high, (skin, u, v, "off its sheet")
        seen = art[round(v - down):round(v + down) + 1, round(u - across):round(u + across) + 1, 3] > 60
        y, x = np.nonzero(seen)
        far = np.hypot(x + round(u - across) - u, y + round(v - down) - v).max() / heap["scale"]
        assert far <= 17, (skin, u, v, "is cut off, or sees its neighbour", far)
    blp(out / "Parts.blp", art, True)
    return wide, high


def glows(skin, out, pieces):
    """Each light's own patch of art, faded out to black, to be added back on top as it flares."""
    wanted = LIFE[skin]["glows"]
    sheet = np.zeros((256, 256 if len(wanted) <= 4 else 512, 3))
    yy, xx = (np.mgrid[:128, :128] + .5) / 64 - 1
    r = np.hypot(xx, yy)
    fall = np.clip(1 - r * r, 0, 1) ** 1.5
    for index, (name, kind, cx, cy, w, h, _) in enumerate(wanted):
        art, wide = pieces[name]
        high = HEADER if name == "Header" else BODY
        ky, kx = art.shape[0] / high, art.shape[1] / wide
        y = np.floor((cy + yy * h / 2) * ky).astype(int)
        x = np.floor((cx + xx * w / 2) * kx).astype(int)
        inside = (y >= 0) & (y < art.shape[0]) & (x >= 0) & (x < art.shape[1])
        patch = art[np.clip(y, 0, art.shape[0] - 1), np.clip(x, 0, art.shape[1] - 1)]
        colour = patch[..., :3] * (patch[..., 3:] / 255) * inside[..., None]
        if kind == "flame":   # the flame itself moves, so its light keeps no outline
            colour = np.stack([blur(colour[..., i] / 255, 5) for i in range(3)], 2) * 255 * inside[..., None]
        level = grey(colour)
        bright = np.clip(level / max(1, np.percentile(level[r < .8], 97)), 0, 1)
        hue = np.average(colour.reshape(-1, 3), axis=0, weights=(bright * fall).ravel() ** 3)
        halo = hue / max(1, hue.max()) * 120 * np.exp(-(r / .45) ** 2)[..., None] * inside[..., None]
        lit = (colour * (.35 + .65 * bright[..., None]) + halo * (.6 if kind == "flame" else .25)) * fall[..., None]
        row, column = divmod(index, sheet.shape[1] // 128)
        sheet[row * 128:row * 128 + 128, column * 128:column * 128 + 128] = np.where(lit < 3, 0, lit)
    blp(out / "Glow.blp", sheet, False)


def lights():
    """The shared lights behind the selected tab and menu entry, added in the theme's colour."""
    yy, xx = np.mgrid[:64, :128]
    x, y = (xx + .5) * 150 / 128 - 75, 66 + (yy + .5) * 62 / 64
    tab = np.exp(-(x / 36) ** 2) * np.exp(-np.clip(108 - y, 0, None) / 15) * np.clip((y - 66) / 12, 0, 1)
    tab *= np.clip((75 - abs(x)) / 12, 0, 1)
    yy, xx = np.mgrid[:64, :256]
    r, y = np.clip((xx + .5) * 200 / 256 - 9, 0, None), (yy + .5) * 68 / 64 - 34
    menu = (.42 * np.exp(-r / 24) + .58 * np.exp(-(r / 118) ** 2.4)) * np.exp(-np.abs(y / (12.5 + r * .012)) ** 2.6)
    yy, xx = (np.mgrid[:32, :32] + .5) / 16 - 1
    r = np.hypot(xx, yy)
    mote = np.clip(np.exp(-(r / .22) ** 2) + .35 * np.exp(-(r / .5) ** 2), 0, 1) * np.clip((1 - r) / .3, 0, 1)
    for name, g in (("TabGlow", tab), ("MenuGlow", menu), ("Mote", mote)):
        picture(np.repeat(g[..., None] * 255, 3, 2)).convert("RGBA").save(OUTPUT / f"{name}.tga", compression=None)


# ---------------------------------------------------------------- measurements

def ratio(text, background): return (float(luminance(text)) + .05) / (background + .05)


def table(value):
    if isinstance(value, dict):
        return "{ " + ", ".join(f"{k} = {table(v)}" for k, v in value.items()) + " }"
    if isinstance(value, str):
        return f'"{value}"'
    return "{ " + ", ".join(map(table, value)) + " }" if isinstance(value, (list, tuple)) else f"{value:g}"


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
        lines += ["        },"]
        life, listed = LIFE[skin], lambda values: ", ".join(f'"{v}"' if isinstance(v, str) else f"{v:g}" for v in values)
        for field in ("glows", "bends", "moving"):
            lines += [f"        {field} = {{", *(f"            {{ {listed(v)} }}," for v in life.get(field, ())), "        },"]
        lines += [f"        sheet = {{ {r['sheet'][0]}, {r['sheet'][1]} }},"] if r["sheet"] else []
        if "heap" in life:
            lines += ["        heap = {", *(f"            {k} = {table(v)}," for k, v in life["heap"].items()), "        },"]
        if "scene" in life:
            lines += ["        scene = {", f'            theme = "{life["scene"]["theme"]}",', "            sprites = {",
                      *(f"                {k} = {table(v)}," for k, v in life["scene"]["sprites"].items()), "            },", "        },"]
        if "motes" in life:
            lines += [f"        motes = {{ {listed(life['motes'][:-1])}, {colour(life['motes'][-1])} }},"]
        lines += ["    },"]
    return "\n".join(lines + ["}", ""])


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.parse_args()
    with ProcessPoolExecutor(6) as pool:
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
