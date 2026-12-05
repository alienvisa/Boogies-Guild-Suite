"""Draws an emblem for each dungeon and raid into BoogiesGuildSuite/Textures/Dungeons as TGA files.

Run from the repository root with Python 3 and Pillow: python art/make_dungeon_icons.py
Add --sheet PATH to also write a PNG of every emblem side by side at a larger size, to look at.

Each emblem is 64x64 RGBA: a round, softly lit disc in the place's colours with a symbol of it in
the middle, sized to sit inside the brass ring (Ring.tga, inner edge at 26.8 of 32). They are drawn
four times larger and scaled down, from shapes and seeded noise, so a run gives the same files.
"""
import math
import random
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
from make_bounty_textures import write_tga  # noqa: E402

OUT = Path(__file__).resolve().parents[1] / "BoogiesGuildSuite" / "Textures" / "Dungeons"
S, C, DISC = 256, 128, 112      # canvas, centre, disc radius (28 of 64)


# ----------------------------------------------------------------------------------------------
# Drawing helpers, on an "L" mask: 255 is the symbol, 0 cuts it away
# ----------------------------------------------------------------------------------------------
def circle(d, x, y, r, v=255):
    d.ellipse((x - r, y - r, x + r, y + r), fill=v)


def line(d, pts, w, v=255):
    d.line(pts, fill=v, width=w, joint="curve")
    for x, y in (pts[0], pts[-1]):
        circle(d, x, y, w / 2 - 0.5, v)


def ring(d, x, y, r, w, v=255):
    circle(d, x, y, r, v)
    circle(d, x, y, r - w, 0 if v else 255)


def rotated(cx, cy, pts, angle):
    a = math.radians(angle)
    ca, sa = math.cos(a), math.sin(a)
    return [(cx + (x - cx) * ca - (y - cy) * sa, cy + (x - cx) * sa + (y - cy) * ca) for x, y in pts]


def mirror(pts):
    return [(S - x, y) for x, y in pts]


# ----------------------------------------------------------------------------------------------
# The symbols: each fills `d` (the symbol) and may fill `a` (an accent in a second colour)
# ----------------------------------------------------------------------------------------------
def flame(d, a):
    circle(d, 128, 170, 46)
    d.polygon([(82, 168), (70, 118), (94, 136), (96, 82), (116, 112), (128, 40), (142, 100), (160, 70),
               (168, 126), (186, 108), (176, 168)], fill=255)
    circle(a, 128, 176, 24)
    a.polygon([(105, 174), (110, 140), (122, 152), (128, 104), (136, 146), (148, 132), (151, 174)], fill=255)


def hammer(d, a):
    d.polygon([(70, 58), (186, 58), (194, 81), (186, 104), (70, 104), (62, 81)], fill=255)
    d.rectangle((119, 100, 137, 206), fill=255)
    circle(d, 128, 210, 13)
    d.polygon([(128, 68), (140, 81), (128, 94), (116, 81)], fill=0)
    for y in (150, 166, 182):
        d.rectangle((115, y, 141, y + 4), fill=0)


def crown(d, a):
    d.rectangle((64, 140, 192, 174), fill=255)
    d.polygon([(64, 142), (64, 80), (92, 118), (110, 66), (128, 106), (146, 66), (164, 118), (192, 80), (192, 142)],
              fill=255)
    for x in (98, 128, 158):
        circle(d, x, 157, 8, 0)
    line(d, [(146, 56), (132, 92), (146, 118), (124, 150), (134, 182)], 8, 0)


def fangs(d, a):
    d.rounded_rectangle((58, 52, 198, 80), radius=12, fill=255)
    left = [(68, 74), (116, 74), (112, 112), (100, 150), (84, 198), (80, 150), (72, 112)]
    d.polygon(left, fill=255)
    d.polygon(mirror(left), fill=255)
    line(a, [(92, 88), (90, 128)], 5)
    line(a, [(164, 88), (166, 128)], 5)


