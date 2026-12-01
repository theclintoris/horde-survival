#!/usr/bin/env python3
"""Procedural icon forge for Horde Survival.

Every icon is the same recipe: a dark-teal badge, a flat-shaded low-poly emblem
drawn from polygons, a near-black silhouette outline and a hue-tinted halo. The
art is authored here so the whole set shares one palette, one light direction
and one line weight, and so a colour tweak is one constant instead of 40 files.

Render:  python tools/icon_forge/forge.py
Review:  game/ui/icons/icon_sheet.png
"""
from __future__ import annotations

import argparse
import math
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

S = 1024            # authoring resolution, 4x the delivered size
FINAL = 256         # delivered size
MARGIN = 64         # badge inset at S
RADIUS = 168        # badge corner radius at S

INK = (26, 20, 32)
BADGE_TOP = (20, 35, 43)
BADGE_BOT = (9, 17, 22)
BADGE_RIM = (60, 95, 105)

# Families
WIZ = (142, 123, 240)
CYAN = (111, 227, 240)
CLER = (232, 172, 88)
CREAM = (233, 217, 167)
STAT = (127, 211, 224)
ASP = (176, 124, 232)
STEEL = (168, 184, 198)

# ElementFx.COLORS, scaled 0-255
FIRE = (255, 115, 41)
WATER = (107, 184, 255)
LIGHTNING = (179, 219, 255)
POISON = (133, 219, 92)
ACID = (199, 230, 71)
ICE = (184, 240, 255)
LIGHT = (255, 240, 160)
DEATH = (158, 82, 199)


# ---------------------------------------------------------------- colour utils
def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def light(c, t=0.35):
    return mix(c, (255, 255, 255), t)


def dark(c, t=0.40):
    return mix(c, (0, 0, 0), t)


def rgba(c, a=255):
    return (c[0], c[1], c[2], a)


def vgrad(size, top, bottom):
    strip = Image.new("RGB", (1, size))
    for y in range(size):
        strip.putpixel((0, y), mix(top, bottom, y / (size - 1)))
    return strip.resize((size, size), Image.BILINEAR).convert("RGBA")


# ---------------------------------------------------------------- geometry
def ring_pts(cx, cy, rx, ry, n, rot=-math.pi / 2):
    return [(cx + rx * math.cos(rot + 2 * math.pi * i / n),
             cy + ry * math.sin(rot + 2 * math.pi * i / n)) for i in range(n)]


def scale_pts(pts, cx, cy, s, ox=0.0, oy=0.0):
    return [(cx + (x - cx) * s + ox, cy + (y - cy) * s + oy) for x, y in pts]


def rot_rect(cx, cy, w, h, ang):
    c, s = math.cos(ang), math.sin(ang)
    out = []
    for dx, dy in ((-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)):
        out.append((cx + dx * c - dy * s, cy + dx * s + dy * c))
    return out


def qbez(p0, p1, p2, n=20):
    return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0],
             (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1])
            for t in (i / (n - 1) for i in range(n))]


class Emblem:
    """A transparent layer with just enough drawing verbs for flat facets."""

    def __init__(self):
        self.img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

    def poly(self, pts, c, a=255):
        self.d.polygon(pts, fill=rgba(c, a))

    def ell(self, cx, cy, rx, ry, c, a=255):
        self.d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=rgba(c, a))

    def hole_ell(self, cx, cy, rx, ry):
        self.d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=(0, 0, 0, 0))

    def rrect(self, cx, cy, w, h, r, c, a=255):
        self.d.rounded_rectangle([cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2],
                                 radius=r, fill=rgba(c, a))

    def arc(self, cx, cy, rx, ry, a0, a1, w, c, a=255):
        self.d.arc([cx - rx, cy - ry, cx + rx, cy + ry], a0, a1,
                   fill=rgba(c, a), width=max(1, int(w)))

    def line(self, pts, c, w, a=255):
        w = max(1, int(w))
        col = rgba(c, a)
        self.d.line(pts, fill=col, width=w, joint="curve")
        r = w / 2
        for x, y in pts:
            self.d.ellipse([x - r, y - r, x + r, y + r], fill=col)


# ---------------------------------------------------------------- primitives
def gem(e, cx, cy, r, hue, sides=8, rot=-math.pi / 2, specular=True):
    pts = ring_pts(cx, cy, r, r, sides, rot)
    lx, ly = -0.45, -0.89
    for i in range(sides):
        p0, p1 = pts[i], pts[(i + 1) % sides]
        mx, my = (p0[0] + p1[0]) / 2 - cx, (p0[1] + p1[1]) / 2 - cy
        dot = (mx * lx + my * ly) / max(1e-6, r)
        t = max(-1.0, min(1.0, dot))
        e.poly([(cx, cy), p0, p1], mix(dark(hue, 0.45), light(hue, 0.45), (t + 1) / 2))
    if specular:
        e.ell(cx - r * 0.30, cy - r * 0.40, r * 0.22, r * 0.12, light(hue, 0.78))


def blade(e, x1, y1, x2, y2, w, hue):
    dx, dy = x2 - x1, y2 - y1
    length = math.hypot(dx, dy)
    ux, uy = dx / length, dy / length
    px, py = -uy, ux
    e.poly([(x1 + px * w, y1 + py * w), (x1 - px * w, y1 - py * w), (x2, y2)], hue)
    e.poly([(x1 + px * w, y1 + py * w), (x1 + px * w * 0.5, y1 + py * w * 0.5), (x2, y2)], light(hue, 0.45))
    e.poly([(x1 - px * w, y1 - py * w), (x1 - px * w * 0.5, y1 - py * w * 0.5), (x2, y2)], dark(hue, 0.30))


def sparkle(e, cx, cy, r, c):
    p = [(cx, cy - r), (cx + r * 0.20, cy - r * 0.20), (cx + r, cy), (cx + r * 0.20, cy + r * 0.20),
         (cx, cy + r), (cx - r * 0.20, cy + r * 0.20), (cx - r, cy), (cx - r * 0.20, cy - r * 0.20)]
    e.poly(p, c)


