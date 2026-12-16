#!/usr/bin/env python3
"""Saison-Varianten des App-Symbols: das Omnigram-Logo mit einem Accessoire je Saison.

Das Logo kommt unverändert aus ../vector/logo.svg (iPhone, quadratisch) und wird wie in ../vector/logo_macos.svg in
die Mac-Form gesetzt (Fläche 824/1024, rx 185, Schlagschatten, Inhalt auf 94 %). Die Accessoires sind im Stil der
Saison-Figuren gezeichnet (assets/seasons/_src/scenes.py): dicke dunkle Kontur, flache Flächen, runde Formen,
kleine weiße Glanzlichter.

Aufruf:
  python3 gen.py            schreibt svg/<saison>.svg und svg/<saison>_macos.svg und rechnet die PNGs der
                            Asset-Kataloge neu (ios/Runner/Assets.xcassets/AppIcon-<saison>.appiconset,
                            macos/Runner/Assets.xcassets/SeasonIcon-<saison>.imageset, png/<saison>.png für
                            die Vorschau in den Design-Einstellungen)
  python3 gen.py --svg      nur die SVGs

Braucht rsvg-convert und ImageMagick 7 (magick).
"""
import json
import math
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
LOGO = os.path.join(HERE, '..', 'vector', 'logo.svg')
SVG_OUT = os.path.join(HERE, 'svg')
IOS = os.path.join(ROOT, 'ios', 'Runner', 'Assets.xcassets')
MACOS = os.path.join(ROOT, 'macos', 'Runner', 'Assets.xcassets')
PREVIEW = os.path.join(HERE, 'png')

SEASONS = ['newyear', 'winter', 'spring', 'easter', 'summer', 'autumn', 'halloween', 'christmas']

INK = '#2A211D'  # Kontur wie in scenes.py
SW = 1.5  # Konturbreite in Einheiten des 100er-Logos (1024 px: 15 px, 60 px: knapp 1 px)
SNOW = '#FFFFFF'
SNOW_SHADE = '#DCE7F3'
HALO = '#B9A8F0'  # heller Saum um dunkle Teile (Hexenhut, Fledermäuse)


def n(v, d=2):
    r = round(v, d)
    return str(int(r)) if r == int(r) else str(r)


class Fig:
    """Eine Figur in eigenen Koordinaten, an (x, y) gesetzt, mit Maßstab s und Drehung rot (Grad)."""

    def __init__(self, x, y, s=1.0, rot=0.0):
        self.x, self.y, self.s, self.rot = x, y, s, rot
        self.p = []

    def k(self, w=1.0):
        return SW * w / self.s

    def _st(self, w):
        if not w:
            return ''
        return f' stroke="{INK}" stroke-width="{n(self.k(w))}" stroke-linejoin="round" stroke-linecap="round"'

    def path(self, d, fill, w=1.0, extra=''):
        self.p.append(f'<path d="{d}" fill="{fill}"{self._st(w)}{extra}/>')

    def circle(self, cx, cy, r, fill, w=1.0, extra=''):
        self.p.append(f'<circle cx="{n(cx)}" cy="{n(cy)}" r="{n(r)}" fill="{fill}"{self._st(w)}{extra}/>')

    def ellipse(self, cx, cy, rx, ry, fill, w=1.0, rot=0, extra=''):
        t = f' transform="rotate({n(rot)} {n(cx)} {n(cy)})"' if rot else ''
        self.p.append(f'<ellipse cx="{n(cx)}" cy="{n(cy)}" rx="{n(rx)}" ry="{n(ry)}" fill="{fill}"{self._st(w)}{t}{extra}/>')

    def rect(self, x, y, w_, h, fill, w=1.0, rx=0, extra=''):
        r = f' rx="{n(rx)}"' if rx else ''
        self.p.append(f'<rect x="{n(x)}" y="{n(y)}" width="{n(w_)}" height="{n(h)}"{r} fill="{fill}"{self._st(w)}{extra}/>')

    def stroke(self, d, color, width, extra=''):
        self.p.append(f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{n(width)}" '
                      f'stroke-linecap="round" stroke-linejoin="round"{extra}/>')

    def iline(self, d, color, width, w=0.8):
        """Linie mit dunkler Kontur."""
        self.stroke(d, INK, width + 2 * self.k(w))
        self.stroke(d, color, width)

    def hi(self, cx, cy, rx, ry, rot=-30, op=0.85):
        self.ellipse(cx, cy, rx, ry, '#FFFFFF', w=0, rot=rot, extra=f' opacity="{op}"')

    def eye(self, cx, cy, rx, ry):
        self.ellipse(cx, cy, rx, ry, INK, w=0)
        self.circle(cx + rx * 0.3, cy - ry * 0.36, rx * 0.46, '#FFFFFF', w=0, extra=' opacity="0.95"')

    def svg(self):
        t = f'translate({n(self.x)} {n(self.y)})'
        if self.rot:
            t += f' rotate({n(self.rot)})'
        if self.s != 1:
            t += f' scale({n(self.s, 3)})'
        return f'<g transform="{t}">' + ''.join(self.p) + '</g>'