def pickaxe(d, a):
    d.ellipse((72, 40, 228, 196), fill=255)
    d.ellipse((82, 60, 218, 210), fill=0)
    d.rectangle((60, 100, 240, 230), fill=0)
    line(a, [(86, 212), (150, 52)], 17)
    line(d, [(86, 212), (150, 52)], 3, 0)


def moon_tower(d, a):
    circle(d, 160, 70, 34); circle(d, 176, 58, 30, 0)
    d.rectangle((78, 110, 150, 212), fill=255)
    for x in (78, 101, 124): d.rectangle((x, 92, x + 16, 112), fill=255)
    d.rectangle((150, 146, 178, 212), fill=255)
    d.polygon([(144, 150), (164, 108), (184, 150)], fill=255)
    d.rectangle((105, 140, 123, 170), fill=0); circle(d, 114, 140, 9, 0)
    d.rectangle((102, 188, 126, 212), fill=0); circle(d, 114, 188, 12, 0)


def trident(d, a):
    line(d, [(128, 92), (128, 214)], 13)
    d.polygon([(128, 34), (142, 66), (134, 66), (134, 100), (122, 100), (122, 66), (114, 66)], fill=255)
    d.arc((80, 30, 176, 116), 0, 180, fill=255, width=13)
    for x in (86, 170):
        d.polygon([(x, 40), (x + 10, 70), (x - 10, 70)], fill=255)
        d.rectangle((x - 6, 64, x + 6, 76), fill=255)
    a.polygon([(54, 196), (84, 184), (110, 196), (128, 186), (146, 196), (172, 184), (202, 196), (202, 210),
               (54, 210)], fill=255)


def bars(d, a):
    d.rectangle((72, 92, 184, 202), fill=255)
    circle(d, 128, 92, 56)
    d.rectangle((88, 98, 168, 190), fill=0)
    circle(d, 128, 98, 40, 0)
    for x in (108, 128, 148):
        d.rectangle((x - 5, 58, x + 5, 192), fill=255)
    d.rectangle((86, 132, 170, 142), fill=255)


def spires(d, a):
    d.polygon([(110, 212), (114, 110), (142, 110), (146, 212)], fill=255)
    d.polygon([(100, 116), (128, 30), (156, 116)], fill=255)
    d.rectangle((102, 150, 154, 160), fill=255)
    side = [(74, 212), (78, 148), (98, 148), (102, 212)]
    roof = [(70, 152), (88, 104), (106, 152)]
    for pts in (side, roof):
        d.polygon(pts, fill=255)
        d.polygon(mirror(pts), fill=255)
    a.polygon([(128, 124), (136, 136), (128, 148), (120, 136)], fill=255)
    for x in (88, 168):
        a.rectangle((x - 3, 168, x + 3, 182), fill=255)
    circle(a, 128, 182, 6)


def gear(d, a):
    circle(d, 128, 128, 62)
    for i in range(10):
        tooth = [(118, 52), (138, 52), (142, 72), (114, 72)]
        d.polygon(rotated(128, 128, tooth, i * 36), fill=255)
    circle(d, 128, 128, 26, 0)
    for i in range(5):
        x, y = rotated(128, 128, [(128, 84)], i * 72 + 36)[0]
        circle(d, x, y, 8, 0)


def thorns(d, a):
    pts = [(66, 206), (98, 170), (96, 138), (128, 116), (160, 112), (172, 80), (190, 52)]
    line(d, pts, 22); rng = random.Random(11)
    for i, ((x0, y0), (x1, y1)) in enumerate(zip(pts, pts[1:])):
        mx, my = (x0 + x1) / 2, (y0 + y1) / 2; dx, dy = x1 - x0, y1 - y0; n = math.hypot(dx, dy); ux, uy = dx / n, dy / n
        s = 1 if i % 2 == 0 else -1; length = 34 + rng.random() * 8
        tip = (mx - uy * length * s + ux * 10, my + ux * length * s + uy * 10)
        d.polygon([(mx - ux * 14, my - uy * 14), (mx + ux * 14, my + uy * 14), tip], fill=255)
    a.polygon([(128, 116), (110, 96), (100, 70), (124, 86), (136, 110)], fill=255)


