"""Draws an emblem for each battleground, and one for world PvP, into
BoogiesGuildSuite/Textures/Battlegrounds as TGA files.

Run from the repository root with Python 3 and Pillow: python art/make_battleground_icons.py
Add --sheet PATH to also write a PNG of every emblem side by side at a larger size, to look at.

The emblems are made as the dungeons' are (make_dungeon_icons.py): 64x64 RGBA, a round, softly
lit disc in the place's colours with a symbol of it in the middle, sized to sit inside the brass
ring. Only the symbols and colours are new here.
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import make_dungeon_icons as m  # noqa: E402
from make_dungeon_icons import circle, line, rotated  # noqa: E402

OUT = Path(__file__).resolve().parents[1] / "BoogiesGuildSuite" / "Textures" / "Battlegrounds"


# ----------------------------------------------------------------------------------------------
# The symbols: each fills `d` (the symbol) and may fill `a` (an accent in a second colour)
# ----------------------------------------------------------------------------------------------
def flag(d, a):
    """Warsong Gulch: the flag that is carried home."""
    d.polygon([(100, 56), (128, 46), (158, 60), (198, 50), (182, 92), (200, 132), (160, 124), (130, 138),
               (100, 128)], fill=255)
    circle(d, 146, 92, 18, 0)
    circle(a, 146, 92, 11)
    line(a, [(92, 52), (92, 214)], 13)
    circle(a, 92, 44, 11)


def windmill(d, a):
    """Arathi Basin: the farm's windmill, one of the bases fought over."""
    hub = (128, 112)
    for angle in (45, 135, 225, 315):
        blade = [(124, 112), (132, 112), (140, 30), (116, 30)]
        d.polygon(rotated(*hub, blade, angle), fill=255)
        slit = [(126, 92), (130, 92), (132, 46), (124, 46)]
        d.polygon(rotated(*hub, slit, angle), fill=0)
    d.polygon([(104, 214), (112, 128), (144, 128), (152, 214)], fill=255)
    d.polygon([(100, 134), (128, 104), (156, 134)], fill=255)
    d.rectangle((120, 186, 136, 214), fill=0)
    circle(d, 128, 186, 8, 0)
    d.rectangle((122, 148, 134, 162), fill=0)
    circle(a, *hub, 11)


def tower(d, a):
    """Alterac Valley: a tower in the snow, to capture or defend."""
    d.rectangle((92, 98, 164, 208), fill=255)
    for x in (88, 111, 134, 157):
        d.rectangle((x, 74, x + 11, 100), fill=255)
    d.rectangle((84, 94, 172, 106), fill=255)
    d.rectangle((121, 124, 135, 152), fill=0)
    circle(d, 128, 124, 7, 0)
    d.rectangle((112, 176, 144, 208), fill=0)
    circle(d, 128, 176, 16, 0)
    for x in (88, 111, 134, 157):
        a.rectangle((x - 2, 68, x + 13, 76), fill=255)
    a.polygon([(46, 214), (72, 198), (100, 206), (128, 194), (158, 206), (186, 196), (210, 214)], fill=255)
    a.rectangle((46, 208, 210, 220), fill=255)


def palm(d, a):
    """Darkspear Islands: a palm on the trolls' isles."""
    crown = (132, 96)
    for angle, length in ((-168, 74), (-128, 70), (-80, 56), (-34, 72), (6, 70)):
        r = math.radians(angle)
        tip = (crown[0] + length * math.cos(r), crown[1] + length * math.sin(r) + length * 0.35)
        mid = ((crown[0] + tip[0]) / 2, (crown[1] + tip[1]) / 2)
        nx, ny = -math.sin(r) * 13, math.cos(r) * 13
        d.polygon([crown, (mid[0] + nx, mid[1] + ny - 10), tip, (mid[0] - nx * 0.4, mid[1] - ny * 0.4 - 4)], fill=255)
    circle(d, *crown, 12)
    line(a, [(140, 196), (132, 162), (128, 130), (132, 100)], 15)
    a.ellipse((66, 186, 194, 226), fill=255)
    a.rectangle((60, 206, 200, 230), fill=0)
    for y in (210, 224):
        a.line([(56, y), (80, y - 6), (104, y), (128, y - 6), (152, y), (176, y - 6), (200, y)], fill=255, width=6)


def swords(d, a):
    """World PvP: crossed swords."""
    blade = [(121, 44), (128, 26), (135, 44), (135, 160), (121, 160)]
    guard = [(100, 158), (156, 158), (156, 170), (100, 170)]
    grip = [(123, 170), (133, 170), (133, 198), (123, 198)]
    for angle in (-38, 38):
        d.polygon(rotated(128, 118, blade, angle), fill=255)
        a.polygon(rotated(128, 118, guard, angle), fill=255)
        a.polygon(rotated(128, 118, grip, angle), fill=255)
        px, py = rotated(128, 118, [(128, 206)], angle)[0]
        circle(a, px, py, 10)
    for angle in (-38, 38):
        fuller = [(127, 50), (129, 50), (129, 152), (127, 152)]
        d.polygon(rotated(128, 118, fuller, angle), fill=0)


# file name: symbol, disc centre and edge colours, symbol top and bottom colours, accent colour
ICONS = {
    "WarsongGulch": (flag, (40, 86, 44), (9, 22, 10), (236, 84, 60), (132, 26, 20), (156, 110, 64)),
    "ArathiBasin": (windmill, (128, 102, 42), (32, 24, 8), (242, 234, 214), (158, 144, 116), (112, 72, 38)),
    "AlteracValley": (tower, (58, 92, 128), (12, 20, 32), (214, 218, 228), (110, 116, 132), (248, 252, 255)),
    "DarkspearIslands": (palm, (22, 96, 106), (5, 24, 28), (176, 226, 112), (58, 120, 42), (214, 176, 112)),
    "WorldPvP": (swords, (118, 26, 22), (30, 6, 6), (238, 240, 246), (128, 134, 150), (232, 182, 72)),
}


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    m.ICONS.update(ICONS)
    m.OUT = OUT
    made = {name: m.emblem(name) for name in ICONS}
    for name, img in made.items():
        m.save(name, img)
    print("Wrote", len(made), "emblems to", OUT)
    if "--sheet" in sys.argv:
        print("Sheet:", m.sheet(made, sys.argv[sys.argv.index("--sheet") + 1]))