_clip_id = [0]


def clip_open(f, d):
    """Beschneidet die folgenden Teile von f auf den Pfad d (bis clip_close)."""
    _clip_id[0] += 1
    cid = f'sc{_clip_id[0]}'
    f.p.append(f'<clipPath id="{cid}"><path d="{d}"/></clipPath><g clip-path="url(#{cid})">')


def clip_close(f):
    f.p.append('</g>')


# ---------------------------------------------------------------------------------------------------------------
# Kleinteile

def sparkle(x, y, r, color, rot=0):
    """Vierzackiger Stern mit Kontur."""
    f = Fig(x, y, 1, rot)
    a, b = r, r * 0.32
    f.path(f'M0,{-a} Q{b},{-b} {a},0 Q{b},{b} 0,{a} Q{-b},{b} {-a},0 Q{-b},{-b} 0,{-a} Z', color, w=0.55)
    return f.svg()


def snow_dots(points):
    return ''.join(f'<circle cx="{n(x)}" cy="{n(y)}" r="{n(r)}" fill="{SNOW}" opacity="{n(o)}"/>' for x, y, r, o in points)


def flake(x, y, r, color='#FFFFFF', op=0.9):
    """Schneeflocke aus drei Strichen mit Ästchen, ohne Kontur."""
    parts = []
    for i in range(3):
        a = math.radians(i * 60 + 90)
        dx, dy = math.cos(a) * r, math.sin(a) * r
        parts.append(f'M{n(x - dx)},{n(y - dy)} L{n(x + dx)},{n(y + dy)}')
    w = max(r * 0.28, 0.5)
    return (f'<path d="{" ".join(parts)}" fill="none" stroke="{color}" stroke-width="{n(w)}" stroke-linecap="round" '
            f'opacity="{n(op)}"/><circle cx="{n(x)}" cy="{n(y)}" r="{n(w * 0.9)}" fill="{color}" opacity="{n(op)}"/>')


def leaf(x, y, s, rot, fill, vein):
    """Rundes Blatt mit Mittelrippe und Stiel; Ursprung am Stielansatz, Spitze nach oben."""
    f = Fig(x, y, s, rot)
    f.iline('M0,2 L0,5', vein, 1.2, w=0.6)
    f.path('M0,2 Q-7,-3 -5,-10 Q-3,-15 0,-18 Q3,-15 5,-10 Q7,-3 0,2 Z', fill, w=0.9)
    f.stroke('M0,1 L0,-14 M0,-5 L-3,-8 M0,-5 L3,-8 M0,-10 L-2,-12 M0,-10 L2,-12', vein, 0.9)
    f.hi(-2.6, -10, 1.1, 2.4, rot=20, op=0.6)
    return f.svg()


MAPLE = ('M0,4 L0.8,0.5 L5.5,2.2 L4.6,-0.6 L10,-4.8 L7.8,-5.6 L8.6,-9.4 L4.8,-8.2 L4,-10.2 L1.6,-7 '
         'L2.4,-14 L0,-12.6 L-2.4,-14 L-1.6,-7 L-4,-10.2 L-4.8,-8.2 L-8.6,-9.4 L-7.8,-5.6 L-10,-4.8 L-4.6,-0.6 '
         'L-5.5,2.2 L-0.8,0.5 Z')


def maple(x, y, s, rot, fill, vein):
    f = Fig(x, y, s, rot)
    f.iline('M0,1 L0,7', vein, 1.3, w=0.6)
    f.path(MAPLE, fill, w=0.8)
    f.stroke('M0,2 L0,-11 M0,-2 L7,-5 M0,-2 L-7,-5 M0,0 L4,1.4 M0,0 L-4,1.4', vein, 0.8)
    f.hi(-3.5, -7, 1.1, 2.2, rot=25, op=0.55)
    return f.svg()