def shield(d, a):
    d.polygon([(70, 56), (186, 56), (186, 122), (172, 170), (128, 212), (84, 170), (70, 122)], fill=255)
    d.polygon([(82, 68), (174, 68), (174, 120), (162, 162), (128, 198), (94, 162), (82, 120)], fill=0)
    d.polygon([(88, 74), (168, 74), (168, 119), (157, 158), (128, 190), (99, 158), (88, 119)], fill=255)
    a.rectangle((120, 82, 136, 178), fill=255)
    a.rectangle((96, 108, 160, 124), fill=255)
    a.polygon([(120, 82), (128, 66), (136, 82)], fill=255)


def skull(d, a):
    circle(d, 128, 106, 58)
    d.rounded_rectangle((98, 136, 158, 186), radius=12, fill=255)
    circle(d, 106, 112, 16, 0)
    circle(d, 150, 112, 16, 0)
    d.polygon([(128, 130), (119, 150), (137, 150)], fill=0)
    for x in (113, 128, 143):
        d.rectangle((x - 2, 166, x + 2, 186), fill=0)
    for ang in (-60, -20, 20, 60):
        tip = rotated(128, 106, [(128, 30)], ang)[0]
        base = rotated(128, 106, [(120, 52), (136, 52)], ang)
        a.polygon([base[0], tip, base[1]], fill=255)


def tablet(d, a):
    d.rectangle((78, 96, 178, 208), fill=255)
    circle(d, 128, 96, 50)
    for y, x0, x1 in ((96, 104, 152), (124, 96, 142), (152, 108, 160), (180, 96, 132)):
        d.rectangle((x0, y, x1, y + 6), fill=0)
    d.rectangle((150, 124, 156, 146), fill=0)
    d.rectangle((140, 180, 146, 196), fill=0)


def mask(d, a):
    d.ellipse((76, 48, 180, 196), fill=255)
    for pts in ([(80, 60), (66, 26), (98, 52)], [(110, 50), (114, 16), (128, 48)]):
        d.polygon(pts, fill=255)
        d.polygon(mirror(pts), fill=255)
    eye = [(92, 104), (120, 112), (118, 124), (96, 120)]
    d.polygon(eye, fill=0)
    d.polygon(mirror(eye), fill=0)
    d.rounded_rectangle((104, 150, 152, 168), radius=6, fill=0)
    tusk = [(104, 162), (86, 152), (74, 120), (92, 136), (110, 152)]
    a.polygon(tusk, fill=255)
    a.polygon(mirror(tusk), fill=255)


def crystals(d, a):
    centre = [(128, 34), (150, 78), (146, 196), (110, 196), (106, 78)]
    left = [(84, 92), (104, 118), (104, 198), (76, 198), (68, 120)]
    for pts in (centre, left, mirror(left)):
        d.polygon(pts, fill=255)
    a.polygon([(128, 34), (150, 78), (146, 196), (128, 196)], fill=255)
    a.polygon([(84, 92), (104, 118), (104, 198), (88, 198)], fill=255)
    a.polygon(mirror([(84, 92), (68, 120), (76, 198), (80, 198)]), fill=255)


def shackles(d, a):
    for x in (76, 180):
        ring(d, x, 150, 32, 13); d.rectangle((x - 6, 112, x + 6, 124), fill=255)
    d.ellipse((92, 138, 140, 162), fill=255); d.ellipse((102, 145, 130, 155), fill=0)
    d.ellipse((116, 122, 140, 178), fill=255); d.ellipse((123, 132, 133, 168), fill=0)
    d.ellipse((116, 138, 164, 162), fill=255); d.ellipse((126, 145, 154, 155), fill=0)
    d.rectangle((60, 186, 196, 196), fill=0)