def mote(e, cx, cy, r, c, a=255):
    e.ell(cx, cy, r, r, c, a)


def flame(e, cx, cy, h, w, hue):
    pts = [(cx, cy - h * 0.55), (cx + w * 0.20, cy - h * 0.22), (cx + w * 0.44, cy + h * 0.04),
           (cx + w * 0.36, cy + h * 0.30), (cx + w * 0.13, cy + h * 0.46), (cx - w * 0.13, cy + h * 0.46),
           (cx - w * 0.38, cy + h * 0.27), (cx - w * 0.30, cy + h * 0.01), (cx - w * 0.08, cy - h * 0.20)]
    e.poly(pts, hue)
    e.poly(scale_pts(pts, cx, cy, 0.64, 0, h * 0.10), light(hue, 0.40))
    e.poly(scale_pts(pts, cx, cy, 0.34, w * 0.03, h * 0.20), light(hue, 0.80))


def bolt(e, cx, cy, h, w, hue):
    pts = [(cx + w * 0.06, cy - h * 0.55), (cx + w * 0.44, cy - h * 0.55), (cx + w * 0.12, cy - h * 0.12),
           (cx + w * 0.44, cy - h * 0.12), (cx - w * 0.12, cy + h * 0.55), (cx + w * 0.02, cy + h * 0.02),
           (cx - w * 0.42, cy + h * 0.02), (cx - w * 0.10, cy - h * 0.34)]
    e.poly(pts, hue)
    e.poly(scale_pts(pts, cx, cy, 0.52, w * 0.02, 0), light(hue, 0.62))


def heart_pts(cx, cy, s):
    out = []
    for i in range(90):
        t = 2 * math.pi * i / 90
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        out.append((cx + x * s, cy - (y + 3.25) * s))
    return out


def heart(e, cx, cy, half_width, hue):
    e.poly(heart_pts(cx, cy, half_width / 16.0), hue)


def feather(e, cx, cy, h, w, hue):
    pts = [(cx, cy - h * 0.50), (cx + w * 0.50, cy - h * 0.12), (cx + w * 0.30, cy + h * 0.30),
           (cx, cy + h * 0.50), (cx - w * 0.30, cy + h * 0.30), (cx - w * 0.50, cy - h * 0.12)]
    e.poly(pts, hue)
    e.line([(cx, cy - h * 0.44), (cx, cy + h * 0.46)], dark(hue, 0.38), h * 0.022)
    for i in range(4):
        y = cy - h * 0.22 + i * h * 0.17
        e.line([(cx, y), (cx + w * 0.30, y - h * 0.09)], dark(hue, 0.22), h * 0.016)
        e.line([(cx, y), (cx - w * 0.30, y - h * 0.09)], dark(hue, 0.22), h * 0.016)


def shield_shape(e, cx, cy, w, h, hue):
    pts = [(cx - w / 2, cy - h * 0.42), (cx + w / 2, cy - h * 0.42), (cx + w / 2, cy + h * 0.02),
           (cx + w * 0.32, cy + h * 0.30), (cx, cy + h * 0.52), (cx - w * 0.32, cy + h * 0.30),
           (cx - w / 2, cy + h * 0.02)]
    e.poly(pts, hue)
    e.poly(scale_pts(pts, cx, cy, 0.74), light(hue, 0.26))
    e.line([(cx, cy - h * 0.36), (cx, cy + h * 0.42)], dark(hue, 0.30), w * 0.045)


def cross_shape(e, cx, cy, w, h, t, hue):
    pts = [(cx - t, cy - h / 2), (cx + t, cy - h / 2), (cx + t, cy - t), (cx + w / 2, cy - t),
           (cx + w / 2, cy + t), (cx + t, cy + t), (cx + t, cy + h / 2), (cx - t, cy + h / 2),
           (cx - t, cy + t), (cx - w / 2, cy + t), (cx - w / 2, cy - t), (cx - t, cy - t)]
    e.poly(pts, hue)
    e.poly(scale_pts(pts, cx, cy, 0.58), light(hue, 0.45))


def hourglass(e, cx, cy, w, h, hue):
    top, bot = cy - h / 2, cy + h / 2
    e.poly([(cx - w / 2, top), (cx + w / 2, top), (cx, cy)], hue)
    e.poly([(cx - w / 2, bot), (cx + w / 2, bot), (cx, cy)], hue)
    e.poly([(cx - w / 2, top), (cx, top), (cx, cy)], light(hue, 0.28))
    e.poly([(cx - w / 2, bot), (cx, bot), (cx, cy)], light(hue, 0.14))
    e.rrect(cx, top, w * 1.14, h * 0.055, 10, dark(hue, 0.25))
    e.rrect(cx, bot, w * 1.14, h * 0.055, 10, dark(hue, 0.25))


def skull(e, cx, cy, size, hue):
    e.ell(cx, cy - size * 0.10, size * 0.42, size * 0.38, hue)
    e.rrect(cx, cy + size * 0.30, size * 0.44, size * 0.30, size * 0.08, hue)
    for sx in (-1, 1):
        e.ell(cx + sx * size * 0.17, cy - size * 0.04, size * 0.11, size * 0.12, dark(hue, 0.78))
    e.poly([(cx, cy + size * 0.08), (cx - size * 0.06, cy + size * 0.20), (cx + size * 0.06, cy + size * 0.20)],
           dark(hue, 0.78))
    for i in range(3):
        x = cx - size * 0.10 + i * size * 0.10
        e.line([(x, cy + size * 0.33), (x, cy + size * 0.44)], dark(hue, 0.55), size * 0.03)


def droplet(e, cx, cy, h, w, hue):
    pts = [(cx, cy - h * 0.50), (cx + w * 0.40, cy - h * 0.02), (cx + w * 0.36, cy + h * 0.20),
           (cx + w * 0.14, cy + h * 0.36), (cx - w * 0.14, cy + h * 0.36), (cx - w * 0.36, cy + h * 0.20),
           (cx - w * 0.40, cy - h * 0.02)]
    e.poly(pts, hue)
    e.poly(scale_pts(pts, cx, cy, 0.52, -w * 0.07, h * 0.06), light(hue, 0.48))