def blossom(x, y, s, rot, petal, center='#F7C548'):
    """Kirschblüte: fünf runde Blütenblätter mit Kerbe, gelbe Mitte."""
    f = Fig(x, y, s, rot)
    shapes = []
    for i in range(5):
        a = math.radians(i * 72 - 90)
        cx, cy = math.cos(a) * 4.2, math.sin(a) * 4.2
        shapes.append((cx, cy, i * 72))
    for cx, cy, deg in shapes:  # Kontur aller Blätter zuerst, dann die Flächen: eine gemeinsame Außenkontur
        f.ellipse(cx, cy, 3.6, 4.2, INK, w=0, rot=deg + 90,
                  extra=f' stroke="{INK}" stroke-width="{n(2 * f.k(0.8))}"')
    for cx, cy, deg in shapes:
        f.ellipse(cx, cy, 3.6, 4.2, petal, w=0, rot=deg + 90)
    f.circle(0, 0, 2.1, center, w=0.6)
    for i in range(5):
        a = math.radians(i * 72 - 54)
        f.circle(math.cos(a) * 2.9, math.sin(a) * 2.9, 0.5, '#E07A9B', w=0)
    f.hi(-3.4, -4.6, 1.1, 0.7, rot=-30, op=0.8)
    return f.svg()


def petal(x, y, s, rot, color):
    f = Fig(x, y, s, rot)
    f.path('M0,0 Q-2.6,-2.4 0,-5 Q2.6,-2.4 0,0 Z', color, w=0.6)
    return f.svg()


def burst(x, y, r, color, rays=8, rot=0):
    """Feuerwerk: Strahlen mit Punkt am Ende, ohne Kontur (leuchtet auf dem dunklen Grund)."""
    parts, dots = [], []
    for i in range(rays):
        a = math.radians(rot + i * 360 / rays)
        c, s_ = math.cos(a), math.sin(a)
        parts.append(f'M{n(x + c * r * 0.38)},{n(y + s_ * r * 0.38)} L{n(x + c * r * 0.8)},{n(y + s_ * r * 0.8)}')
        dots.append(f'<circle cx="{n(x + c * r)}" cy="{n(y + s_ * r)}" r="{n(r * 0.1)}" fill="{color}"/>')
    return (f'<path d="{" ".join(parts)}" fill="none" stroke="{color}" stroke-width="{n(r * 0.13)}" '
            f'stroke-linecap="round"/>' + ''.join(dots)
            + f'<circle cx="{n(x)}" cy="{n(y)}" r="{n(r * 0.14)}" fill="{color}"/>')


def confetti(pieces):
    out = []
    for x, y, rot, color, kind in pieces:
        f = Fig(x, y, 1, rot)
        if kind == 'r':
            f.rect(-1.5, -0.8, 3, 1.6, color, w=0.4, rx=0.4)
        elif kind == 'c':
            f.circle(0, 0, 1.1, color, w=0.4)
        else:
            f.iline('M-2,0 Q-1,-1.4 0,0 Q1,1.4 2,0', color, 0.9, w=0.35)
        out.append(f.svg())
    return ''.join(out)


# ---------------------------------------------------------------------------------------------------------------
# Accessoires. Das Logo im 100er-Raum: Blase x 30–70, y 33–67 (rx 11), Spitze unten links bis (31, 76);
# Ring um (50, 47) mit rx 40, ry 11, um -18° gedreht, vorne über dem unteren Teil der Blase.

def santa_hat(x, y, s=1.0, rot=-10):
    """Weihnachtsmütze: rote Spitze, die nach rechts kippt, weißer Pelzrand und Bommel. Ursprung: Mitte des Rands."""
    f = Fig(x, y, s, rot)
    red, dark = '#D93A3A', '#B32B32'
    f.path('M-19,-2 Q-17,-20 -2,-27 Q10,-31 21,-24 Q27,-19 29,-11 Q24,-15 19,-14 Q18,-8 19,-2 Z', red)
    f.path('M2,-26 Q12,-28 19,-22 Q16,-24 10,-24 Q6,-20 6,-12 Q3,-19 2,-26 Z', dark, w=0)
    f.hi(-9, -17, 2.6, 5.2, rot=35)
    # Pelzrand: Wulst aus Kreisen mit gemeinsamer Kontur.
    puffs = [(-19 + i * 5.4, -1 + (0.6 if i % 2 else 0), 4.4) for i in range(8)]
    for cx, cy, r in puffs:
        f.circle(cx, cy, r, INK, w=0, extra=f' stroke="{INK}" stroke-width="{n(2 * f.k())}"')
    for cx, cy, r in puffs:
        f.circle(cx, cy, r, SNOW, w=0)
    f.path('M-22,1.5 Q0,6 21,1.5 Q19,4.5 15,4.8 Q0,7.2 -17,4.6 Q-21,4 -22,1.5 Z', SNOW_SHADE, w=0)
    f.hi(-14, -3, 2.4, 1.1, rot=-10)
    # Bommel an der Spitze.
    f.circle(29, -10, 5.2, SNOW)
    f.path('M25,-7 Q29,-4.6 33.5,-8 Q32,-5 29,-4.8 Q26.4,-5 25,-7 Z', SNOW_SHADE, w=0)
    f.hi(27, -12.4, 1.6, 0.9)
    return f.svg()