def ziggurat(d, a):
    for i, (x0, x1) in enumerate(((62, 194), (76, 180), (90, 166), (104, 152))):
        y1 = 196 - i * 24
        d.rectangle((x0, y1 - 24, x1, y1), fill=255)
    d.rectangle((114, 76, 142, 100), fill=255)
    d.polygon([(106, 80), (128, 54), (150, 80)], fill=255)
    d.rectangle((122, 104, 134, 196), fill=0)
    for y in (116, 134, 152, 170, 188):
        d.rectangle((122, y, 134, y + 4), fill=255)
    a.polygon([(50, 196), (78, 186), (104, 196), (128, 188), (152, 196), (178, 186), (206, 196), (206, 214),
               (50, 214)], fill=255)


def anvil(d, a):
    d.polygon([(66, 92), (196, 92), (196, 110), (170, 120), (160, 150), (178, 176), (178, 198), (78, 198),
               (78, 176), (96, 150), (86, 120), (66, 110), (34, 98), (66, 92)], fill=255)
    a.rectangle((66, 84, 196, 92), fill=255)
    for x, h in ((96, 24), (128, 34), (160, 20)):
        a.polygon([(x - 6, 84), (x, 84 - h), (x + 6, 84)], fill=255)


def mountain(d, a):
    d.polygon([(50, 206), (84, 120), (100, 140), (128, 42), (156, 128), (172, 108), (206, 206)], fill=255)
    line(a, [(128, 58), (122, 100), (132, 132), (120, 170), (126, 204)], 7)
    line(a, [(90, 136), (96, 170), (88, 204)], 5)
    line(a, [(168, 122), (162, 160), (170, 204)], 5)


def wing(d, a):
    edge = [(64, 198), (94, 98), (118, 60), (204, 46), (188, 82), (172, 72), (164, 112), (146, 100), (136, 144),
            (116, 130), (100, 178)]
    d.polygon(edge, fill=255)
    for tip in ((188, 82), (164, 112), (136, 144), (100, 178)):
        line(a, [(118, 62), tip], 5)
    line(a, [(64, 198), (118, 60), (204, 46)], 8)


def club(d, a):
    line(a, [(84, 214), (128, 132)], 15)
    line(d, [(122, 140), (166, 64)], 46)
    rng = random.Random(5)
    for t in (0.15, 0.35, 0.55, 0.75, 0.95):
        x, y = 122 + (166 - 122) * t, 140 + (64 - 140) * t
        for s in (-1, 1):
            nx, ny = 0.866 * s, 0.5 * s
            tip = (x + nx * (34 + rng.random() * 8), y + ny * (34 + rng.random() * 8))
            d.polygon([(x - 6, y - 6), (x + 6, y + 6), tip], fill=255)
    circle(d, 168, 58, 26)


def rune(d, a):
    ring(d, 128, 128, 74, 12)
    for ang in (0, 90, 180, 270):
        x, y = rotated(128, 128, [(128, 54)], ang)[0]
        d.polygon([(x, y - 12), (x + 10, y), (x, y + 12), (x - 10, y)], fill=255)
    line(a, [(128, 84), (128, 176)], 12)
    line(a, [(128, 120), (98, 90)], 12)
    line(a, [(128, 120), (158, 90)], 12)
    line(a, [(128, 150), (104, 172)], 10)


def book(d, a):
    left = [(52, 84), (124, 100), (124, 196), (52, 178)]
    d.polygon(left, fill=255)
    d.polygon(mirror(left), fill=255)
    d.rectangle((124, 98, 132, 196), fill=0)
    for i in range(5):
        y = 114 + i * 14
        d.line([(64, y), (114, y + 4)], fill=0, width=4)
        d.line([(192, y), (142, y + 4)], fill=0, width=4)
    circle(a, 128, 66, 22)
    a.rounded_rectangle((116, 76, 140, 94), radius=4, fill=255)
    circle(a, 120, 64, 6, 0)
    circle(a, 136, 64, 6, 0)


def ruin(d, a):
    d.rectangle((62, 80, 194, 206), fill=255)
    d.rectangle((96, 132, 160, 206), fill=0)
    circle(d, 128, 132, 32, 0)
    for x in (62, 98):
        d.rectangle((x + 10, 66, x + 24, 82), fill=255)
    d.polygon([(130, 76), (198, 76), (198, 140), (180, 118), (168, 132), (158, 100), (144, 108)], fill=0)
    for x, y in ((76, 110), (176, 160), (82, 172)):
        d.rectangle((x - 6, y - 4, x + 6, y + 4), fill=0)
    a.polygon([(176, 196), (184, 170), (196, 182), (204, 160), (210, 196)], fill=255)