def sun(e, cx, cy, r, hue, rays=8):
    for i in range(rays):
        a = 2 * math.pi * i / rays - math.pi / 2
        e.line([(cx + math.cos(a) * r * 1.28, cy + math.sin(a) * r * 1.28),
                (cx + math.cos(a) * r * 1.95, cy + math.sin(a) * r * 1.95)], hue, r * 0.24)
    e.ell(cx, cy, r, r, hue)
    e.ell(cx, cy, r * 0.60, r * 0.60, light(hue, 0.50))


def snowflake(e, cx, cy, r, hue):
    for i in range(6):
        a = math.pi * i / 3 - math.pi / 2
        dx, dy = math.cos(a), math.sin(a)
        e.line([(cx, cy), (cx + dx * r, cy + dy * r)], hue, r * 0.15)
        for k in (0.55, 0.80):
            bx, by = cx + dx * r * k, cy + dy * r * k
            for sgn in (-1, 1):
                a2 = a + sgn * math.pi / 3
                e.line([(bx, by), (bx + math.cos(a2) * r * 0.24, by + math.sin(a2) * r * 0.24)], hue, r * 0.10)
    e.ell(cx, cy, r * 0.12, r * 0.12, light(hue, 0.60))


def flask(e, cx, cy, h, w, hue):
    neck = w * 0.32
    pts = [(cx - neck / 2, cy - h * 0.50), (cx + neck / 2, cy - h * 0.50), (cx + neck / 2, cy - h * 0.16),
           (cx + w / 2, cy + h * 0.30), (cx + w * 0.36, cy + h * 0.46), (cx - w * 0.36, cy + h * 0.46),
           (cx - w / 2, cy + h * 0.30), (cx - neck / 2, cy - h * 0.16)]
    e.poly(pts, hue)
    e.poly([(cx - w * 0.38, cy + h * 0.12), (cx + w * 0.38, cy + h * 0.12),
            (cx + w * 0.34, cy + h * 0.42), (cx - w * 0.34, cy + h * 0.42)], light(hue, 0.34))
    e.rrect(cx, cy - h * 0.52, neck * 1.6, h * 0.09, 10, dark(hue, 0.30))


def scythe(e, cx, cy, r, hue):
    e.line([(cx + r * 0.60, cy - r * 0.60), (cx - r * 0.50, cy + r * 0.70)], (108, 84, 62), r * 0.10)
    e.arc(cx - r * 0.10, cy + r * 0.05, r * 0.86, r * 0.86, 205, 350, r * 0.16, hue)
    e.arc(cx - r * 0.10, cy + r * 0.05, r * 0.78, r * 0.78, 205, 350, r * 0.05, light(hue, 0.55))


def fist(e, cx, cy, size, hue):
    e.rrect(cx, cy + size * 0.12, size * 0.80, size * 0.60, size * 0.16, hue)
    e.rrect(cx - size * 0.36, cy + size * 0.04, size * 0.22, size * 0.36, size * 0.10, dark(hue, 0.22))
    for i in range(4):
        x = cx - size * 0.285 + i * size * 0.19
        e.rrect(x, cy - size * 0.22, size * 0.17, size * 0.24, size * 0.07, light(hue, 0.18))
    e.line([(cx - size * 0.28, cy + size * 0.16), (cx + size * 0.28, cy + size * 0.16)], dark(hue, 0.20), size * 0.03)


def boot(e, cx, cy, size, hue):
    pts = [(cx - size * 0.34, cy - size * 0.46), (cx + size * 0.06, cy - size * 0.46),
           (cx + size * 0.06, cy + size * 0.06), (cx + size * 0.22, cy + size * 0.16),
           (cx + size * 0.52, cy + size * 0.26), (cx + size * 0.50, cy + size * 0.44),
           (cx - size * 0.34, cy + size * 0.44)]
    e.poly(pts, hue)
    e.poly([(cx - size * 0.34, cy - size * 0.46), (cx + size * 0.06, cy - size * 0.46),
            (cx + size * 0.06, cy - size * 0.20), (cx - size * 0.34, cy - size * 0.20)], light(hue, 0.22))
    e.poly([(cx + size * 0.10, cy + size * 0.24), (cx + size * 0.52, cy + size * 0.28),
            (cx + size * 0.50, cy + size * 0.44), (cx + size * 0.10, cy + size * 0.42)], dark(hue, 0.28))
    for i in range(3):
        y = cy - size * 0.10 + i * size * 0.10
        e.line([(cx - size * 0.26, y), (cx + size * 0.02, y + size * 0.02)], dark(hue, 0.30), size * 0.022)


def dice(e, cx, cy, size, hue):
    e.rrect(cx, cy, size, size, size * 0.20, dark(hue, 0.30))
    e.rrect(cx, cy, size * 0.86, size * 0.86, size * 0.16, hue)
    for dx, dy in ((0, 0), (-0.25, -0.25), (0.25, 0.25)):
        e.ell(cx + size * dx, cy + size * dy, size * 0.085, size * 0.085, dark(hue, 0.72))


def outward_arrow(e, cx, cy, ang, r, hue):
    dx, dy = math.cos(ang), math.sin(ang)
    px, py = -dy, dx
    tip = (cx + dx * r, cy + dy * r)
    base = (cx + dx * r * 0.44, cy + dy * r * 0.44)
    e.line([(cx + dx * r * 0.18, cy + dy * r * 0.18), base], hue, r * 0.13)
    e.poly([tip, (base[0] + px * r * 0.17, base[1] + py * r * 0.17),
            (base[0] - px * r * 0.17, base[1] - py * r * 0.17)], hue)