def beanie(x, y, s=1.0, rot=-8, wool='#4FA3D9', stripe='#FFFFFF'):
    """Strickmütze mit Umschlag, Streifen und Bommel. Ursprung: Mitte des Umschlags."""
    f = Fig(x, y, s, rot)
    f.path('M-19,-3 Q-19,-26 0,-27 Q19,-26 19,-3 Z', wool)
    f.path('M-17.6,-13 Q0,-17 17.6,-13 L18.4,-8.5 Q0,-12.5 -18.4,-8.5 Z', stripe, w=0)
    f.stroke('M-9,-25 Q-12,-15 -11,-5 M9,-25 Q12,-15 11,-5 M0,-27 V-4', '#2F7DB3', 1.1)
    f.path('M-19,-3 Q-19,-26 0,-27 Q19,-26 19,-3 Z', 'none')
    f.hi(-10, -20, 2.4, 1.3, rot=-35)
    f.rect(-22.5, -6, 45, 9.5, stripe, rx=4.6)
    f.stroke('M-17,-4 V1.5 M-11,-4 V1.5 M-5,-4 V1.5 M1,-4 V1.5 M7,-4 V1.5 M13,-4 V1.5 M18.5,-4 V1.5', SNOW_SHADE, 1.2)
    f.circle(0, -29, 6.4, stripe)
    f.path('M-5,-26.5 Q0,-23 5.4,-27 Q4,-23.6 0,-23 Q-3.6,-23.4 -5,-26.5 Z', SNOW_SHADE, w=0)
    f.hi(-2.4, -32, 1.8, 1)
    return f.svg()


def ring_snow():
    """Schneedecke auf dem vorderen Bogen des Rings: liegt auf seiner Oberkante (der Innenkante zur Blase hin)."""
    f = Fig(50, 47, 1, -18)
    a0, a1, steps = 14, 166, 19
    top, bottom = [], []
    for i in range(steps + 1):
        t = i / steps
        a = math.radians(a0 + (a1 - a0) * t)
        c, s_ = math.cos(a), math.sin(a)
        env = math.sin(math.pi * t) ** 0.5  # an den Enden dünn auslaufen
        top.append((c * 36.6, s_ * 7.6 - 2.9 * env, c * 36.6, s_ * 7.6 - 4.4 * env))
        bottom.append((c * 37.6, s_ * 8.6 + 0.6))
    d = f'M{n(top[0][0])},{n(top[0][1])}'
    for i in range(1, len(top)):  # Hügelchen: Kontrollpunkt zwischen zwei Punkten etwas höher
        px, py, _, _ = top[i - 1]
        x, y, _, hy = top[i]
        d += f' Q{n((px + x) / 2)},{n(hy - 0.4)} {n(x)},{n(y)}'
    for x, y in reversed(bottom):
        d += f' L{n(x)},{n(y)}'
    f.path(d + ' Z', SNOW, w=0.7)
    return f.svg()


def party_hat(x, y, s=1.0, rot=14):
    """Partyhut: gestreifter Kegel mit Bommel und Gummiband-Rand. Ursprung: Mitte der Krempe."""
    f = Fig(x, y, s, rot)
    cone = 'M-11,0 L0,-30 L11,0 Q0,3.2 -11,0 Z'
    f.path(cone, '#F25C8A')
    clip_open(f, cone)
    for i, c in enumerate(('#F7C548', '#5BB8E8', '#F7C548')):
        yy = -6 - i * 8.5
        f.path(f'M-14,{n(yy)} L14,{n(yy - 5)} L14,{n(yy - 1)} L-14,{n(yy + 4)} Z', c, w=0)
    clip_close(f)
    f.path(cone, 'none')
    f.hi(-4, -12, 1.4, 4, rot=20)
    f.path('M-12.5,0.2 Q0,4.6 12.5,0.2 Q12.6,2.8 11,3.4 Q0,7 -11,3.4 Q-12.6,2.8 -12.5,0.2 Z', '#FFFFFF', w=0.8)
    # Bommel als Wuschel aus kleinen Kreisen.
    for cx, cy, r in ((0, -33, 3.6), (-2.6, -31, 2.2), (2.6, -31, 2.2)):
        f.circle(cx, cy, r, INK, w=0, extra=f' stroke="{INK}" stroke-width="{n(2 * f.k(0.8))}"')
    for cx, cy, r in ((0, -33, 3.6), (-2.6, -31, 2.2), (2.6, -31, 2.2)):
        f.circle(cx, cy, r, '#F7C548', w=0)
    f.hi(-1.2, -34.6, 1.2, 0.7)
    return f.svg()


