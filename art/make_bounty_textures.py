"""Draws the Bounty Board's textures into BoogiesGuildSuite/Textures as TGA files.

Run from the repository root with any Python 3: python art/make_bounty_textures.py
Everything is drawn from seeded noise, so a run gives the same files every time.

    Parchment.tga  256x256 RGB    aged paper with darker, worn edges, stretched over each panel
    Splat.tga      128x128 RGBA   a dried blood splatter
    Cross.tga      128x128 RGBA   a red brush-stroke X, laid over a fulfilled bounty
    Ring.tga        64x64  RGBA   a brass ring around a portrait
"""
import math
import random
import struct
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / "BoogiesGuildSuite" / "Textures"


def write_tga(path, width, height, pixels, alpha):
    """pixels: rows top to bottom of (r, g, b[, a]) tuples. Stored top-left first, like Logo.tga."""
    depth = 32 if alpha else 24
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, width, height, depth, (8 if alpha else 0) | 0x20)
    body = bytearray()
    for row in pixels:
        for p in row:
            r, g, b = (max(0, min(255, int(round(c)))) for c in p[:3])
            body += bytes((b, g, r))
            if alpha:
                body.append(max(0, min(255, int(round(p[3])))))
    path.write_bytes(header + bytes(body))


class Noise:
    """Value noise on a wrapping lattice, summed over octaves."""

    def __init__(self, seed, size=256):
        rng = random.Random(seed)
        self.size = size
        self.grid = [rng.random() for _ in range(size * size)]

    def value(self, x, y):
        s = self.size
        x0, y0 = math.floor(x), math.floor(y)
        fx, fy = x - x0, y - y0
        fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
        g = self.grid
        a = g[(y0 % s) * s + x0 % s]
        b = g[(y0 % s) * s + (x0 + 1) % s]
        c = g[((y0 + 1) % s) * s + x0 % s]
        d = g[((y0 + 1) % s) * s + (x0 + 1) % s]
        return (a + (b - a) * fx) * (1 - fy) + (c + (d - c) * fx) * fy

    def fbm(self, x, y, scale, octaves=5, falloff=0.5):
        total, amp, norm = 0.0, 1.0, 0.0
        for _ in range(octaves):
            total += self.value(x / scale, y / scale) * amp
            norm += amp
            amp *= falloff
            scale /= 2
        return total / norm


def smooth(edge0, edge1, x):
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3 - 2 * t)


def parchment():
    size = 256
    mottle, grain, wear, fibre = Noise(11), Noise(12), Noise(13), Noise(14)
    rng = random.Random(15)
    stains = [(rng.uniform(20, 236), rng.uniform(20, 236), rng.uniform(14, 40), rng.uniform(0.04, 0.09)) for _ in range(7)]
    base = (226, 197, 146)
    edge = (146, 96, 48)
    rows = []
    for y in range(size):
        row = []
        for x in range(size):
            m = mottle.fbm(x, y, 96, 4) - 0.5
            g = grain.fbm(x * 3.1, y * 3.1, 8, 2) - 0.5
            f = fibre.fbm(x * 0.35, y * 4.0, 24, 3) - 0.5
            shade = 1 + m * 0.20 + g * 0.07 + f * 0.05
            for sx, sy, r, depth in stains:
                d = math.hypot(x - sx, y - sy) / r
                if d < 1.25:
                    ring = math.exp(-((d - 1) ** 2) / 0.02) * 0.6
                    shade -= depth * (smooth(1.2, 0.0, d) * 0.6 + ring)
            # Worn edges: ragged by noise, darker toward the rim.
            dx, dy = abs(x - 127.5) / 127.5, abs(y - 127.5) / 127.5
            reach = max(dx, dy) ** 3 * 0.55 + math.hypot(dx, dy) * 0.45
            reach += (wear.fbm(x, y, 32, 4) - 0.5) * 0.22
            burn = smooth(0.80, 1.05, reach) * 0.9
            color = [base[i] * shade * (1 - burn) + edge[i] * burn * (0.85 + shade * 0.15) for i in range(3)]
            row.append(color)
        rows.append(row)
    write_tga(OUT / "Parchment.tga", size, size, rows, False)