def rune_ring(e, cx, cy, rx, ry, w, hue):
    e.ell(cx, cy, rx, ry, hue)
    e.hole_ell(cx, cy, rx - w, ry - w)
    for i in range(8):
        a = 2 * math.pi * i / 8
        e.ell(cx + math.cos(a) * (rx - w * 0.5), cy + math.sin(a) * (ry - w * 0.5), 9, 9, light(hue, 0.45))


def spiral(e, cx, cy, r, turns, hue, w):
    pts = []
    n = 130
    for i in range(n):
        t = i / (n - 1)
        a = t * 2 * math.pi * turns - math.pi / 2
        rad = r * (0.14 + 0.86 * t)
        pts.append((cx + math.cos(a) * rad, cy + math.sin(a) * rad))
    e.line(pts, hue, w)


def star(e, cx, cy, ro, ri, n, hue):
    pts = []
    for i in range(2 * n):
        r = ro if i % 2 == 0 else ri
        a = -math.pi / 2 + math.pi * i / n
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    e.poly(pts, hue)
    e.poly(scale_pts(pts, cx, cy, 0.48), light(hue, 0.52))


def chevron_right(e, cx, cy, w, h, hue, stroke):
    e.line([(cx - w / 2, cy - h / 2), (cx + w / 2, cy), (cx - w / 2, cy + h / 2)], hue, stroke)


def note(e, cx, cy, size, hue):
    e.ell(cx - size * 0.16, cy + size * 0.26, size * 0.21, size * 0.15, hue)
    e.line([(cx + size * 0.02, cy + size * 0.24), (cx + size * 0.02, cy - size * 0.42)], hue, size * 0.09)
    e.line([(cx + size * 0.02, cy - size * 0.42), (cx + size * 0.30, cy - size * 0.28)], hue, size * 0.09)


def rays(e, cx, cy, r0, r1, n, hue, w, a0=-math.pi / 2, spread=2 * math.pi):
    for i in range(n):
        a = a0 + spread * i / n
        e.line([(cx + math.cos(a) * r0, cy + math.sin(a) * r0),
                (cx + math.cos(a) * r1, cy + math.sin(a) * r1)], hue, w)


def chalice(e, cx, cy, size, hue):
    e.poly([(cx - size * 0.34, cy - size * 0.30), (cx + size * 0.34, cy - size * 0.30),
            (cx + size * 0.22, cy + size * 0.10), (cx - size * 0.22, cy + size * 0.10)], hue)
    e.poly([(cx - size * 0.26, cy - size * 0.24), (cx + size * 0.26, cy - size * 0.24),
            (cx + size * 0.17, cy + size * 0.03), (cx - size * 0.17, cy + size * 0.03)], light(hue, 0.55))
    e.rrect(cx, cy + size * 0.18, size * 0.10, size * 0.26, 4, dark(hue, 0.20))
    e.rrect(cx, cy + size * 0.34, size * 0.44, size * 0.10, 8, dark(hue, 0.20))


def mace_head(e, cx, cy, r, hue):
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        e.poly(rot_rect(cx + math.cos(a) * r * 0.72, cy + math.sin(a) * r * 0.72,
                        r * 0.60, r * 0.40, a), dark(hue, 0.24))
    gem(e, cx, cy, r * 0.94, hue, sides=8)
    e.poly([(cx, cy - r * 1.55), (cx - r * 0.15, cy - r * 0.80), (cx + r * 0.15, cy - r * 0.80)], light(hue, 0.30))


# ---------------------------------------------------------------- abilities
def a_arcane_bolt(e, h):
    # three tapered speed streaks ending just short of the bolt
    for x1, y1, x2, y2, w in ((180, 820, 400, 640, 38), (280, 846, 470, 676, 28), (110, 700, 330, 540, 24)):
        dx, dy = x2 - x1, y2 - y1
        length = math.hypot(dx, dy)
        ux, uy = dx / length, dy / length
        px, py = -uy, ux
        e.poly([(x1 + px * w, y1 + py * w), (x1 - px * w, y1 - py * w), (x2, y2)], light(h, 0.30))
    gem(e, 618, 430, 152, h, sides=4)
    sparkle(e, 792, 278, 64, light(CYAN, 0.35))
    sparkle(e, 736, 570, 28, light(CYAN, 0.30))


def a_arcane_blast(e, h):
    for r, inner, c in ((340, 292, dark(h, 0.15)), (262, 216, light(h, 0.18)), (186, 146, light(h, 0.42))):
        e.ell(512, 512, r, r, c)
        e.hole_ell(512, 512, inner, inner)
    gem(e, 512, 512, 108, light(h, 0.10))
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        sparkle(e, 512 + math.cos(a) * 400, 512 + math.sin(a) * 400, 30, light(CYAN, 0.3))


def a_mana_lance(e, h):
    x1, y1, x2, y2 = 300, 780, 764, 268
    dx, dy = x2 - x1, y2 - y1
    length = math.hypot(dx, dy)
    ux, uy = dx / length, dy / length
    px, py = -uy, ux
    e.poly([(x1 + px * 88, y1 + py * 88), (x1 - px * 88, y1 - py * 88), (x2, y2)], h)
    e.poly([(x1 + px * 88, y1 + py * 88), (x1 + px * 34, y1 + py * 34), (x2, y2)], light(h, 0.52))
    e.poly([(x1 - px * 88, y1 - py * 88), (x1 - px * 44, y1 - py * 44), (x2, y2)], dark(h, 0.32))
    # grip band near the butt
    e.poly(rot_rect(x1 + ux * 46, y1 + uy * 46, 190, 34, math.atan2(dy, dx) + math.pi / 2), dark(h, 0.45))
    sparkle(e, 800, 232, 54, light(CYAN, 0.40))
    for x, y in ((236, 690), (286, 758)):
        e.line([(x, y), (x + 84, y - 84)], light(h, 0.28), 15, 160)