def bunny_ear(x, y, rot):
    """Hasenohr, Ursprung unten in der Mitte (wird von der Blase verdeckt)."""
    f = Fig(x, y, 1, rot)
    f.path('M-5.4,0 Q-7.6,-15 -4,-25 Q0,-31.6 4,-25 Q7.6,-15 5.4,0 Z', '#FFFFFF')
    f.path('M-2.6,-2 Q-4.2,-14 -2,-21.6 Q0,-25.4 2,-21.6 Q4.2,-14 2.6,-2 Z', '#F4A6AE', w=0)
    f.hi(-4, -17, 0.9, 3.4, rot=8)
    return f.svg()


def bunny_ears():
    """Zwei Hasenohren hinter der Oberkante der Blase, leicht auseinander geneigt."""
    return bunny_ear(40, 38, -12) + bunny_ear(60.5, 38, 18)


def easter_egg(x, y, s=1.0, rot=12):
    f = Fig(x, y, s, rot)
    egg = 'M0,-13 Q8,-13 8.6,-2 Q8.6,7 0,7 Q-8.6,7 -8.6,-2 Q-8,-13 0,-13 Z'
    f.path(egg, '#8ED1B6')
    clip_open(f, egg)
    f.path('M-10,-4 L-6,-7 L-2,-4 L2,-7 L6,-4 L10,-7 L10,-3 L6,0 L2,-3 L-2,0 L-6,-3 L-10,0 Z', '#F7C548', w=0)
    for cx, cy in ((-4, 3.2), (3, 4), (0, -9.6), (-4.4, -10)):
        f.circle(cx, cy, 1.4, '#F25C8A', w=0)
    clip_close(f)
    f.path(egg, 'none')
    f.hi(-4, -7, 1.4, 2.8, rot=25)
    return f.svg()


def sunglasses():
    """Sonnenbrille quer über die Blase."""
    f = Fig(50, 42.6, 1, -4)
    lens = 'M-3,-5 Q-3.2,-5.6 -9.4,-5.8 Q-16,-6 -17,-4.4 Q-17.6,1 -14.6,4 Q-11.4,6.4 -7,4.6 Q-3.6,3 -3,-5 Z'
    lens_r = 'M3,-5 Q3.2,-5.6 9.4,-5.8 Q16,-6 17,-4.4 Q17.6,1 14.6,4 Q11.4,6.4 7,4.6 Q3.6,3 3,-5 Z'
    f.iline('M-17,-4.6 L-21.4,-6.6 M17,-4.6 L21.4,-6.6', '#2A2A3A', 1.4, w=0.7)
    f.iline('M-3.2,-4.4 Q0,-6.6 3.2,-4.4', '#2A2A3A', 1.6, w=0.7)
    for d in (lens, lens_r):
        f.path(d, '#262445', w=1.1)
    f.stroke('M-14,-2.6 L-11.6,-4.8 M-14.4,0.6 L-8.6,-4.8', '#FFFFFF', 1.1, extra=' opacity="0.75"')
    f.stroke('M6,-2.6 L8.4,-4.8 M5.6,0.6 L11.4,-4.8', '#FFFFFF', 1.1, extra=' opacity="0.75"')
    return f.svg()


def sun(x, y, r):
    f = Fig(x, y)
    for i in range(10):
        a = math.radians(i * 36 + 8)
        c, s_ = math.cos(a), math.sin(a)
        f.iline(f'M{n(c * (r + 2.4))},{n(s_ * (r + 2.4))} L{n(c * (r + 5.6))},{n(s_ * (r + 5.6))}', '#F7C548', 1.8, w=0.6)
    f.circle(0, 0, r, '#F7C548')
    f.path(f'M{n(-r * 0.7)},{n(r * 0.7)} Q{n(r * 0.6)},{n(r * 1.1)} {n(r * 0.95)},{n(-r * 0.25)} '
           f'Q{n(r * 0.8)},{n(r * 0.95)} {n(-r * 0.7)},{n(r * 0.7)} Z', '#EBA83A', w=0)
    f.circle(0, 0, r, 'none')
    f.hi(-r * 0.4, -r * 0.42, r * 0.28, r * 0.15, rot=-40)
    return f.svg()


