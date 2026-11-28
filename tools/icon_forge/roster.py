"""The eighty roster spell icons.

The original nineteen were drawn one function at a time. Eighty is too many for
that, and drawing each one by hand would also make them drift apart, so every
roster icon is a *motif* plus a hue plus at most two numbers: a fan of three
knives and a fan of five knives are the same drawing with `count` changed.

    python tools/icon_forge/roster.py            # all eighty
    python tools/icon_forge/roster.py --only bow # a substring filter

The output lands next to the original set in game/ui/icons/abilities/ and the
shared contact sheet is rebuilt from every icon on disk.
"""

import argparse
import glob
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import forge  # noqa: E402
from forge import Emblem, dark, light, mix, qbez  # noqa: E402

S = forge.S
C = S / 2


def arc_pt(cx, cy, rx, ry, ang):
    return (cx + math.cos(ang) * rx, cy + math.sin(ang) * ry)

# Class hues, matching SpellRecipes.CLASS_TINTS so a spell's icon and its cast
# are the same colour.
KNIGHT = (169, 194, 230)
PALADIN = (255, 219, 128)
RANGER = (219, 255, 158)
ROGUE = (153, 158, 219)
ASSASSIN = (235, 61, 87)
SORC = (87, 224, 255)
WARLOCK = (255, 112, 41)
NECRO = (168, 97, 235)


# ---------------------------------------------------------------- new pieces
def arrow_head(e, x, y, size, hue, ang=0.0):
    """A solid head with a short shaft: the roster's most common mark."""
    ux, uy = math.cos(ang), math.sin(ang)
    px, py = -uy, ux
    tip = (x + ux * size, y + uy * size)
    back = (x - ux * size * 0.15, y - uy * size * 0.15)
    e.poly([tip, (back[0] + px * size * 0.42, back[1] + py * size * 0.42),
            (back[0] - px * size * 0.42, back[1] - py * size * 0.42)], hue)
    e.poly([tip, (back[0] + px * size * 0.42, back[1] + py * size * 0.42),
            (back[0] + px * size * 0.12, back[1] + py * size * 0.12)],
           light(hue, 0.40))
    e.line([(x - ux * size * 1.25, y - uy * size * 1.25),
            (x - ux * size * 0.10, y - uy * size * 0.10)],
           dark(hue, 0.25), size * 0.20)


def dagger(e, x, y, size, hue, ang=0.0):
    ux, uy = math.cos(ang), math.sin(ang)
    px, py = -uy, ux
    tip = (x + ux * size, y + uy * size)
    guard_a = (x - ux * size * 0.10 + px * size * 0.34, y - uy * size * 0.10 + py * size * 0.34)
    guard_b = (x - ux * size * 0.10 - px * size * 0.34, y - uy * size * 0.10 - py * size * 0.34)
    e.poly([tip, guard_a, guard_b], hue)
    e.poly([tip, guard_a, (x - ux * size * 0.05, y - uy * size * 0.05)], light(hue, 0.40))
    e.line([guard_a, guard_b], dark(hue, 0.35), size * 0.16)
    e.line([(x - ux * size * 0.12, y - uy * size * 0.12),
            (x - ux * size * 0.62, y - uy * size * 0.62)], dark(hue, 0.45), size * 0.20)


def hammer(e, x, y, size, hue):
    e.line([(x + size * 0.30, y + size * 0.95), (x - size * 0.05, y - size * 0.20)],
           dark(hue, 0.50), size * 0.20)
    e.rrect(x - size * 0.06, y - size * 0.36, size * 1.15, size * 0.52, size * 0.10, hue)
    e.rrect(x - size * 0.36, y - size * 0.34, size * 0.24, size * 0.48, size * 0.06,
            light(hue, 0.35))
    e.rrect(x + size * 0.26, y - size * 0.34, size * 0.20, size * 0.48, size * 0.06,
            dark(hue, 0.30))


def bow(e, x, y, r, hue):
    e.arc(x, y, r, r * 1.15, -68, 68, r * 0.16, hue)
    e.line([(x + r * 0.42, y - r * 1.06), (x + r * 0.42, y + r * 1.06)],
           light(hue, 0.45), r * 0.06)
    e.line([(x - r * 0.55, y), (x + r * 1.55, y)], light(hue, 0.62), r * 0.10)