def a_gravity_well(e, h):
    gem(e, 512, 512, 118, dark(h, 0.35))
    for i in range(6):
        a = 2 * math.pi * i / 6 - math.pi / 2
        tx, ty = 512 + math.cos(a) * 236, 512 + math.sin(a) * 236
        bx, by = 512 + math.cos(a) * 336, 512 + math.sin(a) * 336
        px, py = -math.sin(a), math.cos(a)
        e.poly([(tx, ty), (bx + px * 26, by + py * 26), (bx - px * 26, by - py * 26)], light(h, 0.42))
    for r in (372, 430):
        e.arc(512, 512, r, r, 25, 155, 12, light(h, 0.28), 150)
        e.arc(512, 512, r, r, 205, 335, 12, light(h, 0.28), 150)


def a_blink(e, h):
    # the ghost: a diamond drawn as four dashes
    pts = ring_pts(352, 604, 152, 152, 4)
    for i in range(4):
        p0, p1 = pts[i], pts[(i + 1) % 4]
        e.line([p0, ((p0[0] + p1[0]) / 2, (p0[1] + p1[1]) / 2)], light(h, 0.32), 21, 185)
    for t in (0.0, 0.30, 0.60):
        x, y = 528 + t * 96, 556 - t * 34
        e.line([(x, y), (x + 34, y - 12)], light(CYAN, 0.40), 14, 185)
    gem(e, 704, 470, 152, h, sides=4)
    sparkle(e, 796, 336, 56, light(CYAN, 0.45))
    for x, y in ((842, 540), (630, 706)):
        mote(e, x, y, 9, light(CYAN, 0.30), 165)


def a_ward(e, h):
    e.arc(512, 596, 306, 306, 196, 344, 15, light(CYAN, 0.28), 170)
    shield_shape(e, 512, 546, 452, 512, h)
    gem(e, 512, 520, 84, light(h, 0.16), sides=6)


def a_sigil(e, h):
    e.ell(512, 572, 306, 128, light(h, 0.10), 90)
    rune_ring(e, 512, 566, 296, 120, 24, h)
    e.line([(512, 486), (430, 626), (594, 626), (512, 486)], light(h, 0.24), 13)
    e.line([(512, 566), (512, 636)], light(h, 0.24), 10)
    for i, x in enumerate((392, 512, 632)):
        sparkle(e, x, 372 - (i % 2) * 26, 26, light(CYAN, 0.35))


def a_arcane_orbit(e, h):
    e.ell(512, 512, 330, 142, h)
    e.hole_ell(512, 512, 298, 112)
    gem(e, 512, 512, 104, h)
    for a in (0.55, 3.55):
        gem(e, 512 + math.cos(a) * 300, 512 + math.sin(a) * 128, 42, light(h, 0.25), sides=6)
    mote(e, 300, 372, 10, light(CYAN, 0.3), 170)


def a_time_warp(e, h):
    e.arc(512, 512, 334, 334, 202, 338, 14, light(h, 0.30), 150)
    e.arc(512, 512, 334, 334, 22, 158, 14, light(h, 0.30), 150)
    hourglass(e, 512, 512, 208, 408, h)
    for a in (-0.9, -2.3, 2.6):
        mote(e, 512 + math.cos(a) * 300, 512 + math.sin(a) * 290, 11, light(CYAN, 0.30), 180)


def tapered(e, p0, p1, w0, w1, color):
    dx, dy = p1[0] - p0[0], p1[1] - p0[1]
    length = math.hypot(dx, dy)
    ux, uy = dx / length, dy / length
    px, py = -uy, ux
    e.poly([(p0[0] + px * w0, p0[1] + py * w0), (p0[0] - px * w0, p0[1] - py * w0),
            (p1[0] - px * w1, p1[1] - py * w1), (p1[0] + px * w1, p1[1] + py * w1)], color)


def a_meteor(e, h):
    tapered(e, (268, 300), (648, 604), 74, 26, dark(FIRE, 0.18))
    tapered(e, (324, 356), (668, 620), 52, 20, FIRE)
    tapered(e, (386, 414), (680, 628), 26, 10, light(FIRE, 0.55))
    rock = [(600, 548), (686, 486), (778, 540), (812, 646), (746, 736), (628, 744), (552, 660)]
    e.poly(rock, (84, 70, 68))
    e.poly(scale_pts(rock, 684, 622, 0.60, -10, -8), (124, 102, 96))
    for seg in ([(586, 620), (656, 646), (712, 618)], [(712, 618), (728, 706)], [(708, 560), (742, 620)]):
        e.line(seg, (255, 154, 66), 13)
    for x, y in ((330, 250), (250, 342), (430, 250)):
        mote(e, x, y, 10, (255, 196, 110), 190)


# ---------------------------------------------------------------- cleric
def c_mace(e, h):
    e.line([(344, 782), (616, 408)], (112, 86, 62), 36)
    e.rrect(330, 800, 54, 54, 14, (176, 136, 78))
    e.rrect(596, 430, 58, 40, 10, (176, 136, 78))
    mace_head(e, 668, 348, 104, h)
    sparkle(e, 806, 236, 34, light(CREAM, 0.4))


def c_mend(e, h):
    cross_shape(e, 512, 512, 300, 470, 88, h)
    sparkle(e, 748, 300, 46, light(CREAM, 0.45))
    sparkle(e, 300, 720, 34, light(CREAM, 0.4))
    mote(e, 512, 512, 10, light(CREAM, 0.6), 170)


def c_zeal(e, h):
    flame(e, 512, 512, 580, 380, h)
    heart(e, 512, 626, 142, light(CREAM, 0.08))
    sparkle(e, 772, 306, 34, light(CREAM, 0.40))


def c_swiftness(e, h):
    for i, x in enumerate((286, 342, 398)):
        chevron_right(e, x, 560, 92, 180, light(CREAM, 0.30) if i == 0 else light(CREAM, 0.15), 16)
    boot(e, 612, 548, 440, h)
    for i in range(3):
        blade(e, 640, 470 + i * 54, 800, 400 + i * 62, 15, light(CREAM, 0.20))


def c_warding_light(e, h):
    rays(e, 512, 540, 300, 430, 10, light(h, 0.42), 16)
    shield_shape(e, 512, 540, 450, 510, h)
    gem(e, 512, 512, 78, light(CREAM, 0.25), sides=6)