def dragon(d, a):
    d.polygon([(54, 152), (68, 120), (98, 100), (124, 98), (150, 104), (198, 118), (210, 132), (174, 138),
               (204, 152), (162, 160), (132, 172), (96, 180), (68, 178)], fill=255)
    for pts in ([(96, 104), (66, 54), (114, 98)], [(118, 100), (110, 42), (138, 100)]):
        d.polygon(pts, fill=255)
    d.polygon([(142, 114), (162, 118), (146, 124)], fill=0)
    d.polygon([(174, 138), (204, 152), (196, 138)], fill=0)
    a.polygon([(142, 114), (162, 118), (146, 124)], fill=255)
    for x in (180, 190):
        a.polygon([(x, 138), (x + 4, 148), (x + 8, 138)], fill=255)


def tree(d, a):
    for x, y, r in ((128, 84, 44), (90, 108, 32), (166, 108, 32), (106, 66, 30), (150, 66, 30), (128, 120, 30)):
        circle(d, x, y, r)
    trunk = [(114, 212), (118, 152), (104, 132), (118, 138), (128, 122), (138, 138), (152, 132), (138, 152),
             (142, 212)]
    a.polygon(trunk, fill=255)
    a.polygon([(100, 212), (118, 196), (120, 212)], fill=255)
    a.polygon([(156, 212), (138, 196), (136, 212)], fill=255)


def barrow(d, a):
    d.ellipse((50, 112, 206, 280), fill=255)
    d.rectangle((40, 200, 216, 256), fill=0)
    d.rectangle((110, 150, 146, 200), fill=0)
    circle(d, 128, 150, 18, 0)
    for x, h in ((84, 26), (172, 26), (128, 40)):
        top = 120 - h if x == 128 else 150 - h
        d.rectangle((x - 7, top, x + 7, top + h + 10), fill=255)
    circle(a, 128, 172, 6)


def key(d, a):
    ring(d, 90, 96, 34, 14); line(d, [(114, 120), (190, 196)], 14)
    for t, length in ((0.62, 24), (0.86, 30)):
        x, y = 114 + 76 * t, 120 + 76 * t
        line(d, [(x, y), (x - length * 0.7, y + length * 0.7)], 11)