def jaws(e, x, y, r, hue):
    """A toothed trap: a ring of teeth closing on the middle."""
    e.arc(x, y, r, r, 0, 360, r * 0.13, hue)
    for i in range(10):
        a = -math.pi / 2 + i * 2 * math.pi / 10
        px, py = x + math.cos(a) * r * 0.86, y + math.sin(a) * r * 0.86
        nx, ny = -math.sin(a), math.cos(a)
        e.poly([(px + nx * r * 0.11, py + ny * r * 0.11),
                (px - nx * r * 0.11, py - ny * r * 0.11),
                (x + math.cos(a) * r * 0.42, y + math.sin(a) * r * 0.42)],
               light(hue, 0.15))
    e.ell(x, y, r * 0.16, r * 0.16, dark(hue, 0.45), 200)


def net(e, x, y, r, hue):
    for i in range(-2, 3):
        e.line([(x + i * r * 0.34, y - r * 0.85), (x + i * r * 0.34, y + r * 0.85)],
               hue, r * 0.07)
        e.line([(x - r * 0.85, y + i * r * 0.34), (x + r * 0.85, y + i * r * 0.34)],
               hue, r * 0.07)
    e.arc(x, y, r * 0.92, r * 0.72, 0, 360, r * 0.10, light(hue, 0.25))


def smoke(e, x, y, r, hue):
    for i, (dx, dy, s) in enumerate([(-0.52, 0.20, 0.52), (0.0, -0.28, 0.66),
                                    (0.54, 0.18, 0.50), (0.02, 0.42, 0.44)]):
        e.ell(x + dx * r, y + dy * r, r * s, r * s, mix(hue, (30, 40, 50), 0.25 + 0.1 * i), 210)


def gate(e, x, y, r, hue):
    e.line(qbez((x - r * 0.85, y + r * 0.95), (x - r * 0.85, y - r * 0.55),
                (x, y - r * 0.95), 22), hue, r * 0.20)
    e.line(qbez((x + r * 0.85, y + r * 0.95), (x + r * 0.85, y - r * 0.55),
                (x, y - r * 0.95), 22), hue, r * 0.20)
    e.poly([(x - r * 0.62, y + r * 0.95), (x - r * 0.62, y - r * 0.30),
            (x, y - r * 0.62), (x + r * 0.62, y - r * 0.30),
            (x + r * 0.62, y + r * 0.95)], dark(hue, 0.62))


def bone(e, x, y, r, hue):
    e.line([(x - r * 0.55, y + r * 0.55), (x + r * 0.55, y - r * 0.55)],
           light(hue, 0.15), r * 0.24)
    for sx, sy in ((-0.62, 0.34), (-0.34, 0.62), (0.62, -0.34), (0.34, -0.62)):
        e.ell(x + sx * r, y + sy * r, r * 0.20, r * 0.20, light(hue, 0.25))


def claw(e, x, y, r, hue, n=3):
    for i in range(n):
        off = (i - (n - 1) / 2) * r * 0.62
        pts = qbez((x + off - r * 0.22, y + r * 0.85),
                   (x + off + r * 0.30, y - r * 0.10),
                   (x + off - r * 0.10, y - r * 0.88), 18)
        e.poly(pts + [(x + off + r * 0.16, y + r * 0.85)], light(hue, 0.12))


def eye(e, x, y, r, hue):
    e.poly(qbez((x - r, y), (x, y - r * 0.85), (x + r, y), 22)
           + qbez((x + r, y), (x, y + r * 0.85), (x - r, y), 22), hue)
    e.ell(x, y, r * 0.30, r * 0.30, dark(hue, 0.70))
    e.ell(x - r * 0.10, y - r * 0.12, r * 0.08, r * 0.08, light(hue, 0.70))