def c_hymn(e, h):
    e.arc(512, 512, 306, 306, 196, 340, 17, light(h, 0.42), 170)
    e.arc(512, 512, 306, 306, 22, 132, 17, light(h, 0.42), 170)
    note(e, 512, 520, 400, h)
    sparkle(e, 300, 340, 34, light(CREAM, 0.4))


def c_sanctuary(e, h):
    rays(e, 512, 620, 340, 452, 7, light(h, 0.40), 14, a0=-math.pi * 0.92, spread=math.pi * 0.84)
    e.ell(512, 700, 300, 74, h)
    e.hole_ell(512, 700, 262, 48)
    e.arc(512, 656, 322, 292, 186, 354, 34, h)
    e.arc(512, 656, 276, 250, 192, 348, 11, light(h, 0.38), 150)
    e.rrect(512, 690, 250, 40, 10, dark(h, 0.20))
    cross_shape(e, 512, 566, 158, 258, 48, light(CREAM, 0.12))
    for x in (318, 706):
        mote(e, x, 672, 10, light(CREAM, 0.40), 180)


def c_consecration(e, h):
    rune_ring(e, 512, 646, 300, 110, 22, h)
    rays(e, 512, 452, 150, 250, 10, light(h, 0.48), 12)
    cross_shape(e, 512, 452, 224, 340, 64, light(h, 0.25))
    sparkle(e, 512, 256, 34, light(CREAM, 0.45))


def c_absolution(e, h):
    rays(e, 512, 392, 96, 232, 9, light(h, 0.50), 13)
    chalice(e, 512, 520, 420, h)
    sparkle(e, 512, 560, 34, light(CREAM, 0.55))
    for x, y in ((300, 420), (724, 440)):
        mote(e, x, y, 10, light(CREAM, 0.35), 180)


def c_rally(e, h):
    rune_ring(e, 512, 701, 266, 90, 28, h)
    e.poly([(512, 244), (706, 475), (627, 475), (627, 618), (397, 618),
            (397, 475), (318, 475)], h)
    cross_shape(e, 512, 472, 125, 152, 40, light(CREAM, 0.29))
    sparkle(e, 742, 317, 36, light(CREAM, 0.45))
    sparkle(e, 292, 544, 27, light(CREAM, 0.38))


# ---------------------------------------------------------------- stats
def s_damage(e, h):
    e.arc(512, 512, 306, 306, 205, 335, 16, light(h, 0.30), 150)
    blade(e, 356, 716, 690, 318, 42, STEEL)
    blade(e, 668, 716, 334, 318, 42, STEEL)
    for x, y, ang in ((356, 716, -math.pi / 4), (668, 716, math.pi / 4)):
        e.poly(rot_rect(x, y, 118, 34, ang), dark(h, 0.30))
        e.rrect(x + math.cos(ang) * 44, y + math.sin(ang) * 44, 34, 34, 8, dark(CREAM, 0.45))


def s_cast_speed(e, h):
    spiral(e, 512, 512, 300, 1.9, h, 24)
    for i in range(8):
        a = 2 * math.pi * i / 8
        e.line([(512 + math.cos(a) * 356, 512 + math.sin(a) * 356),
                (512 + math.cos(a) * 392, 512 + math.sin(a) * 392)], light(h, 0.25), 10, 170)
    gem(e, 512, 512, 66, light(h, 0.15))


def s_critical_damage(e, h):
    star(e, 512, 512, 344, 172, 8, h)
    blade(e, 360, 676, 706, 322, 38, light(CREAM, 0.20))
    e.poly(rot_rect(392, 640, 116, 48, -math.pi / 4), dark(h, 0.40))


def s_critical_chance(e, h):
    dice(e, 512, 528, 372, h)
    sparkle(e, 742, 330, 62, light(CREAM, 0.35))
    mote(e, 288, 700, 12, light(h, 0.3), 170)


def s_max_hp(e, h):
    heart(e, 512, 506, 286, h)
    e.rrect(690, 668, 132, 46, 15, light(CREAM, 0.28))
    e.rrect(690, 668, 46, 132, 15, light(CREAM, 0.28))


def s_move_speed(e, h):
    for i, x in enumerate((346, 486, 626)):
        chevron_right(e, x, 548, 156, 300, light(h, 0.42) if i < 2 else h, 38)


# ---------------------------------------------------------------- aspects
def p_strength(e, h):
    fist(e, 512, 528, 430, h)


def p_speed(e, h):
    feather(e, 512, 512, 540, 300, h)
    for i, x in enumerate((286, 250)):
        e.line([(x, 700 - i * 60), (x + 120, 640 - i * 60)], light(CYAN, 0.35), 14, 170)


def p_reach(e, h):
    for i in range(4):
        outward_arrow(e, 512, 512, math.pi / 4 + i * math.pi / 2, 300, h)
    gem(e, 512, 512, 78, light(h, 0.20))


def p_multicast(e, h):
    e.arc(512, 560, 250, 250, 200, 340, 14, light(h, 0.35), 160)
    for x, y in ((386, 626), (512, 452), (638, 626)):
        gem(e, x, y, 92, h, sides=6)
    sparkle(e, 512, 322, 28, light(CYAN, 0.35))


def p_shield(e, h):
    shield_shape(e, 512, 528, 452, 512, h)
    e.poly(ring_pts(512, 500, 104, 104, 6), light(h, 0.32))
    e.poly(ring_pts(512, 500, 58, 58, 6), h)


def p_duration(e, h):
    hourglass(e, 512, 512, 224, 430, h)
    for x in (330, 694):
        e.line([(x, 330), (x, 694)], light(CYAN, 0.25), 10, 150)


def p_reduction(e, h):
    shield_shape(e, 512, 520, 440, 500, h)
    e.rrect(512, 500, 190, 40, 12, light(CREAM, 0.30))


# ---------------------------------------------------------------- elements
def u_fire(e, h):
    flame(e, 512, 540, 560, 360, h)
    sparkle(e, 720, 320, 36, light(h, 0.35))