def witch_hat(x, y, s=1.0, rot=-12):
    """Hexenhut: breite Krempe, geknickte Spitze, orangefarbenes Band mit Schnalle. Ursprung: Mitte der Krempe."""
    f = Fig(x, y, s, rot)
    hat, hat_hi = '#3A2A55', '#5E4A8A'
    brim = 'M-24,0.6 Q-12,-4 0,-4 Q12,-4 24,0.6 Q26,2.6 22,3.8 Q0,8 -22,3.8 Q-26,2.6 -24,0.6 Z'
    cone = 'M-11,-2 Q-9,-17 -4,-24 Q-1,-29 4,-31 Q8,-32.4 12,-30 Q8,-29.6 6,-27 Q4,-24 6,-16 Q8,-8 11,-2 Q0,0.6 -11,-2 Z'
    halo = f' stroke="{HALO}" stroke-width="{n(f.k(3.4))}" stroke-linejoin="round"'
    f.path(brim, HALO, w=0, extra=halo)
    f.path(cone, HALO, w=0, extra=halo)
    f.path(brim, hat)
    f.path(cone, hat)
    f.path('M-8.6,-6 Q-7.4,-16 -3.6,-22 Q-5.4,-14 -5.4,-5.4 Z', hat_hi, w=0)
    f.path('M-10.4,-4 Q0,-1.4 10.6,-4 L9.6,-9 Q0,-6.6 -9.4,-9 Z', '#F29E4C', w=0.8)
    f.rect(-3, -9.4, 6, 5.8, '#F7C548', w=0.7, rx=1)
    f.rect(-1.3, -7.8, 2.6, 2.6, '#F29E4C', w=0, rx=0.5)
    f.hi(-18, 0.6, 2.6, 0.6, rot=-6, op=0.35)
    return f.svg()


def jack(x, y, s=1.0, rot=0):
    """Kürbis mit Gesicht, wie pumpkin in scenes.py."""
    f = Fig(x, y, s, rot)
    org = '#F29E4C'
    f.iline('M0,-21 Q0.6,-26 4,-28', '#5E8A3A', 2.6, w=0.7)
    blob = [(-7.5, -11, 8.5, 11), (7.5, -11, 8.5, 11), (0, -11.5, 9.5, 12)]
    for cx, cy, rx, ry in blob:
        f.ellipse(cx, cy, rx, ry, INK, w=0, extra=f' stroke="{INK}" stroke-width="{n(2 * f.k())}"')
    for cx, cy, rx, ry in blob:
        f.ellipse(cx, cy, rx, ry, org, w=0)
    f.stroke('M-3.5,-22 Q-7.5,-11 -3.5,-0.5 M3.5,-22 Q7.5,-11 3.5,-0.5', INK, f.k(0.45))
    face = '#6B3A1E'
    f.path('M-8,-14 L-3.4,-14.6 L-5.4,-18.6 Z', face, w=0.4)
    f.path('M8,-14 L3.4,-14.6 L5.4,-18.6 Z', face, w=0.4)
    f.path('M-9,-8.6 Q0,-3.6 9,-8.6 Q8,-4 4,-2.6 L3,-4.6 L1,-2.2 L-1,-4.6 L-3,-2.2 L-4.4,-4.2 Q-8,-4.6 -9,-8.6 Z',
           face, w=0.4)
    f.hi(-11, -16, 1.5, 3, rot=15)
    return f.svg()


def bat(x, y, s=1.0, rot=0):
    f = Fig(x, y, s, rot)
    wing = ('M0,-2 Q-3,-6 -7,-5 Q-9,-7 -12,-6 Q-11,-3 -12,0 Q-9,-1 -7,1 Q-4,0 0,2.4 Q4,0 7,1 Q9,-1 12,0 '
            'Q11,-3 12,-6 Q9,-7 7,-5 Q3,-6 0,-2 Z')
    f.path(wing, HALO, w=0, extra=f' stroke="{HALO}" stroke-width="{n(f.k(2))}" stroke-linejoin="round" opacity="0.45"')
    f.path('M0,-2 Q-3,-6 -7,-5 Q-9,-7 -12,-6 Q-11,-3 -12,0 Q-9,-1 -7,1 Q-4,0 0,2.4 Q4,0 7,1 Q9,-1 12,0 '
           'Q11,-3 12,-6 Q9,-7 7,-5 Q3,-6 0,-2 Z', '#1A1426', w=0.6)
    f.path('M-1.6,-2.6 L-1.2,-5 L0,-3 L1.2,-5 L1.6,-2.6 Z', '#1A1426', w=0)
    f.circle(-0.8, -1.4, 0.45, '#F7C548', w=0)
    f.circle(0.8, -1.4, 0.45, '#F7C548', w=0)
    return f.svg()


# ---------------------------------------------------------------------------------------------------------------