def banner(e, x, y, r, hue):
    e.line([(x - r * 0.45, y + r * 1.0), (x - r * 0.45, y - r * 0.95)],
           light(hue, 0.20), r * 0.16)
    e.poly([(x - r * 0.45, y - r * 0.90), (x + r * 0.72, y - r * 0.78),
            (x + r * 0.52, y - r * 0.44), (x + r * 0.72, y - r * 0.10),
            (x - r * 0.45, y - r * 0.22)], hue)
    e.poly([(x - r * 0.45, y - r * 0.90), (x + r * 0.30, y - r * 0.82),
            (x + r * 0.30, y - r * 0.30), (x - r * 0.45, y - r * 0.22)],
           light(hue, 0.28))


def book(e, x, y, r, hue):
    e.rrect(x, y, r * 1.30, r * 1.05, r * 0.10, dark(hue, 0.30))
    e.rrect(x - r * 0.16, y, r * 1.02, r * 0.98, r * 0.06, hue)
    e.line([(x - r * 0.16, y - r * 0.48), (x - r * 0.16, y + r * 0.48)],
           dark(hue, 0.55), r * 0.06)
    for i in range(3):
        yy = y - r * 0.28 + i * r * 0.24
        e.line([(x + r * 0.02, yy), (x + r * 0.34, yy)], light(hue, 0.45), r * 0.05)


def coin(e, x, y, r, hue):
    e.ell(x, y, r, r * 0.94, hue)
    e.ell(x, y, r * 0.72, r * 0.66, dark(hue, 0.35))
    e.line([(x - r * 0.24, y), (x + r * 0.24, y)], light(hue, 0.55), r * 0.12)


def roar(e, x, y, r, hue):
    e.ell(x - r * 0.62, y, r * 0.20, r * 0.20, hue)
    for i in range(3):
        rr = r * (0.42 + 0.30 * i)
        e.arc(x - r * 0.62, y, rr, rr, -54, 54, r * 0.10, light(hue, 0.05 + 0.10 * i))


def crescent(e, x, y, r, hue):
    e.ell(x, y, r, r, hue)
    e.hole_ell(x + r * 0.42, y - r * 0.12, r * 0.80, r * 0.80)


def lance(e, x, y, r, hue):
    e.poly([(x - r * 0.95, y + r * 0.55), (x + r * 0.95, y - r * 0.30),
            (x + r * 0.72, y + r * 0.02), (x - r * 0.68, y + r * 0.86)], hue)
    e.poly([(x - r * 0.95, y + r * 0.55), (x + r * 0.95, y - r * 0.30),
            (x + r * 0.86, y - r * 0.16), (x - r * 0.80, y + r * 0.68)],
           light(hue, 0.35))


def hand(e, x, y, r, hue):
    e.rrect(x, y + r * 0.42, r * 1.15, r * 0.80, r * 0.26, hue)
    for i in range(4):
        off = (i - 1.5) * r * 0.30
        e.rrect(x + off, y - r * 0.16, r * 0.24, r * 0.80, r * 0.12, light(hue, 0.18))
    e.rrect(x + r * 0.62, y + r * 0.18, r * 0.22, r * 0.62, r * 0.11, dark(hue, 0.15))


# ---------------------------------------------------------------- compositions
def _swords(e, h, n=1, ang=0.0):
    if n == 1:
        forge.blade(e, C - 190, C + 300, C + 120, C - 330, 92, h)
        e.line([(C - 60, C + 250), (C + 120, C + 270)], dark(h, 0.45), 70)
        return
    for i in range(n):
        a = -0.55 + 1.10 * (i / max(1, n - 1))
        forge.blade(e, C - math.sin(a) * 330, C + 300, C + math.sin(a) * 240,
                    C - 330, 80, h)


def _fan(e, h, n=3, spread=0.5):
    for i in range(n):
        a = -spread + 2 * spread * (i / max(1, n - 1))
        dagger(e, C + math.sin(a) * 150, C + 120, 300, h, -math.pi / 2 + a)


def _burst(e, h, n=8, r0=140, r1=360, w=44):
    forge.rays(e, C, C, r0, r1, n, h, w)