def u_water(e, h):
    droplet(e, 512, 500, 440, 340, h)
    for i, y in enumerate((700, 760)):
        pts = [(300 + t * 400, y + math.sin(t * math.pi * 2) * 16) for t in (i / 12 for i in range(13))]
        e.line(pts, light(h, 0.45), 14, 170)


def u_lightning(e, h):
    bolt(e, 512, 512, 600, 420, h)
    sparkle(e, 720, 300, 32, light(h, 0.4))


def u_poison(e, h):
    skull(e, 512, 500, 420, h)
    for x, y in ((330, 690), (700, 660)):
        droplet(e, x, y, 130, 96, light(h, 0.30))


def u_acid(e, h):
    flask(e, 512, 520, 500, 400, h)
    for x in (512, 512):
        e.ell(x, 730, 15, 22, light(h, 0.45), 200)
    e.ell(470, 700, 10, 14, light(h, 0.4), 180)


def u_ice(e, h):
    snowflake(e, 512, 512, 380, h)


def u_light(e, h):
    e.ell(512, 512, 286, 286, light(h, 0.18), 60)
    sun(e, 512, 512, 170, h, rays=10)


def ribbon(pts, widths):
    left, right = [], []
    n = len(pts)
    for i, (p, w) in enumerate(zip(pts, widths)):
        if i == 0:
            dx, dy = pts[1][0] - pts[0][0], pts[1][1] - pts[0][1]
        elif i == n - 1:
            dx, dy = pts[-1][0] - pts[-2][0], pts[-1][1] - pts[-2][1]
        else:
            dx, dy = pts[i + 1][0] - pts[i - 1][0], pts[i + 1][1] - pts[i - 1][1]
        length = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / length, dx / length
        left.append((p[0] + nx * w, p[1] + ny * w))
        right.append((p[0] - nx * w, p[1] - ny * w))
    return left + right[::-1]


def u_death(e, h):
    # a long thin blade sweeps sideways from the top of the shaft, tip curling down
    path = [(512, 152), (330, 186), (208, 296), (168, 424)]
    widths = [38, 31, 19, 4]
    e.poly(ribbon(path, widths), h)
    e.poly(ribbon([(x - 8, y - 12) for x, y in path], [w * 0.42 for w in widths]), light(h, 0.34))
    e.line([(552, 942), (512, 168)], (108, 84, 62), 28)
    e.rrect(496, 194, 84, 20, 5, (176, 136, 78))
    for x, y in ((442, 702), (472, 798), (620, 632)):
        e.ell(x, y, 19, 19, light(h, 0.30), 90)
        e.line([(x, y + 22), (x + 12, y + 88)], light(h, 0.30), 8, 70)


# ---------------------------------------------------------------- registry
ICONS = [
    # abilities
    ("abilities", "arcane_bolt", WIZ, a_arcane_bolt),
    ("abilities", "arcane_blast", WIZ, a_arcane_blast),
    ("abilities", "mana_lance", WIZ, a_mana_lance),
    ("abilities", "gravity_well", WIZ, a_gravity_well),
    ("abilities", "blink", CYAN, a_blink),
    ("abilities", "ward", WIZ, a_ward),
    ("abilities", "sigil", WIZ, a_sigil),
    ("abilities", "arcane_orbit", WIZ, a_arcane_orbit),
    ("abilities", "time_warp", CYAN, a_time_warp),
    ("abilities", "meteor", FIRE, a_meteor),
    ("abilities", "mace", CLER, c_mace),
    ("abilities", "mend", CLER, c_mend),
    ("abilities", "zeal", (255, 146, 84), c_zeal),
    ("abilities", "swiftness", CYAN, c_swiftness),
    ("abilities", "warding_light", CLER, c_warding_light),
    ("abilities", "hymn_of_renewal", CLER, c_hymn),
    ("abilities", "sanctuary", CLER, c_sanctuary),
    ("abilities", "consecration", CLER, c_consecration),
    ("abilities", "absolution", CLER, c_absolution),
    ("abilities", "rally", CLER, c_rally),
    # stats
    ("upgrades", "damage", STAT, s_damage),
    ("upgrades", "cast_speed", STAT, s_cast_speed),
    ("upgrades", "critical_damage", STAT, s_critical_damage),
    ("upgrades", "critical_chance", STAT, s_critical_chance),
    ("upgrades", "max_hp", STAT, s_max_hp),
    ("upgrades", "move_speed", STAT, s_move_speed),
    # aspects
    ("upgrades", "strength", ASP, p_strength),
    ("upgrades", "speed", ASP, p_speed),
    ("upgrades", "reach", ASP, p_reach),
    ("upgrades", "multicast", ASP, p_multicast),
    ("upgrades", "shield", ASP, p_shield),
    ("upgrades", "duration", ASP, p_duration),
    ("upgrades", "reduction", ASP, p_reduction),
    # imbue elements
    ("upgrades", "fire", FIRE, u_fire),
    ("upgrades", "water", WATER, u_water),
    ("upgrades", "lightning", LIGHTNING, u_lightning),
    ("upgrades", "poison", POISON, u_poison),
    ("upgrades", "acid", ACID, u_acid),
    ("upgrades", "ice", ICE, u_ice),
    ("upgrades", "light", LIGHT, u_light),
    ("upgrades", "death", DEATH, u_death),
]


# ---------------------------------------------------------------- composition
def render_badge(hue):
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle([MARGIN, MARGIN, S - MARGIN, S - MARGIN],
                                           radius=RADIUS, fill=255)
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    img.paste(vgrad(S, BADGE_TOP, BADGE_BOT), (0, 0), mask)
    d = ImageDraw.Draw(img)
    rim = mix(hue, BADGE_RIM, 0.35)
    d.rounded_rectangle([MARGIN, MARGIN, S - MARGIN, S - MARGIN], radius=RADIUS,
                        outline=rgba(rim), width=9)
    d.rounded_rectangle([MARGIN + 20, MARGIN + 20, S - MARGIN - 20, S - MARGIN - 20],
                        radius=RADIUS - 20, outline=(255, 255, 255, 30), width=4)
    return img