def accessories(season):
    """(hinter dem Logo, vor dem Logo) als SVG-Fragmente im 100er-Raum."""
    if season == 'christmas':
        back = snow_dots([(14, 14, 1.3, 0.9), (24, 24, 0.9, 0.7), (82, 22, 1.2, 0.85), (88, 34, 0.8, 0.6),
                          (10, 70, 1.1, 0.8), (18, 86, 1.4, 0.9), (60, 88, 1.0, 0.7), (78, 80, 1.3, 0.85),
                          (90, 64, 0.9, 0.7), (40, 90, 0.8, 0.6), (8, 32, 0.8, 0.6), (70, 10, 0.9, 0.7)])
        back += flake(80, 13, 3.2) + flake(13, 60, 2.6, op=0.75) + flake(86, 88, 2.8, op=0.8)
        return back, santa_hat(48.4, 34, 0.92, -8)
    if season == 'winter':
        back = (flake(14, 15, 3.6) + flake(85, 16, 2.6, op=0.8) + flake(10, 72, 2.8, op=0.75) + flake(84, 82, 3.4)
                + flake(60, 90, 2.2, op=0.7) + snow_dots([(26, 10, 1, 0.8), (70, 8, 0.9, 0.7), (92, 50, 1, 0.7),
                                                         (24, 88, 1.1, 0.8), (6, 46, 0.8, 0.6)]))
        return back, ring_snow() + beanie(49.4, 35, 0.86, -7)
    if season == 'newyear':
        back = (burst(17, 17, 10, '#F7C548', 10) + burst(84, 20, 7, '#F25C8A', 8, 10) + burst(85, 79, 8, '#5BD1E8', 9, 5)
                + sparkle(10, 82, 2.6, '#F7C548') + sparkle(70, 9, 2, '#FFFFFF', 10))
        front = confetti([(22, 34, 20, '#F7C548', 'r'), (78, 36, -30, '#5BD1E8', 'c'), (16, 52, 40, '#F25C8A', 's'),
                          (88, 56, -20, '#F7C548', 's'), (60, 86, 30, '#F25C8A', 'r'), (24, 72, -10, '#5BD1E8', 'r'),
                          (44, 88, 0, '#F7C548', 'c'), (72, 70, 15, '#8ED16B', 'r')])
        return back, front + party_hat(54.6, 34.4, 0.84, 12)
    if season == 'easter':
        back = sparkle(16, 18, 2.6, '#F7E7A8') + sparkle(86, 26, 2.2, '#FFFFFF') + sparkle(14, 78, 1.8, '#F4A6AE')
        return back + bunny_ears(), easter_egg(80, 80, 1.0, 14) + easter_egg(66, 86, 0.62, -18).replace(
            '#8ED1B6', '#F4A6C8').replace('#F25C8A', '#5BB8E8')
    if season == 'spring':
        back = (petal(15, 20, 1.2, 30, '#F8C8DA') + petal(86, 18, 1.0, -40, '#FFFFFF') + petal(12, 70, 1.0, 70, '#F8C8DA')
                + petal(84, 80, 1.3, -10, '#F8C8DA') + petal(62, 90, 0.9, 50, '#FFFFFF'))
        f = Fig(0, 0)
        for x, y, rot in ((39.6, 31.4, -50), (41.6, 30.4, 20), (58.6, 30.2, -25), (73, 33.4, 55)):
            lf = Fig(x, y, 0.72, rot)
            lf.path('M0,0 Q-4,-6 0,-12 Q4,-6 0,0 Z', '#7CC46B', w=1)
            lf.stroke('M0,-1 L0,-10', '#5E9E4E', 1.2)
            f.p.append(lf.svg())
        front = (f.svg() + blossom(32.4, 33.8, 1.2, 10, '#F8C8DA') + blossom(49.4, 30.6, 1.42, -8, '#F4A6C8')
                 + blossom(66, 33, 1.15, 20, '#FFFFFF', '#F7C548'))
        return back, front
    if season == 'summer':
        return sun(19, 18, 7.6), sunglasses()
    if season == 'autumn':
        back = (leaf(84, 20, 0.8, 40, '#E8A13A', '#B5701E') + leaf(14, 70, 0.72, -60, '#D9603B', '#9E3E22')
                + maple(82, 82, 0.72, 160, '#C9A13A', '#8F6E1F') + leaf(30, 88, 0.62, 30, '#E8A13A', '#B5701E')
                + leaf(16, 20, 0.6, -30, '#D9473B', '#9E2E22'))
        front = (maple(38, 32.6, 1.25, -22, '#E5653A', '#A8401F') + leaf(55, 33.4, 0.82, 22, '#F2B23A', '#B5801E')
                 + maple(65.4, 32, 0.86, 30, '#D9473B', '#9E2E22'))
        return back, front
    if season == 'halloween':
        back = bat(18, 17, 0.9, -10) + bat(84, 24, 0.65, 12) + bat(12, 46, 0.5, -20)
        return back, witch_hat(49, 34.6, 0.9, -9) + jack(80, 89, 0.82)
    raise ValueError(season)