def _ground(e, h, glyph=None):
    forge.rune_ring(e, C, C + 170, 300, 130, 26, h)
    e.ell(C, C + 170, 250, 96, dark(h, 0.55), 140)
    if glyph == "shield":
        forge.shield_shape(e, C, C - 40, 250, 300, h)
    elif glyph == "bolt":
        forge.bolt(e, C, C - 60, 380, 190, h)
    elif glyph == "skull":
        forge.skull(e, C, C - 40, 210, h)
    elif glyph == "claw":
        claw(e, C, C - 60, 230, h)
    elif glyph == "bone":
        bone(e, C, C - 50, 250, h)
    elif glyph == "eye":
        eye(e, C, C - 50, 240, h)
    elif glyph == "hand":
        hand(e, C, C - 60, 220, h)


def _shields(e, h, inner=None):
    forge.shield_shape(e, C, C, 420, 480, h)
    if inner == "cross":
        forge.cross_shape(e, C, C + 10, 120, 300, 46, light(h, 0.55))
    elif inner == "heart":
        forge.heart(e, C, C + 10, 92, light(h, 0.60))
    elif inner == "flame":
        forge.flame(e, C, C + 30, 240, 190, light(h, 0.55))
    elif inner == "bolt":
        forge.bolt(e, C, C - 10, 240, 130, light(h, 0.55))


def _orbits(e, h, n=3, blade_shape=False):
    forge.rune_ring(e, C, C, 340, 210, 30, h)
    for i in range(n):
        (px, py) = arc_pt(C, C, 340, 210, -math.pi / 2 + i * 2 * math.pi / n)
        if blade_shape:
            dagger(e, px, py, 150, h, -math.pi / 2 + i * 2 * math.pi / n)
        else:
            forge.gem(e, px, py, 70, h, 6)


def _skull_icon(e, h, streak=False, flame=False):
    forge.skull(e, C, C + 30, 250, h)
    if streak:
        e.line([(C + 210, C - 330), (C + 300, C - 120)], light(h, 0.45), 40)
    if flame:
        forge.flame(e, C, C + 260, 200, 160, h)