def splat():
    size = 128
    shape, tone = Noise(21, 64), Noise(22, 64)
    rng = random.Random(23)
    drops = [(64, 64, 30)]
    for _ in range(26):
        angle, dist = rng.uniform(0, math.tau), rng.uniform(30, 58)
        drops.append((64 + math.cos(angle) * dist, 64 + math.sin(angle) * dist, rng.uniform(1.6, 5.5)))
    streaks = [(rng.uniform(0, math.tau), rng.uniform(34, 56), rng.uniform(2.2, 4.2)) for _ in range(7)]
    rows = []
    for y in range(size):
        row = []
        for x in range(size):
            inside = 0.0
            for i, (cx, cy, r) in enumerate(drops):
                d = math.hypot(x - cx, y - cy)
                wobble = (shape.fbm(x, y, 18, 3) - 0.5) * (r * 0.9 if i == 0 else r * 0.5)
                inside = max(inside, smooth(r + wobble + 1.2, r + wobble - 1.2, d))
            ang = math.atan2(y - 64, x - 64)
            dist = math.hypot(x - 64, y - 64)
            for a, length, width in streaks:
                off = abs(math.sin(ang - a)) * dist
                if math.cos(ang - a) > 0 and dist < length:
                    w = width * (1 - dist / length) + 0.6
                    inside = max(inside, smooth(w + 0.8, w - 0.8, off))
            t = tone.fbm(x, y, 20, 3)
            dark = 0.65 + t * 0.5
            row.append((120 * dark, 12 * dark, 10 * dark, 235 * inside))
        rows.append(row)
    write_tga(OUT / "Splat.tga", size, size, rows, True)


def cross():
    size = 128
    rough, drip = Noise(31, 64), Noise(32, 64)
    rows = []
    for y in range(size):
        row = []
        for x in range(size):
            alpha, depth = 0.0, 0.0
            for (x0, y0, x1, y1) in ((14, 16, 114, 112), (112, 14, 18, 114)):
                vx, vy = x1 - x0, y1 - y0
                length = math.hypot(vx, vy)
                t = ((x - x0) * vx + (y - y0) * vy) / (length * length)
                if t < -0.03 or t > 1.03:
                    continue
                px, py = x0 + vx * t, y0 + vy * t
                off = math.hypot(x - px, y - py)
                # A brush stroke: wide in the middle, tapering and dry at both ends.
                width = 9.5 * (0.45 + 0.55 * math.sin(math.pi * max(0.0, min(1.0, t))) ** 0.6)
                width += (rough.fbm(t * 90, off * 0.5, 10, 3) - 0.5) * 5
                a = smooth(width + 1.0, width - 1.0, off)
                bristle = rough.fbm(t * 220, off * 6, 6, 2)
                if t < 0.12 or t > 0.88:
                    a *= smooth(0.25, 0.55, bristle)
                if a > alpha:
                    alpha, depth = a, off / max(width, 1)
            fleck = drip.fbm(x, y, 9, 3)
            shade = 0.80 + fleck * 0.35 - depth * 0.25
            row.append((178 * shade, 22 * shade, 16 * shade, 245 * alpha))
        rows.append(row)
    write_tga(OUT / "Cross.tga", size, size, rows, True)


def ring():
    size = 64
    rows = []
    for y in range(size):
        row = []
        for x in range(size):
            d = math.hypot(x - 31.5, y - 31.5)
            a = smooth(31.8, 30.6, d) * smooth(25.6, 26.8, d)
            light = 0.75 + 0.35 * (31.5 - y) / 31.5 * 0.5 + 0.25 * math.cos((d - 28.5) * 1.1)
            row.append((205 * light, 160 * light, 82 * light, 255 * a))
        rows.append(row)
    write_tga(OUT / "Ring.tga", size, size, rows, True)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    parchment()
    splat()
    cross()
    ring()
    print("Wrote", ", ".join(sorted(p.name for p in OUT.glob("*.tga"))))