def logo_parts():
    src = open(LOGO, encoding='utf-8').read()
    m = re.search(r'<rect width="100" height="100" fill="url\(#bg\)"/>(.*)</svg>', src, re.S)
    if not m:
        sys.exit('logo.svg hat nicht die erwartete Form')
    return m.group(1)


BG_DEFS = ('<linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#3B25B5"/>'
           '<stop offset="1" stop-color="#1C0D6B"/></linearGradient>')
HEAD = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="{vb}">\n<!-- SPDX-FileCopyrightText: 2026-Present Denny Preis -->\n'


def content(season):
    back, front = accessories(season)
    return back + logo_parts() + front


def ios_svg(season):
    return (HEAD.format(vb='0 0 100 100') + f'<defs>{BG_DEFS}</defs><rect width="100" height="100" fill="url(#bg)"/>'
            + content(season) + '</svg>\n')


def macos_svg(season):
    return (HEAD.format(vb='0 0 1024 1024')
            + f'<defs>{BG_DEFS}<filter id="sh" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="0" '
              'dy="10" stdDeviation="12" flood-color="#000000" flood-opacity="0.3"/></filter><clipPath id="r"><rect '
              'x="100" y="100" width="824" height="824" rx="185"/></clipPath></defs>'
              '<rect x="100" y="100" width="824" height="824" rx="185" fill="url(#bg)" filter="url(#sh)"/>'
              '<g clip-path="url(#r)"><g transform="translate(100 100) scale(8.24)">'
              '<g transform="translate(50 50) scale(0.94) translate(-50 -50)">'
            + content(season) + '</g></g></g></svg>\n')


def run(*cmd):
    subprocess.run(cmd, check=True)


def write_json(path, data):
    with open(path, 'w', encoding='utf-8') as fh:
        json.dump(data, fh, indent=2)
        fh.write('\n')


def render(season, ios_path, mac_path):
    # iPhone: ein 1024er-Bild ohne Transparenz, Xcode rechnet die anderen Größen.
    d = os.path.join(IOS, f'AppIcon-{season}.appiconset')
    os.makedirs(d, exist_ok=True)
    png = os.path.join(d, f'AppIcon-{season}-1024.png')
    run('rsvg-convert', '-w', '1024', '-h', '1024', ios_path, '-o', png)
    run('magick', png, '-alpha', 'remove', '-alpha', 'off', png)
    write_json(os.path.join(d, 'Contents.json'), {
        'images': [{'filename': os.path.basename(png), 'idiom': 'universal', 'platform': 'ios', 'size': '1024x1024'}],
        'info': {'author': 'xcode', 'version': 1},
    })
    # Mac: Bild für das Dock-Symbol zur Laufzeit (NSApp.applicationIconImage), 512 pt in 1x und 2x.
    d = os.path.join(MACOS, f'SeasonIcon-{season}.imageset')
    os.makedirs(d, exist_ok=True)
    images = []
    for scale, px in (('1x', 512), ('2x', 1024)):
        png = os.path.join(d, f'SeasonIcon-{season}-{px}.png')
        run('rsvg-convert', '-w', str(px), '-h', str(px), mac_path, '-o', png)
        images.append({'filename': os.path.basename(png), 'idiom': 'universal', 'scale': scale})
    write_json(os.path.join(d, 'Contents.json'), {'images': images, 'info': {'author': 'xcode', 'version': 1}})
    # Vorschau in den Design-Einstellungen (Flutter-Asset): das iPhone-Symbol klein.
    os.makedirs(PREVIEW, exist_ok=True)
    png = os.path.join(PREVIEW, f'{season}.png')
    run('rsvg-convert', '-w', '144', '-h', '144', ios_path, '-o', png)
    run('magick', png, '-alpha', 'remove', '-alpha', 'off', png)


def main():
    only_svg = '--svg' in sys.argv
    seasons = [a for a in sys.argv[1:] if not a.startswith('--')] or SEASONS
    os.makedirs(SVG_OUT, exist_ok=True)
    for season in seasons:
        ios_path = os.path.join(SVG_OUT, f'{season}.svg')
        mac_path = os.path.join(SVG_OUT, f'{season}_macos.svg')
        with open(ios_path, 'w', encoding='utf-8') as fh:
            fh.write(ios_svg(season))
        with open(mac_path, 'w', encoding='utf-8') as fh:
            fh.write(macos_svg(season))
        if not only_svg:
            render(season, ios_path, mac_path)
        print(season)


if __name__ == '__main__':
    main()