def draw_for(ident: str):
    """Return the painter for one id, or None."""

    def simple(fn, *args):
        def paint(e, h):
            fn(e, h, *args)
        return paint

    table = {
        # --- ranger ---
        "longbow": lambda e, h: (bow(e, C - 60, C, 300, h),
                                 arrow_head(e, C + 200, C - 10, 120, h, 0.0)),
        "aimed_shot": lambda e, h: (forge.rune_ring(e, C, C, 330, 330, 22, h),
                                    e.arc(C, C, 250, 250, 0, 360, 18, light(h, 0.30)),
                                    arrow_head(e, C, C - 40, 220, h, -math.pi / 2)),
        "volley": simple(_fan, 5, 0.62),
        "piercing_shot": lambda e, h: (e.line([(C - 380, C + 250), (C + 380, C - 250)],
                                             light(h, 0.20), 46),
                                       arrow_head(e, C + 200, C - 130, 190, h, -0.58),
                                       arrow_head(e, C - 120, C + 90, 150, h, -0.58)),
        "rain_of_arrows": lambda e, h: (
            e.ell(C, C - 230, 300, 90, dark(h, 0.55), 190),
            *[arrow_head(e, C - 200 + i * 200, C + 40 + (i % 2) * 90, 110, h,
                         math.pi / 2) for i in range(3)]),
        "snare_trap": lambda e, h: (jaws(e, C, C + 40, 320, h),
                                    forge.sparkle(e, C, C - 250, 70, light(h, 0.45))),
        "barbed_net": lambda e, h: net(e, C, C, 320, h),
        "backstep": lambda e, h: (forge.boot(e, C + 20, C + 30, 440, h),
                                  forge.chevron_right(e, C - 300, C + 40, 300, 170, h, 46)),
        "camouflage": lambda e, h: (forge.feather(e, C, C - 20, 620, 300, h),
                                    smoke(e, C - 150, C + 210, 200, h)),
        "hunting_grounds": lambda e, h: (_ground(e, h), forge.sparkle(e, C, C - 300, 60,
                                                                     light(h, 0.5))),
        # --- knight ---
        "longsword": lambda e, h: _swords(e, h, 1),
        "shield_bash": lambda e, h: (_shields(e, h, "cross"),
                                     forge.sparkle(e, C + 250, C - 230, 110, light(h, 0.55))),
        "whirl": lambda e, h: _orbits(e, h, 3, True),
        "lunge": lambda e, h: (arrow_head(e, C + 250, C - 60, 260, h, -0.30),
                               arrow_head(e, C - 120, C + 70, 190, h, -0.30)),
        "iron_guard": lambda e, h: (_shields(e, h, "bolt"),
                                    e.arc(C, C, 300, 340, 200, 340, 26, light(h, 0.35))),
        "warcry": lambda e, h: roar(e, C - 130, C, 330, h),
        "ground_slam": lambda e, h: (forge.fist(e, C, C - 70, 300, h),
                                     forge.rays(e, C, C + 230, 120, 320, 7, h, 34,
                                                -math.pi / 2, math.pi)),
        "banner": lambda e, h: banner(e, C, C, 330, h),
        "crushing_blow": lambda e, h: (hammer(e, C, C - 20, 300, h),
                                       forge.sparkle(e, C - 260, C - 240, 90, light(h, 0.5))),
        "hold_the_line": lambda e, h: (_shields(e, h, None),
                                       e.line([(C - 320, C + 330), (C + 320, C + 330)],
                                              light(h, 0.35), 42)),
        # --- paladin ---
        "warhammer": lambda e, h: hammer(e, C, C, 340, h),
        "hammerfall": lambda e, h: (hammer(e, C, C + 40, 260, h),
                                    e.line([(C + 40, C - 380), (C + 40, C - 190)],
                                           light(h, 0.40), 54),
                                    forge.rays(e, C, C + 300, 90, 300, 5, h, 30,
                                               -math.pi / 2, math.pi)),
        "charge": lambda e, h: (forge.chevron_right(e, C - 150, C, 340, 200, h, 52),
                                forge.chevron_right(e, C + 150, C, 340, 200, h, 52)),
        "aegis": lambda e, h: _shields(e, h, "cross"),
        "hand_of_the_fallen": lambda e, h: (forge.rays(e, C, C - 40, 150, 340, 10, h, 38),
                                            hand(e, C, C + 40, 230, h)),
        "vow_of_vigour": lambda e, h: (forge.shield_shape(e, C, C, 400, 450, h),
                                       forge.heart(e, C, C, 92, light(h, 0.6))),
        "judgement": lambda e, h: (forge.sun(e, C, C - 40, 150, h, 10),
                                   e.arc(C, C, 330, 330, 0, 360, 22, light(h, 0.30))),
        "warding_ground": lambda e, h: _ground(e, h, "shield"),
        "unbroken_line": lambda e, h: (
            e.line([(C - 340, C + 280), (C + 340, C + 280)], light(h, 0.35), 26),
            *[forge.shield_shape(e, C - 210 + i * 210, C + 40, 160, 200, h) for i in range(3)]),
        "martyrs_vow": lambda e, h: (forge.heart(e, C, C - 20, 170, h),
                                     forge.flame(e, C, C + 250, 200, 150, light(h, 0.45))),
        # --- rogue ---
        "twin_daggers": lambda e, h: (dagger(e, C - 170, C - 40, 300, h, -0.95),
                                      dagger(e, C + 170, C - 40, 300, h, -2.19)),
        "fan_of_knives": simple(_fan, 5, 0.55),
        "ricochet": lambda e, h: (dagger(e, C - 40, C + 40, 280, h, -1.05),
                                  e.line([(C - 330, C - 240), (C - 120, C + 40),
                                          (C + 180, C - 220), (C + 330, C + 30)],
                                         light(h, 0.30), 26)),
        "dash": lambda e, h: (forge.boot(e, C + 40, C + 40, 420, h),
                              forge.chevron_right(e, C - 330, C + 10, 260, 150, h, 44)),
        "shadowstep": lambda e, h: (forge.boot(e, C + 60, C + 40, 400, h),
                                    smoke(e, C - 170, C + 150, 230, h)),
        "caltrops": lambda e, h: (forge.star(e, C, C, 320, 130, 4, h),
                                  forge.star(e, C, C, 130, 60, 4, light(h, 0.4))),
        "smoke_bomb": lambda e, h: smoke(e, C, C, 460, h),
        "cutpurse": lambda e, h: (coin(e, C, C + 60, 250, h),
                                  forge.sparkle(e, C - 230, C - 200, 90, light(h, 0.55))),
        "evasion": lambda e, h: (forge.feather(e, C, C, 640, 300, h),
                                 e.arc(C, C, 300, 300, 150, 380, 22, light(h, 0.35))),
        "blade_dance": lambda e, h: _orbits(e, h, 4, True),
        # --- assassin ---
        "dagger": lambda e, h: dagger(e, C, C, 380, h, -math.pi / 2),
        "ghost_step": lambda e, h: (forge.boot(e, C + 70, C + 30, 380, h),
                                    smoke(e, C - 200, C + 170, 210, h),
                                    forge.chevron_right(e, C - 330, C - 60, 240, 140, h, 40)),
        "backstab": lambda e, h: (dagger(e, C - 40, C + 40, 320, h, -0.9),
                                  e.arc(C, C, 330, 330, 120, 300, 20, light(h, 0.35))),
        "bladestorm": lambda e, h: _orbits(e, h, 5, True),
        "assassinate": lambda e, h: (dagger(e, C, C - 40, 340, h, -math.pi / 2),
                                     e.line([(C, C - 380), (C, C - 240)],
                                            light(h, 0.4), 44),
                                     forge.sparkle(e, C + 200, C + 230, 80, light(h, 0.5))),
        "garrote": lambda e, h: (e.arc(C, C, 280, 280, 0, 360, 30, h),
                                 e.arc(C, C, 180, 180, 0, 360, 22, dark(h, 0.4)),
                                 e.line([(C - 330, C + 240), (C + 330, C - 240)],
                                        light(h, 0.35), 22)),
        "thousand_cuts": lambda e, h: _burst(e, h, 14, 120, 360, 30),
        "killers_focus": lambda e, h: eye(e, C, C, 340, h),
        "deaths_ledger": lambda e, h: book(e, C, C, 340, h),
        "shadow_twin": lambda e, h: (dagger(e, C - 150, C + 40, 300, h, -0.9),
                                      dagger(e, C + 150, C + 40, 300, dark(h, 0.40), -2.24),
                                      smoke(e, C, C + 260, 190, h)),
        # --- sorcerer ---
        "arcane_dart": lambda e, h: (forge.sparkle(e, C, C - 40, 240, h),
                                     e.line([(C - 250, C + 260), (C - 60, C + 120)],
                                            light(h, 0.35), 40)),
        "discharge": lambda e, h: (forge.bolt(e, C, C, 420, 220, h),
                                   e.arc(C, C, 330, 330, 0, 360, 24, light(h, 0.35))),
        "force_lance": lambda e, h: lance(e, C, C, 380, h),
        "cataclysm": lambda e, h: (forge.rays(e, C, C, 140, 340, 10, h, 36),
                                   forge.gem(e, C, C, 170, dark(h, 0.2), 6)),
        "rift_step": lambda e, h: (e.arc(C, C, 300, 330, 40, 320, 34, h),
                                   forge.chevron_right(e, C - 260, C, 260, 150, h, 44)),
        "double_vision": lambda e, h: (eye(e, C - 150, C, 190, h),
                                       eye(e, C + 150, C, 190, dark(h, 0.35))),
        "orbiting_orbs": lambda e, h: _orbits(e, h, 3),
        "charged_ground": lambda e, h: _ground(e, h, "bolt"),
        "mana_font": lambda e, h: (forge.chalice(e, C, C + 120, 300, h),
                                   forge.sparkle(e, C, C - 230, 110, light(h, 0.5)),
                                   forge.mote(e, C - 150, C - 330, 26, light(h, 0.6)),
                                   forge.mote(e, C + 140, C - 300, 20, light(h, 0.5))),
        "fracture": lambda e, h: (e.arc(C, C, 320, 320, 20, 340, 26, h),
                                  e.line([(C - 40, C - 330), (C + 40, C - 60)],
                                         light(h, 0.4), 26),
                                  e.line([(C + 40, C - 60), (C - 30, C + 160)],
                                         light(h, 0.4), 26)),
        # --- warlock ---
        "shadow_bolt": lambda e, h: (forge.bolt(e, C, C, 400, 210, h),
                                     smoke(e, C - 150, C + 240, 190, h)),
        "imp_pack": lambda e, h: (forge.skull(e, C - 190, C, 130, h),
                                  forge.skull(e, C + 190, C, 130, h),
                                  forge.skull(e, C, C - 200, 130, light(h, 0.2))),
        "hell_hound": lambda e, h: claw(e, C, C, 340, h, 3),
        "hellcaster": lambda e, h: (_skull_icon(e, h), forge.flame(e, C, C + 270, 210, 150, h)),
        "bulwark": lambda e, h: _shields(e, h, "flame"),
        "rupture_imp": lambda e, h: (forge.skull(e, C, C + 30, 220, h),
                                     forge.rays(e, C, C, 160, 350, 9, h, 34)),
        "soul_lance": lambda e, h: (lance(e, C, C, 330, h),
                                    forge.mote(e, C - 260, C + 200, 34, light(h, 0.5)),
                                    forge.mote(e, C + 240, C + 260, 26, light(h, 0.4))),
        "hellgate": lambda e, h: gate(e, C, C, 330, h),
        "mark_of_the_abyss": lambda e, h: (eye(e, C, C, 320, h),
                                           e.arc(C, C, 340, 300, 0, 360, 20,
                                                 light(h, 0.30))),
        "doom": lambda e, h: (forge.skull(e, C, C + 40, 230, h),
                              e.line([(C, C - 400), (C, C - 190)], light(h, 0.40), 46)),
        # --- necromancer ---
        "death_bolt": lambda e, h: _skull_icon(e, h, True),
        "raise_skeleton_warrior": lambda e, h: (bone(e, C - 120, C + 60, 300, h),
                                                forge.blade(e, C + 40, C + 250,
                                                            C + 230, C - 250, 70, h)),
        "raise_skeleton_archer": lambda e, h: (bone(e, C - 150, C, 240, h),
                                               arrow_head(e, C + 190, C - 60, 150, h, -0.4)),
        "reanimate": lambda e, h: (bone(e, C, C - 40, 300, h),
                                   e.arc(C, C + 200, 300, 110, 0, 360, 22, light(h, 0.30))),
        "risen_husk": lambda e, h: (forge.skull(e, C, C - 160, 210, h),
                                     bone(e, C - 60, C + 220, 230, h),
                                     bone(e, C + 60, C + 220, 230, h)),
        "bone_colossus": lambda e, h: (forge.skull(e, C, C - 30, 280, h),
                                       bone(e, C, C + 250, 220, h)),
        "siphoning_beam": lambda e, h: (e.line([(C - 300, C - 220), (C + 260, C + 240)],
                                               h, 44),
                                        forge.mote(e, C + 300, C + 280, 40,
                                                   light(h, 0.5))),
        "decay_field": lambda e, h: _ground(e, h, "skull"),
        "grasping_hands": lambda e, h: (claw(e, C, C - 40, 300, h, 3),
                                        e.ell(C, C + 300, 280, 70, dark(h, 0.55), 150)),
        "soul_burst": lambda e, h: (forge.skull(e, C, C, 200, h),
                                    forge.rays(e, C, C, 170, 350, 10, h, 34)),
    }
    return table.get(ident)