# file name: symbol, disc centre and edge colours, symbol top and bottom colours, accent colour
ICONS = {
    "RagefireChasm": (flame, (130, 34, 14), (42, 8, 4), (255, 190, 80), (220, 80, 26), (255, 238, 150)),
    "HallOfThanes": (hammer, (64, 76, 98), (18, 22, 32), (230, 234, 238), (140, 150, 162), None),
    "RuinsOfLordaeron": (crown, (62, 82, 44), (14, 22, 10), (252, 218, 124), (168, 118, 48), None),
    "WailingCaverns": (fangs, (34, 98, 86), (7, 28, 24), (246, 240, 220), (186, 172, 138), (150, 200, 120)),
    "Deadmines": (pickaxe, (104, 70, 36), (30, 18, 8), (220, 222, 228), (128, 132, 140), (170, 118, 66)),
    "ShadowfangKeep": (moon_tower, (66, 38, 84), (15, 8, 22), (228, 222, 244), (140, 128, 172), None),
    "BlackfathomDeeps": (trident, (22, 56, 104), (5, 12, 30), (196, 238, 244), (70, 150, 172), (60, 120, 190)),
    "StormwindStockade": (bars, (76, 64, 58), (20, 16, 14), (214, 214, 220), (112, 112, 122), None),
    "CityOfDalaran": (spires, (82, 44, 120), (18, 8, 32), (238, 220, 255), (150, 110, 212), (255, 150, 255)),
    "Gnomeregan": (gear, (36, 92, 86), (8, 22, 22), (220, 230, 226), (120, 140, 136), None),
    "RazorfenKraul": (thorns, (80, 86, 36), (20, 22, 8), (208, 196, 124), (112, 96, 46), None),
    "ScarletMonastery": (shield, (128, 22, 26), (34, 5, 8), (246, 236, 212), (192, 172, 140), (206, 34, 30)),
    "RazorfenDowns": (skull, (74, 96, 118), (14, 20, 30), (242, 242, 232), (170, 176, 182), (196, 180, 120)),
    "Uldaman": (tablet, (116, 90, 56), (30, 22, 14), (238, 218, 172), (160, 130, 90), None),
    "ZulFarrak": (mask, (160, 96, 40), (44, 22, 8), (240, 200, 140), (168, 108, 58), (250, 244, 224)),
    "Maraudon": (crystals, (66, 92, 48), (14, 22, 10), (200, 140, 236), (112, 56, 156), (244, 214, 255)),
    "AlcazPrison": (shackles, (88, 44, 32), (22, 10, 8), (206, 206, 212), (100, 100, 112), None),
    "SunkenTemple": (ziggurat, (32, 86, 58), (8, 22, 14), (210, 218, 164), (112, 128, 80), (70, 160, 150)),
    "BlackrockDepths": (anvil, (118, 32, 10), (30, 8, 4), (196, 190, 196), (82, 76, 86), (255, 146, 40)),
    "LowerBlackrockSpire": (mountain, (98, 42, 20), (26, 10, 5), (196, 180, 170), (104, 92, 88), (255, 128, 34)),
    "UpperBlackrockSpire": (wing, (60, 24, 22), (12, 4, 4), (230, 94, 62), (124, 28, 22), (40, 20, 18)),
    "DireMaul": (club, (32, 76, 64), (8, 20, 16), (206, 176, 126), (112, 82, 46), (150, 104, 60)),
    "ShapersTerrace": (rune, (22, 66, 86), (5, 15, 22), (180, 240, 255), (70, 160, 200), (230, 255, 255)),
    "Scholomance": (book, (54, 80, 42), (12, 20, 10), (236, 230, 200), (160, 150, 120), (190, 240, 160)),
    "Stratholme": (ruin, (74, 54, 86), (18, 12, 22), (204, 198, 214), (110, 100, 122), (255, 140, 50)),
    "OnyxiasLair": (dragon, (60, 18, 18), (12, 3, 3), (212, 82, 70), (110, 24, 24), (255, 214, 90)),
    "HyjalSummit": (tree, (28, 44, 78), (6, 10, 22), (182, 232, 150), (70, 130, 60), (166, 116, 72)),
    "BarrowDeeps": (barrow, (48, 60, 54), (10, 14, 12), (176, 186, 146), (86, 96, 70), (120, 230, 160)),
    "Unknown": (key, (84, 72, 60), (20, 16, 12), (250, 214, 120), (166, 116, 46), None),
}


# ----------------------------------------------------------------------------------------------
# Composing an emblem
# ----------------------------------------------------------------------------------------------
def vertical(top, bottom):
    """A top-to-bottom gradient over the canvas."""
    g = Image.linear_gradient("L").resize((S, S))
    return Image.composite(Image.new("RGB", (S, S), bottom), Image.new("RGB", (S, S), top), g)


def disc_mask():
    m = Image.new("L", (S, S), 0)
    circle(ImageDraw.Draw(m), C - 0.5, C - 0.5, DISC)
    return m