def compose(emblem, hue, bare=False):
    """Emblem + ink outline + hue glow, optionally on a badge plate.

    `bare` leaves the plate off and zooms the art up into the space the plate
    used to occupy, because the UI draws its own backing where it needs one.
    """
    if bare:
        return _compose_bare(emblem, hue)
    badge = render_badge(hue).resize((FINAL, FINAL), Image.LANCZOS)
    art = emblem.img.resize((FINAL, FINAL), Image.LANCZOS)
    alpha = art.getchannel("A")

    edge = ImageChops.subtract(alpha.filter(ImageFilter.MaxFilter(7)), alpha)
    outline = Image.new("RGBA", (FINAL, FINAL), rgba(INK))
    outline.putalpha(edge)

    glow_alpha = alpha.filter(ImageFilter.GaussianBlur(9)).point(lambda v: int(v * 0.55))
    glow_alpha = ImageChops.multiply(glow_alpha, badge.getchannel("A"))
    glow = Image.new("RGBA", (FINAL, FINAL), rgba(light(hue, 0.25)))
    glow.putalpha(glow_alpha)

    out = Image.alpha_composite(badge, glow)
    out = Image.alpha_composite(out, outline)
    return Image.alpha_composite(out, art)


def _compose_bare(emblem, hue):
    # Any zoom above 1.0 starts eating the outermost sparks and rays, so the
    # art keeps its authored 6% margin and the UI scales it up instead.
    zoom = 1.0
    big = emblem.img.resize((int(S * zoom), int(S * zoom)), Image.LANCZOS)
    left = (big.width - S) // 2
    top = (big.height - S) // 2
    art = big.crop((left, top, left + S, top + S)).resize((FINAL, FINAL), Image.LANCZOS)
    alpha = art.getchannel("A")

    edge = ImageChops.subtract(alpha.filter(ImageFilter.MaxFilter(7)), alpha)
    outline = Image.new("RGBA", (FINAL, FINAL), rgba(INK))
    outline.putalpha(edge)

    glow_alpha = alpha.filter(ImageFilter.GaussianBlur(9)).point(lambda v: int(v * 0.55))
    glow = Image.new("RGBA", (FINAL, FINAL), rgba(light(hue, 0.25)))
    glow.putalpha(glow_alpha)

    out = Image.alpha_composite(glow, outline)
    return Image.alpha_composite(out, art)


def load_font(size):
    for path in ("C:/Windows/Fonts/segoeui.ttf", "C:/Windows/Fonts/arial.ttf"):
        try:
            return ImageFont.truetype(path, size)
        except OSError:
            continue
    return ImageFont.load_default()


def contact_sheet(rendered, out_path):
    cols, cell, pad, label_h = 6, FINAL, 18, 34
    rows = (len(rendered) + cols - 1) // cols
    width = cols * (cell + pad) + pad
    height = rows * (cell + pad + label_h) + pad
    sheet = Image.new("RGB", (width, height), (11, 20, 24))
    d = ImageDraw.Draw(sheet)
    font = load_font(17)
    for i, (ident, img) in enumerate(rendered):
        r, c = divmod(i, cols)
        x = pad + c * (cell + pad)
        y = pad + r * (cell + pad + label_h)
        sheet.paste(img, (x, y), img)
        d.text((x + cell / 2, y + cell + 14), ident, font=font, fill=(198, 220, 222), anchor="ma")
    sheet.save(out_path)
    return sheet


def preview_strip(rendered, out_path):
    """The same art at card size and slot size, on the real card background."""
    bg = (16, 29, 36)  # card_view bg, flattened
    pad = 16
    cell_w = 128
    cols = 6
    rows = (len(rendered) + cols - 1) // cols
    width = cols * (cell_w + pad) + pad
    height = rows * (150 + pad) + pad
    sheet = Image.new("RGB", (width, height), bg)
    d = ImageDraw.Draw(sheet)
    font = load_font(12)
    for i, (ident, img) in enumerate(rendered):
        r, c = divmod(i, cols)
        x = pad + c * (cell_w + pad)
        y = pad + r * (150 + pad)
        big = img.resize((72, 72), Image.LANCZOS)
        small = img.resize((28, 28), Image.LANCZOS)
        sheet.paste(big, (x + 4, y + 8), big)
        sheet.paste(small, (x + 88, y + 30), small)
        d.text((x + 4, y + 120), ident[:18], font=font, fill=(150, 176, 180))
    sheet.save(out_path)
    return sheet


def main():
    ap = argparse.ArgumentParser(description="Render the Horde Survival icon set.")
    ap.add_argument("--only", default="", help="substring filter on icon id")
    ap.add_argument("--out", default=os.path.join("game", "ui", "icons"))
    ap.add_argument("--no-sheet", action="store_true")
    ap.add_argument("--badge", action="store_true",
                    help="keep the rounded plate behind the emblem")
    args = ap.parse_args()

    chosen = [row for row in ICONS if args.only.lower() in row[1].lower()]
    if not chosen:
        raise SystemExit(f"no icon matches {args.only!r}")

    rendered = []
    for folder, ident, hue, fn in chosen:
        emblem = Emblem()
        fn(emblem, hue)
        img = compose(emblem, hue, bare=not args.badge)
        target_dir = os.path.join(args.out, folder)
        os.makedirs(target_dir, exist_ok=True)
        img.save(os.path.join(target_dir, f"{ident}.png"))
        rendered.append((ident, img))
        print(f"  {folder}/{ident}.png")

    if not args.no_sheet:
        os.makedirs(args.out, exist_ok=True)
        contact_sheet(rendered, os.path.join(args.out, "icon_sheet.png"))
        preview_strip(rendered, os.path.join(args.out, "icon_sizes.png"))
        print(f"\n{len(rendered)} icons -> {args.out}")
        print("sheet -> icon_sheet.png, sizes -> icon_sizes.png")


if __name__ == "__main__":
    main()