ROSTER = [
    ("longbow", RANGER), ("aimed_shot", RANGER), ("volley", RANGER),
    ("piercing_shot", RANGER), ("rain_of_arrows", RANGER), ("snare_trap", RANGER),
    ("barbed_net", RANGER), ("backstep", RANGER), ("camouflage", RANGER),
    ("hunting_grounds", RANGER),
    ("longsword", KNIGHT), ("shield_bash", KNIGHT), ("whirl", KNIGHT),
    ("lunge", KNIGHT), ("iron_guard", KNIGHT), ("warcry", KNIGHT),
    ("ground_slam", KNIGHT), ("banner", KNIGHT), ("crushing_blow", KNIGHT),
    ("hold_the_line", KNIGHT),
    ("warhammer", PALADIN), ("hammerfall", PALADIN), ("charge", PALADIN),
    ("aegis", PALADIN), ("hand_of_the_fallen", PALADIN), ("vow_of_vigour", PALADIN),
    ("judgement", PALADIN), ("warding_ground", PALADIN), ("unbroken_line", PALADIN),
    ("martyrs_vow", PALADIN),
    ("twin_daggers", ROGUE), ("fan_of_knives", ROGUE), ("ricochet", ROGUE),
    ("dash", ROGUE), ("shadowstep", ROGUE), ("caltrops", ROGUE),
    ("smoke_bomb", ROGUE), ("cutpurse", ROGUE), ("evasion", ROGUE),
    ("blade_dance", ROGUE),
    ("dagger", ASSASSIN), ("ghost_step", ASSASSIN), ("backstab", ASSASSIN),
    ("bladestorm", ASSASSIN), ("assassinate", ASSASSIN), ("garrote", ASSASSIN),
    ("thousand_cuts", ASSASSIN), ("killers_focus", ASSASSIN),
    ("deaths_ledger", ASSASSIN), ("shadow_twin", ASSASSIN),
    ("arcane_dart", SORC), ("discharge", SORC), ("force_lance", SORC),
    ("cataclysm", SORC), ("rift_step", SORC), ("double_vision", SORC),
    ("orbiting_orbs", SORC), ("charged_ground", SORC), ("mana_font", SORC),
    ("fracture", SORC),
    ("shadow_bolt", WARLOCK), ("imp_pack", WARLOCK), ("hell_hound", WARLOCK),
    ("hellcaster", WARLOCK), ("bulwark", WARLOCK), ("rupture_imp", WARLOCK),
    ("soul_lance", WARLOCK), ("hellgate", WARLOCK), ("mark_of_the_abyss", WARLOCK),
    ("doom", WARLOCK),
    ("death_bolt", NECRO), ("raise_skeleton_warrior", NECRO),
    ("raise_skeleton_archer", NECRO), ("reanimate", NECRO), ("risen_husk", NECRO),
    ("bone_colossus", NECRO), ("siphoning_beam", NECRO), ("decay_field", NECRO),
    ("grasping_hands", NECRO), ("soul_burst", NECRO),
]