def background(inner, outer, seed):
    g = Image.radial_gradient("L").resize((S * 2, S * 2)).crop((S // 2, S // 2, S + S // 2, S + S // 2))
    g = g.point(lambda v: min(255, int(255 * (v / 128) ** 1.4)))
    # lit from above left: the centre of the light sits up and to the left of the disc's
    lit = Image.new("L", (S, S), 0)
    circle(ImageDraw.Draw(lit), C - 22, C - 28, 70, 255)
    lit = lit.filter(ImageFilter.GaussianBlur(40))
    bg = Image.composite(Image.new("RGB", (S, S), outer), Image.new("RGB", (S, S), inner), g)
    bright = Image.blend(bg, Image.new("RGB", (S, S), tuple(min(255, int(c * 1.35)) for c in inner)), 0.5)
    bg = Image.composite(bright, bg, lit.point(lambda v: v // 2))
    random.seed(seed)
    noise = Image.effect_noise((S // 4, S // 4), 40).resize((S, S), Image.BICUBIC)
    fine = Image.effect_noise((S, S), 22)
    grain = Image.blend(noise, fine, 0.4).convert("RGB")
    return ImageChops.overlay(bg, grain)


SHIFTS = {}


def emblem(name):
    draw, inner, outer, top, bottom, accent = ICONS[name]
    sym, acc = Image.new("L", (S, S), 0), Image.new("L", (S, S), 0)
    draw(ImageDraw.Draw(sym), ImageDraw.Draw(acc))
    # centre the symbol (with its accent) on the disc, whatever coordinates it was drawn at
    x0, y0, x1, y1 = (ImageChops.lighter(sym, acc) if accent else sym).getbbox()
    dx, dy = round(C - (x0 + x1) / 2), round(C - (y0 + y1) / 2)
    sym, acc = ImageChops.offset(sym, dx, dy), ImageChops.offset(acc, dx, dy)
    SHIFTS[name] = (dx, dy)
    shape = ImageChops.lighter(sym, acc) if accent else sym
    outline = shape.filter(ImageFilter.MaxFilter(11))
    shadow = ImageChops.offset(outline, 5, 7).filter(ImageFilter.GaussianBlur(6))

    img = background(inner, outer, sum(map(ord, name))).convert("RGBA")
    dark = Image.new("RGBA", (S, S), (10, 6, 2, 255))
    img = Image.composite(dark, img, shadow.point(lambda v: int(v * 0.7)))
    img = Image.composite(Image.new("RGBA", (S, S), (24, 14, 6, 255)), img, outline)
    fill = vertical(top, bottom).convert("RGBA")
    # a sheen across the upper left of the symbol
    sheen = Image.new("L", (S, S), 0)
    circle(ImageDraw.Draw(sheen), C - 30, C - 40, 60, 90)
    sheen = sheen.filter(ImageFilter.GaussianBlur(30))
    fill = Image.composite(Image.new("RGBA", (S, S), (255, 255, 255, 255)), fill, sheen)
    img = Image.composite(fill, img, sym)
    if accent:
        img = Image.composite(Image.new("RGBA", (S, S), accent + (255,)), img, acc)
    # the disc, with a dark edge under the ring
    edge = Image.new("L", (S, S), 0)
    circle(ImageDraw.Draw(edge), C - 0.5, C - 0.5, DISC)
    circle(ImageDraw.Draw(edge), C - 0.5, C - 0.5, DISC - 10, 0)
    edge = edge.filter(ImageFilter.GaussianBlur(5))
    img = Image.composite(Image.new("RGBA", (S, S), (8, 4, 2, 255)), img, edge.point(lambda v: int(v * 0.8)))
    img.putalpha(disc_mask())
    return img.resize((64, 64), Image.LANCZOS)


def save(name, img):
    rows = [[img.getpixel((x, y)) for x in range(64)] for y in range(64)]
    write_tga(OUT / (name + ".tga"), 64, 64, rows, True)


def sheet(images, path):
    cols, cell = 8, 96
    names = list(images)
    rows = (len(names) + cols - 1) // cols
    out = Image.new("RGBA", (cols * cell, rows * cell), (60, 44, 30, 255))
    for i, name in enumerate(names):
        x, y = (i % cols) * cell + 8, (i // cols) * cell + 8
        big = images[name].resize((80, 80), Image.LANCZOS)
        out.alpha_composite(big, (x, y))
    out.save(path)
    return path


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    made = {name: emblem(name) for name in ICONS}
    for name, img in made.items():
        save(name, img)
    print("Wrote", len(made), "emblems to", OUT)
    if "--sheet" in sys.argv:
        print("Sheet:", sheet(made, sys.argv[sys.argv.index("--sheet") + 1]))