def main():
    ap = argparse.ArgumentParser(description="Render the eighty roster icons.")
    ap.add_argument("--only", default="", help="substring filter on icon id")
    ap.add_argument("--out", default=os.path.join("game", "ui", "icons"))
    ap.add_argument("--no-sheet", action="store_true")
    args = ap.parse_args()

    chosen = [row for row in ROSTER if args.only.lower() in row[0].lower()]
    if not chosen:
        raise SystemExit(f"no icon matches {args.only!r}")

    target = os.path.join(args.out, "abilities")
    os.makedirs(target, exist_ok=True)
    rendered = []
    for ident, hue in chosen:
        paint = draw_for(ident)
        if paint is None:
            raise SystemExit(f"no painter for {ident}")
        emblem = Emblem()
        paint(emblem, hue)
        img = forge.compose(emblem, hue, bare=True)
        img.save(os.path.join(target, f"{ident}.png"))
        rendered.append((ident, img))
        print(f"  abilities/{ident}.png")

    if not args.no_sheet:
        every = []
        for folder in ("abilities", "upgrades"):
            for path in sorted(glob.glob(os.path.join(args.out, folder, "*.png"))):
                if os.path.basename(path).startswith("icon_"):
                    continue
                every.append((os.path.splitext(os.path.basename(path))[0],
                              forge.Image.open(path).convert("RGBA")))
        forge.contact_sheet(every, os.path.join(args.out, "icon_sheet.png"))
        forge.preview_strip(every, os.path.join(args.out, "icon_sizes.png"))
        print(f"\n{len(rendered)} icons -> {target}")
        print(f"sheet rebuilt from {len(every)} icons")


if __name__ == "__main__":
    main()
