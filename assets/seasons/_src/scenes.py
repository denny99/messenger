#!/usr/bin/env python3
"""Saison-Hintergründe für den Chat, im Stil der Sticker unter assets/stickers/_src.

Dicke dunkle Kontur, flache Pastellflächen, runde Formen, kleine weiße Glanzlichter. Das Motiv sitzt im unteren
Drittel bis zur Hälfte, oben bleibt ruhiger Himmel für die Chat-Blasen. Fallende Teilchen (Schnee, Blätter, Blüten,
Funken) zeichnet die App selbst; hier liegen nur wenige ruhende. Hell ist Tag, dunkel ist Nacht mit gedämpften Flächen.

Aufruf:
  python3 scenes.py <out_dir> [season ...]         schreibt <season>_<light|dark>_<portrait|landscape>.svg
  python3 scenes.py --mock <out_dir> [season ...]  schreibt chat_<season>_<light|dark>.svg (Hochformat mit Chat-Attrappe)

render.sh macht WebP daraus.
"""
import math
import os
import random
import sys

INK = '#2A211D'
SW = 4.5  # Konturbreite in logischen Pixeln
FORMATS = {'portrait': (390, 844), 'landscape': (1280, 800)}
SEASONS = ['newyear', 'winter', 'spring', 'easter', 'summer', 'autumn', 'halloween', 'christmas']

# Leuchtende Farben: bleiben auch nachts unverändert.
LIT = '#FFD86B'
SNOW = {  # hell, dunkel: dunkler Schnee bleibt bläulich-grau und blendet nicht
    'front': ('#FFFFFF', '#6F7C9A'),
    'back': ('#E4EEF8', '#55617F'),
    'cap': ('#FFFFFF', '#8D99B5'),
    'flake': ('#FFFFFF', '#A9B4CC'),
}


def n(v, d=1):
    s = f'{v:.{d}f}'
    if '.' in s:
        s = s.rstrip('0').rstrip('.')
    return '0' if s == '-0' else s


def rgb(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def mix(a, b, t):
    return '#' + ''.join(f'{round(x + (y - x) * t):02X}' for x, y in zip(rgb(a), rgb(b)))


class Ctx:
    """Eine Szene in einem Format und Modus: sammelt die SVG-Teile."""

    def __init__(self, season, fmt, dark):
        self.season, self.fmt, self.dark = season, fmt, dark
        self.w, self.h = FORMATS[fmt]
        self.wide = fmt == 'landscape'
        self.night = '#1C2442'
        self.parts = []
        self.uid = 0
        # Bezugslinie für das Motiv: etwas unter dem Bildrand, damit es tief sitzt und oben Himmel bleibt.
        self.gy = self.h + (24 if self.wide else 30)

    def r(self, name):
        """Zufall je Zweck, gleich für hell und dunkel, damit beide Fassungen dieselbe Lage haben."""
        return random.Random(f'{self.season}-{self.fmt}-{name}')

    def pick(self, portrait, landscape):
        return landscape if self.wide else portrait

    def c(self, light, dark=None, t=0.45):
        """Flächenfarbe: nachts zur Nachtfarbe hin gedämpft."""
        if not self.dark:
            return light
        return dark or mix(light, self.night, t)

    def snow(self, kind='cap'):
        light, dark = SNOW[kind]
        return dark if self.dark else light

    def nid(self, prefix):
        self.uid += 1
        return f'{prefix}{self.uid}'

    def add(self, s):
        self.parts.append(s)

    def svg(self):
        return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {self.w} {self.h}" '
                f'width="{self.w}" height="{self.h}">' + ''.join(self.parts) + '</svg>')


class Ob:
    """Eine Figur in eigenen Koordinaten: Ursprung unten in der Mitte, y nach oben negativ.

    Die Kontur bleibt bei jeder Größe gleich breit, weil sie durch die Skalierung geteilt wird.
    """

    def __init__(self, ctx, x, y, s=1.0, flip=False, rot=0.0, parent=None):
        self.ctx, self.x, self.y, self.s, self.flip, self.rot, self.parent = ctx, x, y, s, flip, rot, parent
        self.tot = s * (parent.tot if parent else 1.0)
        self.p = []

    def sub(self, x, y, s=1.0, flip=False, rot=0.0):
        return Ob(self.ctx, x, y, s, flip, rot, parent=self)

    def k(self, w=1.0):
        return SW * w / self.tot

    def _st(self, w):
        if not w:
            return ''
        return f' stroke="{INK}" stroke-width="{n(self.k(w), 2)}" stroke-linejoin="round" stroke-linecap="round"'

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
        """Linie ohne Kontur, Breite in eigenen Koordinaten."""
        self.p.append(f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{n(width, 2)}" '
                      f'stroke-linecap="round" stroke-linejoin="round"{extra}/>')

    def iline(self, d, color, width, w=0.8):
        """Linie mit dunkler Kontur (Stiele, Äste, Strahlen)."""
        self.stroke(d, INK, width + 2 * self.k(w))
        self.stroke(d, color, width)

    def blob(self, shapes, fill, w=1.0):
        """Vereinigung von Kreisen, Ellipsen und Rechtecken mit einer gemeinsamen Außenkontur."""
        ink, body = [], []
        for sh in shapes:
            kind = sh[0]
            if kind == 'c':
                _, cx, cy, r = sh
                geo = f'<circle cx="{n(cx)}" cy="{n(cy)}" r="{n(r)}"'
            elif kind == 'e':
                _, cx, cy, rx, ry, *rot = sh
                t = f' transform="rotate({n(rot[0])} {n(cx)} {n(cy)})"' if rot and rot[0] else ''
                geo = f'<ellipse cx="{n(cx)}" cy="{n(cy)}" rx="{n(rx)}" ry="{n(ry)}"{t}'
            else:
                _, x, y, ww, hh, *rx = sh
                r = f' rx="{n(rx[0])}"' if rx else ''
                geo = f'<rect x="{n(x)}" y="{n(y)}" width="{n(ww)}" height="{n(hh)}"{r}'
            ink.append(f'{geo} fill="{INK}" stroke="{INK}" stroke-width="{n(2 * self.k(w), 2)}" stroke-linejoin="round"/>')
            body.append(f'{geo} fill="{fill}"/>')
        self.p += ink + body

    def hi(self, cx, cy, rx, ry, rot=-30):
        """Kleines weißes Glanzlicht, nachts schwächer."""
        op = 0.3 if self.ctx.dark else 0.85
        self.ellipse(cx, cy, rx, ry, '#FFFFFF', w=0, rot=rot, extra=f' opacity="{op}"')

    def glow(self, cx, cy, r, color=LIT, op=0.25):
        if self.ctx.dark:
            self.circle(cx, cy, r, color, w=0, extra=f' opacity="{op}"')

    def done(self):
        t = f'translate({n(self.x)} {n(self.y)})'
        if self.rot:
            t += f' rotate({n(self.rot)})'
        if self.s != 1 or self.flip:
            t += f' scale({n(-self.s if self.flip else self.s, 3)} {n(self.s, 3)})'
        g = f'<g transform="{t}">' + ''.join(self.p) + '</g>'
        (self.parent.p if self.parent else self.ctx.parts).append(g)


# ---------------------------------------------------------------- Himmel und Boden

def sky(ctx, light, dark):
    top, bot = dark if ctx.dark else light
    ctx.add(f'<defs><linearGradient id="sky" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="0" y2="{n(ctx.h * 0.72)}">'
            f'<stop offset="0" stop-color="{top}"/><stop offset="1" stop-color="{bot}"/></linearGradient></defs>'
            f'<rect width="{ctx.w}" height="{ctx.h}" fill="url(#sky)"/>')


def wave(base, *terms):
    """Hügellinie als Summe von Sinuswellen mit festen Wellenlängen in Pixeln: im Querformat nicht gestreckt."""
    return lambda x: base + sum(a * math.sin(2 * math.pi * x / l + p) for a, l, p in terms)


def ground(ctx, fn, fill, step=5):
    W, H = ctx.w, ctx.h
    pts = ' L'.join(f'{x},{n(fn(x))}' for x in range(-20, W + 21, step))
    ctx.add(f'<path d="M{pts} L{W + 20},{H + 20} L-20,{H + 20} Z" fill="{fill}" stroke="{INK}" '
            f'stroke-width="{SW}" stroke-linejoin="round"/>')


def ground_marks(ctx, fn, kind, light, count, avoid=None):
    """Kleine Grasbüschel oder Schneewehen auf der vorderen Fläche, damit sie unten nicht leer wirkt."""
    r = ctx.r('marks')
    col = ctx.c(mix(light, INK, 0.14)) if kind == 'grass' else ctx.c('#DCE6F2', '#63708E')
    d = []
    for _ in range(count):
        x = r.uniform(16, ctx.w - 16)
        y = r.uniform(fn(x) + 46, ctx.h - 24)
        if avoid and avoid[0] < x < avoid[1]:
            continue
        if kind == 'grass':
            d.append(f'M{n(x - 6)},{n(y)} L{n(x - 4)},{n(y - 7)} M{n(x)},{n(y)} L{n(x)},{n(y - 10)} '
                     f'M{n(x + 6)},{n(y)} L{n(x + 4)},{n(y - 7)}')
        else:
            l = r.uniform(10, 18)
            d.append(f'M{n(x - l)},{n(y)} Q{n(x)},{n(y - l * 0.6)} {n(x + l)},{n(y)}')
    ctx.add(f'<path d="{" ".join(d)}" fill="none" stroke="{col}" stroke-width="3" stroke-linecap="round"/>')


def sun(ctx, x, y, r, color='#F7C548', rays=True, halo=False):
    o = Ob(ctx, x, y)
    if halo:
        o.circle(0, 0, r * 1.8, color, w=0, extra=' opacity="0.22"')
    if rays:
        for i in range(10):
            a = 2 * math.pi * i / 10 + 0.3
            c, s = math.cos(a), math.sin(a)
            o.iline(f'M{n(c * (r + 10))},{n(s * (r + 10))} L{n(c * (r + 19))},{n(s * (r + 19))}', color, 4.5, w=0.7)
    o.circle(0, 0, r, color)
    o.hi(-r * 0.42, -r * 0.42, r * 0.24, r * 0.13, rot=-45)
    o.done()


def arc_flags(c, a, via, b):
    """sweep- und large-arc-Flag für einen Kreisbogen von a nach b, der durch via geht."""
    ang = lambda p: math.atan2(p[1] - c[1], p[0] - c[0])
    ta, tv, tb = ang(a), ang(via), ang(b)
    tw = lambda t: (t - ta) % (2 * math.pi)
    if tw(tv) < tw(tb):
        return 1, 1 if tw(tb) > math.pi else 0
    return 0, 1 if 2 * math.pi - tw(tb) > math.pi else 0


def crescent_path(r):
    cx, cy, r2 = r * 0.55, -r * 0.38, r * 0.92
    d = math.hypot(cx, cy)
    a = (r * r - r2 * r2 + d * d) / (2 * d)
    h = math.sqrt(r * r - a * a)
    ux, uy = cx / d, cy / d
    px, py = a * ux, a * uy
    p1, p2 = (px - h * uy, py + h * ux), (px + h * uy, py - h * ux)
    s1, l1 = arc_flags((0, 0), p1, (-r * ux, -r * uy), p2)
    s2, l2 = arc_flags((cx, cy), p2, (cx - r2 * ux, cy - r2 * uy), p1)
    return (f'M{n(p1[0])},{n(p1[1])} A{n(r)},{n(r)} 0 {l1} {s1} {n(p2[0])},{n(p2[1])} '
            f'A{n(r2)},{n(r2)} 0 {l2} {s2} {n(p1[0])},{n(p1[1])} Z')


def moon(ctx, x, y, r, color='#F7E7A8', crescent=False):
    o = Ob(ctx, x, y)
    o.circle(0, 0, r * 1.75, color, w=0, extra=' opacity="0.1"')
    if crescent:
        o.path(crescent_path(r), color)
    else:
        o.circle(0, 0, r, color)
        spot = mix(color, '#B89A5A', 0.35)
        o.circle(-r * 0.32, -r * 0.18, r * 0.2, spot, w=0)
        o.circle(r * 0.3, r * 0.3, r * 0.13, spot, w=0)
        o.circle(r * 0.18, -r * 0.42, r * 0.09, spot, w=0)
    o.done()


def sparkle(ctx, x, y, r, color, w=0.5, parent=None):
    o = parent.sub(x, y) if parent else Ob(ctx, x, y)
    q = r * 0.2
    o.path(f'M0,{n(-r)} Q{n(q)},{n(-q)} {n(r)},0 Q{n(q)},{n(q)} 0,{n(r)} Q{n(-q)},{n(q)} {n(-r)},0 '
           f'Q{n(-q)},{n(-q)} 0,{n(-r)} Z', color, w=w)
    o.done()


def stars(ctx, count, y0, y1, color='#F3E6B0'):
    r = ctx.r('stars')
    for i in range(count):
        x, y = r.uniform(12, ctx.w - 12), r.uniform(y0, y1)
        if i % 4 == 0:
            sparkle(ctx, x, y, r.uniform(5, 7.5), color)
        else:
            ctx.add(f'<circle cx="{n(x)}" cy="{n(y)}" r="{n(r.uniform(1.3, 2.4))}" fill="{color}" opacity="0.75"/>')


def cloud(ctx, x, y, s=1.0, flip=False):
    o = Ob(ctx, x, y, s, flip=flip)
    o.blob([('c', -24, -12, 15), ('c', 0, -22, 22), ('c', 22, -13, 15), ('r', -40, -14, 80, 14, 7)], ctx.c('#FFFFFF'))
    o.hi(-6, -32, 7, 3.5, rot=-15)
    o.done()


def flakes(ctx, dots, crystals, y0, y1, avoid=()):
    """Wenige ruhende Schneeflocken; den fallenden Schnee zeichnet die App. avoid: freizuhaltende Rechtecke."""
    r = ctx.r('flakes')
    col = ctx.snow('flake')
    free = lambda x, y: not any(a <= x <= c and b <= y <= d for a, b, c, d in avoid)
    for _ in range(dots):
        x, y, rr = r.uniform(8, ctx.w - 8), r.uniform(y0, y1), r.uniform(2, 3.6)
        if free(x, y):
            ctx.add(f'<circle cx="{n(x)}" cy="{n(y)}" r="{n(rr)}" fill="{col}"/>')
    for _ in range(crystals):
        x, y, s = r.uniform(16, ctx.w - 16), r.uniform(y0, y1), r.uniform(6, 9)
        if not free(x, y):
            continue
        arms = ''.join(f'M{n(x)},{n(y)} l{n(s * c)},{n(s * d)} '
                       for c, d in [(1, 0), (-1, 0), (0.5, 0.87), (-0.5, -0.87), (0.5, -0.87), (-0.5, 0.87)])
        ctx.add(f'<path d="{arms}" stroke="{INK}" stroke-width="5" stroke-linecap="round"/>'
                f'<path d="{arms}" stroke="{col}" stroke-width="2.4" stroke-linecap="round"/>')


# ---------------------------------------------------------------- Pflanzen

def fir(ctx, x, y, s=1.0, snow=False, deco=False, green='#3FA34D'):
    o = Ob(ctx, x, y, s)
    o.rect(-6, -22, 12, 24, ctx.c('#8B5A3C'), rx=3)
    g = ctx.c(green)
    for dy, w, h in [(0, 62, 34), (-30, 50, 28), (-56, 38, 22)]:
        top, bot = -20 + dy - h, -20 + dy
        o.path(f'M0,{top} L{w / 2 + 6},{bot} Q0,{bot + 8} {-w / 2 - 6},{bot} Z', g)
        if snow:
            o.path(f'M0,{top + 2} L10,{top + 14} Q4,{top + 18} 0,{top + 13} Q-4,{top + 18} -10,{top + 14} Z',
                   ctx.snow('cap'), w=0)
    if deco:
        for bx, by, c in [(-20, -27, '#E5484D'), (15, -31, '#F7C548'), (-3, -45, '#5BB8E8'), (-14, -61, '#F7C548'),
                          (12, -64, '#E5484D'), (0, -84, '#B48BE0'), (24, -24, '#5BB8E8'), (-8, -26, '#B48BE0')]:
            o.glow(bx, by, 8, c, 0.3)
            o.circle(bx, by, 4.6, c, w=0.5)
            o.circle(bx - 1.4, by - 1.4, 1.3, '#FFFFFF', w=0, extra=' opacity="0.8"')
        o.glow(0, -104, 18, LIT, 0.3)
        star5(o, 0, -104, 12, '#F7C548')
    o.done()


def star5(o, cx, cy, r, fill, w=0.7):
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        rr = r if i % 2 == 0 else r * 0.48
        pts.append(f'{n(cx + rr * math.cos(a))},{n(cy + rr * math.sin(a))}')
    o.path('M' + ' L'.join(pts) + ' Z', fill, w=w)
    o.hi(cx - r * 0.15, cy - r * 0.35, r * 0.12, r * 0.08)


CROWN = [('c', 0, -96, 40), ('c', -32, -74, 30), ('c', 32, -76, 30), ('c', -14, -124, 28), ('c', 18, -118, 28)]


def round_tree(ctx, x, y, s=1.0, crown='#3FA34D', shade=None, flowers=None, trunk='#8B5A3C', flip=False):
    """Laubbaum mit runder Krone; flowers=(Blütenfarbe, Mittenfarbe) für die Kirschblüte."""
    o = Ob(ctx, x, y, s, flip=flip)
    o.path('M-8,2 Q-5,-30 -9,-62 L9,-62 Q5,-30 8,2 Z', ctx.c(trunk))
    o.iline('M3,-50 Q14,-58 18,-68', ctx.c(trunk), 4, w=0.7)
    o.blob(CROWN, ctx.c(crown))
    sh = ctx.c(shade or mix(crown, INK, 0.12))
    for cx, cy, r in [(-22, -68, 9), (26, -84, 8), (4, -104, 7), (-30, -96, 6), (14, -132, 6)]:
        o.circle(cx, cy, r, sh, w=0)
    if flowers:
        rnd = random.Random(f'flowers{x}')
        fc, mc = flowers
        for _, cx, cy, r in CROWN:
            for _ in range(4):
                a, d = rnd.uniform(0, 2 * math.pi), rnd.uniform(0, r * 0.8)
                fx, fy = cx + d * math.cos(a), cy + d * math.sin(a)
                for i in range(5):
                    b = i * 2 * math.pi / 5
                    o.circle(fx + 3.2 * math.cos(b), fy + 3.2 * math.sin(b), 2.6, ctx.c(fc), w=0)
                o.circle(fx, fy, 1.6, ctx.c(mc), w=0)
    o.hi(-24, -116, 10, 5.5, rot=-35)
    o.done()


def bare_tree(ctx, x, y, s=1.0, flip=False):
    o = Ob(ctx, x, y, s, flip=flip)
    col = ctx.c('#7A5A48')
    branches = [('M-4,-70 Q-30,-88 -46,-120', 7), ('M2,-96 Q28,-108 42,-138', 7), ('M-28,-94 Q-38,-104 -36,-120', 4.5),
                ('M28,-112 L50,-116', 4.5), ('M-2,-128 Q-8,-146 2,-162', 5), ('M-40,-110 L-58,-112', 4)]
    trunk = 'M-11,2 Q-6,-50 -8,-92 L-2,-134 L5,-132 Q3,-90 9,-50 Q11,-18 14,2 Z'
    for d, w in branches:
        o.stroke(d, INK, w + 2 * o.k(0.8))
    o.path(trunk, col)
    for d, w in branches:
        o.stroke(d, col, w)
    o.done()


def bush(ctx, x, y, s=1.0, fill='#4DB35A', snow=False, eggs=False):
    o = Ob(ctx, x, y, s)
    o.blob([('c', -24, -16, 18), ('c', 0, -26, 24), ('c', 24, -16, 18), ('r', -42, -16, 84, 18, 4)], ctx.c(fill))
    o.circle(-12, -20, 5, ctx.c(mix(fill, INK, 0.12)), w=0)
    o.circle(16, -12, 4, ctx.c(mix(fill, INK, 0.12)), w=0)
    if snow:
        o.path('M-36,-22 Q-30,-36 -18,-32 Q-8,-52 8,-46 Q24,-40 26,-30 Q38,-32 40,-22 Q30,-26 22,-24 Q10,-34 -4,-30 '
               'Q-18,-28 -24,-22 Q-30,-24 -36,-22 Z', ctx.snow('cap'), w=0.7)
    o.hi(-10, -38, 6, 3.5)
    o.done()


def tulip(ctx, x, y, s=1.0, color='#D93A3A', lean=0):
    o = Ob(ctx, x, y, s, rot=lean)
    o.iline('M0,0 Q3,-22 0,-42', ctx.c('#3FA34D'), 3.4, w=0.6)
    o.path('M1,-4 Q-15,-14 -12,-32 Q-2,-22 1,-10 Z', ctx.c('#4DB35A'), w=0.7)
    o.path('M-11,-60 L-5,-51 L0,-62 L5,-51 L11,-60 Q13,-42 0,-40 Q-13,-42 -11,-60 Z', ctx.c(color), w=0.8)
    o.hi(-5, -52, 1.8, 4, rot=10)
    o.done()


def daffodil(ctx, x, y, s=1.0, lean=0):
    o = Ob(ctx, x, y, s, rot=lean)
    o.iline('M0,0 Q-2,-24 0,-44', ctx.c('#3FA34D'), 3.4, w=0.6)
    o.path('M-1,-4 Q14,-16 12,-34 Q2,-22 -1,-10 Z', ctx.c('#4DB35A'), w=0.7)
    for i in range(6):
        a = i * math.pi / 3
        o.ellipse(8 * math.cos(a), -50 + 8 * math.sin(a), 7, 4.5, ctx.c('#FBE28A'), w=0.6, rot=math.degrees(a))
    o.circle(0, -50, 5.5, ctx.c('#F29E4C'), w=0.6)
    o.done()


def daisy(ctx, x, y, s=1.0, petal='#FFFFFF'):
    o = Ob(ctx, x, y, s)
    for i in range(7):
        a = i * 2 * math.pi / 7
        o.ellipse(5.5 * math.cos(a), -6 + 5.5 * math.sin(a), 4.2, 2.6, ctx.c(petal), w=0.45, rot=math.degrees(a))
    o.circle(0, -6, 3.2, ctx.c('#F7C548'), w=0.45)
    o.done()


def tuft(ctx, x, y, s=1.0, fill='#4DB35A'):
    o = Ob(ctx, x, y, s)
    o.path('M-12,2 L-8,-12 L-4,-2 L0,-18 L4,-2 L8,-12 L12,2 Z', ctx.c(fill), w=0.7)
    o.done()


def sunflower(ctx, x, y, s=1.0, lean=0):
    o = Ob(ctx, x, y, s, rot=lean)
    o.iline('M0,0 Q4,-40 0,-82', ctx.c('#3FA34D'), 4.5, w=0.6)
    o.path('M2,-30 Q22,-36 26,-54 Q8,-50 2,-38 Z', ctx.c('#4DB35A'), w=0.7)
    o.path('M0,-48 Q-20,-52 -24,-70 Q-6,-66 0,-56 Z', ctx.c('#4DB35A'), w=0.7)
    for i in range(12):
        a = i * math.pi / 6
        o.ellipse(17 * math.cos(a), -92 + 17 * math.sin(a), 9, 5, ctx.c('#F7C548'), w=0.6, rot=math.degrees(a))
    o.circle(0, -92, 12, ctx.c('#8B5A3C'), w=0.8)
    for dx, dy in [(-4, -96), (4, -94), (-2, -88), (5, -88), (0, -92)]:
        o.circle(dx, dy, 1.4, ctx.c('#5E3A22'), w=0)
    o.done()


def reeds(ctx, x0, x1, fn, seed='reeds'):
    r = ctx.r(seed)
    x = x0
    while x < x1:
        h = r.uniform(50, 80)
        o = Ob(ctx, x, fn(x) + 4, 1, rot=r.uniform(-6, 6))
        o.iline(f'M0,0 Q{n(r.uniform(-3, 3))},{n(-h / 2)} 0,{n(-h)}', ctx.c('#5E9A3E'), 2.6, w=0.5)
        if r.random() < 0.7:
            o.rect(-3.5, -h + 6, 7, 20, ctx.c('#8B5A3C'), w=0.6, rx=3.5)
        else:
            o.path(f'M0,{n(-h * 0.4)} Q10,{n(-h * 0.6)} 12,{n(-h * 0.8)} Q4,{n(-h * 0.62)} 0,{n(-h * 0.5)} Z',
                   ctx.c('#6FB24E'), w=0.5)
        o.done()
        x += r.uniform(9, 16)


def mushroom(ctx, x, y, s=1.0, lean=0):
    o = Ob(ctx, x, y, s, rot=lean)
    o.path('M-6,2 Q-7,-10 -5,-16 L5,-16 Q7,-10 6,2 Z', ctx.c('#F6EFE6'))
    o.path('M-19,-13 Q-19,-36 0,-36 Q19,-36 19,-13 Q0,-8 -19,-13 Z', ctx.c('#D93A3A'))
    for cx, cy, r in [(-8, -26, 3.2), (6, -29, 2.6), (12, -19, 2.2), (-13, -17, 2)]:
        o.circle(cx, cy, r, ctx.c('#FFFFFF'), w=0)
    o.done()


def leaf(ctx, x, y, s=1.0, color='#F29E4C', rot=0, parent=None):
    o = parent.sub(x, y, s, rot=rot) if parent else Ob(ctx, x, y, s, rot=rot)
    o.path('M0,-9 Q8,-3 0,9 Q-8,-3 0,-9 Z', ctx.c(color), w=0.55)
    o.stroke('M0,-6 L0,10', ctx.c(mix(color, INK, 0.35)), 1.4)
    o.done()


def petal(ctx, x, y, s=1.0, rot=0, color='#F4A6AE'):
    o = Ob(ctx, x, y, s, rot=rot)
    o.path('M0,-5 Q5,-2 0,5 Q-5,-2 0,-5 Z', ctx.c(color), w=0.45)
    o.done()


# ---------------------------------------------------------------- Häuser und Dinge

def cabin(ctx, x, y, s=1.0, lights=True, smoke=False):
    """Holzhütte mit verschneitem Dach; Ursprung unten in der Mitte."""
    o = Ob(ctx, x, y, s)
    X, Y = -60, -108
    win = LIT if ctx.dark else '#F7C548'
    o.glow(X + 34, Y + 62, 36, LIT, 0.28)
    if smoke:
        for cx, cy, r in [(X + 100, Y - 26, 6), (X + 110, Y - 44, 8.5), (X + 124, Y - 66, 11)]:
            o.circle(cx, cy, r, ctx.c('#FFFFFF', '#7E88A2'), w=0.6)
    o.rect(X + 88, Y - 10, 18, 34, ctx.c('#9A9AA6'), rx=3)
    o.rect(X, Y + 30, 120, 78, ctx.c('#C98B5E'), rx=6)
    o.stroke(f'M{X + 3},{Y + 52} H{X + 117} M{X + 3},{Y + 74} H{X + 117} M{X + 3},{Y + 92} H{X + 70}', ctx.c('#A86F47'), 3)
    o.rect(X + 18, Y + 48, 32, 28, win, rx=4)
    o.stroke(f'M{X + 34},{Y + 50} V{Y + 74} M{X + 20},{Y + 62} H{X + 48}', INK, 3)
    o.rect(X + 72, Y + 58, 30, 50, ctx.c('#8B5A3C'), rx=4)
    o.circle(X + 95, Y + 84, 3, win, w=0)
    o.path(f'M{X - 14},{Y + 34} L{X + 60},{Y - 14} L{X + 134},{Y + 34} Z', ctx.c('#D93A3A'))
    o.path(f'M{X - 16},{Y + 34} Q{X - 10},{Y + 22} {X + 4},{Y + 24} L{X + 60},{Y - 12} L{X + 116},{Y + 24} '
           f'Q{X + 130},{Y + 22} {X + 136},{Y + 34} Q{X + 120},{Y + 40} {X + 100},{Y + 33} Q{X + 80},{Y + 42} {X + 60},{Y + 33} '
           f'Q{X + 40},{Y + 42} {X + 20},{Y + 33} Q{X},{Y + 42} {X - 16},{Y + 34} Z', ctx.snow('cap'))
    if lights:
        for i, c in enumerate(['#E5484D', '#F7C548', '#3FA34D', '#5BB8E8'] * 3):
            cx, cy = X - 8 + i * 13, Y + 37 + (3 if i % 2 else 0)
            o.glow(cx, cy, 8, c, 0.35)
            o.circle(cx, cy, 4.2, c, w=0.45)
    o.done()


def snowman(ctx, x, y, s=1.0):
    o = Ob(ctx, x, y, s)
    body = ctx.snow('cap')
    arm = ctx.c('#8B5A3C')
    o.iline('M-20,-80 L-48,-100 M-40,-94 L-44,-108', arm, 3.4, w=0.6)
    o.iline('M20,-80 L46,-96 M38,-91 L48,-90', arm, 3.4, w=0.6)
    o.circle(0, -31, 33, body)
    o.circle(0, -82, 24, body)
    o.circle(0, -120, 18, body)
    for by in (-74, -88):
        o.circle(0, by, 3, INK, w=0)
    red = ctx.c('#D93A3A')
    o.path('M-18,-104 Q0,-96 18,-104 L18,-97 Q0,-88 -18,-97 Z', red, w=0.8)
    o.path('M7,-98 L13,-76 L22,-79 L17,-99 Z', red, w=0.8)
    o.circle(-6, -124, 2.6, INK, w=0)
    o.circle(6, -124, 2.6, INK, w=0)
    o.path('M0,-118 L20,-114 L0,-111 Z', ctx.c('#F29E4C'), w=0.6)
    for dx in (-6, -2, 2, 6):
        o.circle(dx, -108 + abs(dx) * -0.3, 1.2, INK, w=0)
    hat = ctx.c('#3B3F52')
    o.rect(-14, -162, 28, 26, hat, rx=3)
    o.rect(-14, -144, 28, 6, red, w=0)
    o.rect(-22, -140, 44, 7, hat, rx=3)
    o.hi(-14, -46, 8, 5)
    o.hi(-9, -128, 4, 2.5)
    o.done()


def pond(ctx, x, y, s=1.0):
    """Zugefrorener Teich mit Glanzstrichen."""
    o = Ob(ctx, x, y, s)
    o.ellipse(0, 0, 110, 24, ctx.c('#CFE8F5', '#56688C'))
    o.stroke('M-60,-6 L-30,-10 M-14,4 L22,-2 M40,-12 L58,-14', ctx.c('#FFFFFF', '#7F92B6'), 3)
    o.done()


def sled(ctx, x, y, s=1.0):
    o = Ob(ctx, x, y, s)
    o.iline('M-20,-14 V-2 M18,-14 V-2', ctx.c('#A86F47'), 3, w=0.6)
    o.rect(-32, -22, 64, 9, ctx.c('#C98B5E'), rx=3)
    o.iline('M-32,0 L30,0 Q42,0 42,-12', ctx.c('#D93A3A'), 4, w=0.7)
    o.done()


def gift(ctx, x, y, s=1.0, box='#5BB8E8', ribbon='#F7C548'):
    o = Ob(ctx, x, y, s)
    b, r = ctx.c(box), ctx.c(ribbon)
    o.rect(-14, -26, 28, 26, b, rx=3)
    o.rect(-16, -32, 32, 9, b, rx=2)
    o.rect(-3, -31, 6, 31, r, w=0)
    o.ellipse(-6, -36, 6, 4, r, w=0.6, rot=-25)
    o.ellipse(6, -36, 6, 4, r, w=0.6, rot=25)
    o.hi(-9, -27, 2.5, 1.5, rot=0)
    o.done()


def reindeer(o, nose=False):
    ctx = o.ctx
    fur, cream, antler = ctx.c('#B07A4E'), ctx.c('#F6EFE6'), ctx.c('#E3C08F')
    for d in ['M12,-22 L30,-12', 'M8,-20 L21,-5', 'M-12,-22 L-31,-15', 'M-8,-20 L-20,-6']:
        o.iline(d, fur, 5, w=0.7)
    o.iline('M-24,-60 Q-29,-72 -23,-81 M-27,-70 L-35,-74 M-18,-61 Q-13,-71 -6,-74', antler, 2.6, w=0.6)
    o.blob([('e', 0, -26, 24, 12), ('e', -15, -41, 6, 15, 35), ('e', -26, -56, 11, 7, -15), ('e', -35, -52, 6, 5)], fur)
    o.ellipse(-2, -20, 14, 4, cream, w=0)
    o.circle(24, -32, 4.5, cream, w=0.6)
    o.ellipse(-17, -63, 5, 2.6, fur, w=0.6, rot=-35)
    o.circle(-27, -58, 1.8, INK, w=0)
    if nose:
        o.glow(-41, -52, 9, '#E5484D', 0.35)
        o.circle(-41, -52, 4, '#E5484D', w=0.5)
    else:
        o.circle(-40, -52, 2.6, INK, w=0)


def sleigh(ctx, x, y, s=1.0):
    """Weihnachtsmann im Schlitten, zwei Rentiere davor; fliegt nach links."""
    o = Ob(ctx, x, y, s)
    red, white, skin, gold = ctx.c('#D93A3A'), ctx.c('#FFFFFF', '#C9CEDC'), ctx.c('#F6D3B3'), ctx.c('#F7C548')
    o.stroke('M-16,-50 Q-62,-40 -92,-46 M-92,-46 Q-128,-44 -154,-52', INK, 1.8)
    for dx, dy, nose in [(-98, -14, False), (-162, -22, True)]:
        r = o.sub(dx, dy)
        reindeer(r, nose)
        r.done()
    o.blob([('c', 22, -50, 15), ('c', 33, -42, 11)], ctx.c('#A86F47'))
    o.stroke('M14,-62 Q20,-58 28,-62', INK, 2)
    o.circle(0, -46, 16, red)
    o.circle(-3, -70, 11.5, skin)
    o.path('M-15,-68 Q-16,-52 -3,-49 Q10,-52 9,-68 Q4,-62 -3,-64 Q-10,-62 -15,-68 Z', white, w=0.8)
    o.path('M-13,-78 Q-6,-98 12,-95 Q21,-92 23,-83 L15,-81 Q3,-87 -13,-78 Z', red)
    o.rect(-16, -83, 27, 8, white, w=0.6, rx=4)
    o.circle(23, -82, 4.6, white, w=0.7)
    o.circle(-8, -70, 1.7, INK, w=0)
    o.circle(-12, -65.5, 2.4, ctx.c('#F4A6AE'), w=0, extra=' opacity="0.8"')
    o.iline('M-8,-48 L-18,-50', red, 6, w=0.7)
    o.path('M-34,-36 Q-38,-30 -34,-10 L32,-10 Q40,-10 40,-20 L40,-42 Q40,-48 33,-46 Q20,-34 -34,-36 Z', red)
    o.stroke('M-32,-28 Q0,-24 34,-36', gold, 3)
    o.iline('M-24,-10 V0 M24,-10 V0', gold, 3, w=0.6)
    o.iline('M-46,-12 Q-52,0 -40,1 L36,1', gold, 3.5, w=0.7)
    o.hi(-26, -30, 4, 2, rot=-10)
    o.done()
    sp = Ob(ctx, x, y, s)
    for dx, dy, r in [(58, -30, 5), (78, -22, 3.6), (96, -12, 4.4), (116, -4, 3)]:
        sparkle(ctx, dx, dy, r * 1.3, '#F7C548', w=0.5, parent=sp)
    sp.done()


# ---------------------------------------------------------------- Ostern

EGG = 'M0,-50 C14,-50 21,-30 21,-18 C21,-6 12,0 0,0 C-12,0 -21,-6 -21,-18 C-21,-30 -14,-50 0,-50 Z'


def egg(ctx, x, y, s=1.0, base='#F4A6AE', accent='#FFFFFF', pattern='zigzag', rot=0, parent=None):
    o = parent.sub(x, y, s, rot=rot) if parent else Ob(ctx, x, y, s, rot=rot)
    cid = ctx.nid('egg')
    o.p.append(f'<clipPath id="{cid}"><path d="{EGG}"/></clipPath>')
    o.path(EGG, ctx.c(base), w=0)
    a = ctx.c(accent)
    if pattern == 'zigzag':
        pat = (f'<path d="M-24,-24 L-16,-30 L-8,-24 L0,-30 L8,-24 L16,-30 L24,-24" fill="none" stroke="{a}" '
               f'stroke-width="5" stroke-linejoin="round"/>'
               f'<path d="M-24,-12 H24" stroke="{a}" stroke-width="3"/>')
    elif pattern == 'stripes':
        pat = f'<path d="M-24,-34 H24 M-24,-16 H24" stroke="{a}" stroke-width="6"/>'
    elif pattern == 'wave':
        pat = (f'<path d="M-24,-22 Q-18,-30 -12,-22 T0,-22 T12,-22 T24,-22" fill="none" stroke="{a}" stroke-width="5"/>'
               f'<circle cx="0" cy="-38" r="3" fill="{a}"/>')
    else:
        pat = ''.join(f'<circle cx="{cx}" cy="{cy}" r="3.4" fill="{a}"/>'
                      for cx, cy in [(-9, -36), (5, -40), (-12, -20), (2, -24), (13, -22), (-5, -8), (9, -8)])
    o.p.append(f'<g clip-path="url(#{cid})">{pat}</g>')
    o.path(EGG, 'none')
    o.hi(-9, -36, 3.5, 7, rot=20)
    o.done()


EGG_LOOKS = [('#F4A6AE', '#FFFFFF', 'zigzag'), ('#5BB8E8', '#F7C548', 'stripes'), ('#B48BE0', '#FFFFFF', 'dots'),
             ('#7BC67B', '#FBE28A', 'wave'), ('#F7C548', '#E5484D', 'zigzag'), ('#F29E4C', '#FFFFFF', 'dots')]


def egg_tree(ctx, x, y, s=1.0):
    """Osterstrauch: kleiner Baum mit frischem Grün und angehängten Eiern."""
    round_tree(ctx, x, y, s, crown='#7BC67B', shade='#63AE63')
    o = Ob(ctx, x, y, s)
    for i, (ex, ey) in enumerate([(-40, -60), (-10, -66), (30, -62), (-30, -88), (44, -86), (8, -98)]):
        b, a, p = EGG_LOOKS[i % len(EGG_LOOKS)]
        o.stroke(f'M{ex},{ey - 12} V{ey - 2}', INK, 1.6)
        egg(ctx, ex, ey + 14, 0.32, b, a, p, parent=o)
    o.done()


def chick(ctx, x, y, s=1.0, flip=False, shell=False):
    o = Ob(ctx, x, y, s, flip=flip)
    yel = ctx.c('#FFD95E')
    o.iline('M-5,-2 L-7,4 M5,-2 L7,4', ctx.c('#F29E4C'), 2.4, w=0.5)
    o.blob([('c', 0, -19, 19), ('c', 6, -41, 13)], yel)
    o.stroke('M5,-53 Q2,-62 -3,-60 M8,-53 Q10,-62 15,-60', INK, 2.2)
    o.path('M18,-44 L28,-40 L18,-35 Z', ctx.c('#F29E4C'), w=0.6)
    o.circle(11, -44, 2.5, INK, w=0)
    o.circle(11.8, -44.8, 0.8, '#FFFFFF', w=0)
    o.circle(8, -36, 3, ctx.c('#F4A6AE'), w=0, extra=' opacity="0.8"')
    o.path('M-13,-24 Q-4,-12 7,-21 Q-2,-26 -13,-24 Z', ctx.c('#F7C548'), w=0.6)
    if shell:
        o.path('M-22,-12 L-16,-19 L-10,-12 L-4,-19 L2,-12 L8,-19 L14,-12 L20,-19 L23,-12 Q22,4 0,4 Q-22,4 -22,-12 Z',
               ctx.c('#F6EFE6'), w=0.8)
    o.hi(-7, -28, 4, 6)
    o.done()


def bunny(ctx, x, y, s=1.0):
    """Sitzender Osterhase von vorn."""
    o = Ob(ctx, x, y, s)
    fur, inner, cream = ctx.c('#D9C7B3'), ctx.c('#F4A6AE'), ctx.c('#F6EFE6')
    o.ellipse(-12, -116, 9, 28, fur, rot=-12)
    o.ellipse(12, -116, 9, 28, fur, rot=12)
    o.ellipse(-12, -114, 4, 19, inner, w=0, rot=-12)
    o.ellipse(12, -114, 4, 19, inner, w=0, rot=12)
    o.ellipse(0, -36, 32, 36, fur)
    o.ellipse(0, -30, 18, 22, cream, w=0)
    o.ellipse(-18, -5, 13, 7, fur)
    o.ellipse(18, -5, 13, 7, fur)
    o.circle(0, -82, 25, fur)
    o.ellipse(-10, -46, 7, 9, fur, w=0.8)
    o.ellipse(10, -46, 7, 9, fur, w=0.8)
    for ex in (-9, 9):
        o.circle(ex, -86, 3.3, INK, w=0)
        o.circle(ex - 1, -87.2, 1.1, '#FFFFFF', w=0)
    o.path('M-3.5,-77 L3.5,-77 L0,-73 Z', inner, w=0.4)
    o.stroke('M0,-73 Q-2,-69 -6,-70 M0,-73 Q2,-69 6,-70', INK, 1.5)
    o.circle(-15, -76, 4, inner, w=0, extra=' opacity="0.7"')
    o.circle(15, -76, 4, inner, w=0, extra=' opacity="0.7"')
    o.hi(-12, -96, 6, 3.5)
    o.hi(-16, -56, 5, 8, rot=-20)
    o.done()


# ---------------------------------------------------------------- Sommer

def sailboat(ctx, x, y, s=1.0, flip=False):
    o = Ob(ctx, x, y, s, flip=flip)
    o.iline('M0,-14 V-100', ctx.c('#8B5A3C'), 3.4, w=0.6)
    o.path('M0,-98 L-10,-94 L0,-90 Z', ctx.c('#D93A3A'), w=0.5)
    o.path('M5,-94 L5,-22 Q30,-26 50,-22 Q36,-58 5,-94 Z', ctx.c('#FFFFFF', '#B9C0D2'))
    o.path('M-5,-84 L-5,-24 Q-24,-26 -38,-24 Q-28,-54 -5,-84 Z', ctx.c('#F6EFE6', '#ADA89F'))
    o.stroke('M12,-60 Q22,-50 26,-36', ctx.c('#F4A6AE'), 3)
    o.path('M-44,-18 L46,-18 Q42,-2 30,0 L-30,0 Q-40,-4 -44,-18 Z', ctx.c('#D93A3A'))
    o.stroke('M-40,-11 L42,-11', ctx.c('#FFFFFF'), 3)
    o.hi(12, -78, 2.5, 7, rot=0)
    o.done()


def gull(ctx, x, y, s=1.0, flip=False):
    o = Ob(ctx, x, y, s, flip=flip)
    o.iline('M-13,0 Q-7,-8 0,-1 Q7,-9 14,-2', ctx.c('#FFFFFF'), 3.2, w=0.6)
    o.done()


def jetty(ctx, x0, x1, y):
    o = Ob(ctx, 0, y)
    post = ctx.c('#8B5A3C')
    for px in range(int(x0) + 14, int(x1), 40):
        o.rect(px - 4, -2, 8, 30, post, rx=2)
    o.rect(x0, -10, x1 - x0, 12, ctx.c('#C98B5E'), rx=3)
    o.stroke(' '.join(f'M{px},-8 V0' for px in range(int(x0) + 20, int(x1) - 4, 16)), ctx.c('#A86F47'), 2)
    o.rect(x1 - 10, -36, 7, 30, post, rx=2)
    o.glow(x1 - 6.5, -40, 12, LIT, 0.3)
    o.circle(x1 - 6.5, -40, 5, LIT if ctx.dark else '#F7C548', w=0.6)
    o.done()


def firefly(ctx, x, y):
    ctx.add(f'<circle cx="{n(x)}" cy="{n(y)}" r="9" fill="{LIT}" opacity="0.22"/>'
            f'<circle cx="{n(x)}" cy="{n(y)}" r="2.8" fill="#FFF1A8"/>')


# ---------------------------------------------------------------- Herbst

def hedgehog(ctx, x, y, s=1.0, flip=False):
    o = Ob(ctx, x, y, s, flip=flip)
    pts = []
    for i in range(15):
        a = math.pi + i * (math.pi * 0.86) / 14
        r = 30 if i % 2 == 0 else 22
        pts.append(f'{n(r * math.cos(a) * 1.05)},{n(r * math.sin(a) * 0.9)}')
    o.path('M' + ' L'.join(pts) + ' L18,0 Z', ctx.c('#8B5A3C'))
    o.path('M8,-2 Q10,-22 24,-18 Q32,-14 40,-6 Q30,2 8,-2 Z', ctx.c('#E8C9A0'))
    o.circle(40, -6, 3.2, INK, w=0)
    o.circle(25, -13, 2.2, INK, w=0)
    o.circle(20, -7, 3, ctx.c('#F4A6AE'), w=0, extra=' opacity="0.7"')
    o.done()


def leaf_pile(ctx, x, y, s=1.0):
    r = ctx.r(f'pile{x}')
    o = Ob(ctx, x, y, s)
    cols = ['#F29E4C', '#D93A3A', '#F7C548', '#E8863A']
    for i in range(16):
        a = r.uniform(math.pi * 1.05, math.pi * 1.95)
        d = r.uniform(0.2, 1.0)
        leaf(ctx, 34 * d * math.cos(a), 18 * d * math.sin(a) - 4, 1.1, cols[i % 4], rot=r.uniform(-90, 90), parent=o)
    o.done()


def fence(ctx, x0, x1, fn, step=36):
    wood = ctx.c('#B07A4E')
    xs = list(range(int(x0), int(x1) + 1, step))
    o = Ob(ctx, 0, 0)
    for h in (30, 14):
        d = 'M' + ' L'.join(f'{x},{n(fn(x) + 4 - h)}' for x in xs)
        o.iline(d, wood, 6, w=0.8)
    for x in xs:
        y = fn(x) + 4
        o.path(f'M{x - 5},{n(y + 2)} L{x - 5},{n(y - 40)} L{x},{n(y - 46)} L{x + 5},{n(y - 40)} L{x + 5},{n(y + 2)} Z', wood)
    o.done()


def birds(ctx, x, y, count, s=1.0, color=INK):
    o = Ob(ctx, x, y, s)
    for i in range(count):
        side = 1 if i % 2 else -1
        dx, dy = side * ((i + 1) // 2) * 16, ((i + 1) // 2) * 10
        o.stroke(f'M{dx - 7},{dy - 3} Q{dx - 3},{dy - 5} {dx},{dy} Q{dx + 3},{dy - 5} {dx + 7},{dy - 3}', color, 2.2)
    o.done()


# ---------------------------------------------------------------- Halloween

def spooky_house(ctx, x, y, s=1.0):
    o = Ob(ctx, x, y, s)
    win = LIT if ctx.dark else '#F7C548'
    o.glow(-24, -72, 30, LIT, 0.25)
    o.glow(27, -72, 28, LIT, 0.25)
    o.path('M20,-138 L23,-178 L38,-176 L35,-132 Z', ctx.c('#8E7FA8'))
    o.path('M-48,2 L-52,-104 L50,-98 L46,2 Z', ctx.c('#A898C2'))
    o.path('M-66,-100 L-8,-176 L64,-96 Q0,-110 -66,-100 Z', ctx.c('#5E4B7A'))
    o.circle(-6, -130, 11, win)
    o.stroke('M-6,-140 V-120 M-16,-130 H4', INK, 2.6)
    o.path('M-38,-86 L-12,-88 L-11,-60 L-37,-58 Z', win)
    o.stroke('M-24.5,-87 V-59 M-37.5,-72 H-11.5', INK, 2.6)
    o.path('M14,-84 L38,-82 L37,-58 L14,-59 Z', win)
    o.stroke('M26,-83 V-58', INK, 2.6)
    o.path('M-8,2 L-8,-30 Q2,-44 12,-30 L12,2 Z', ctx.c('#6B4A3A'))
    o.circle(7, -14, 2, win, w=0)
    o.stroke('M-50,-30 L-44,-26 M-48,-48 L-42,-46 M40,-20 L46,-24', ctx.c('#7F6F9C'), 2.6)
    o.done()


def pumpkin(ctx, x, y, s=1.0, face=True):
    o = Ob(ctx, x, y, s)
    org = ctx.c('#F29E4C', t=0.3)
    o.glow(0, -24, 40, '#FFB347', 0.2)
    o.iline('M0,-42 Q1,-52 8,-56', ctx.c('#5E8A3A'), 5, w=0.7)
    o.blob([('e', -15, -22, 17, 22), ('e', 15, -22, 17, 22), ('e', 0, -23, 19, 24)], org)
    o.stroke('M-7,-44 Q-15,-22 -7,-1 M7,-44 Q15,-22 7,-1', INK, o.k(0.45))
    if face:
        fc = LIT if ctx.dark else '#6B3A1E'
        o.path('M-17,-24 Q-11,-36 -5,-24 Q-11,-21 -17,-24 Z', fc, w=0.4)
        o.path('M5,-24 Q11,-36 17,-24 Q11,-21 5,-24 Z', fc, w=0.4)
        o.path('M-15,-16 Q0,-2 15,-16 Q8,-12 3,-14 L3,-10 L-3,-10 L-3,-14 Q-8,-12 -15,-16 Z', fc, w=0.4)
    o.hi(-22, -32, 3, 6, rot=15)
    o.done()


def ghost(ctx, x, y, s=1.0):
    o = Ob(ctx, x, y, s)
    body = ctx.c('#FFFFFF', '#D6D2E6')
    o.glow(0, -24, 40, '#E8E4FF', 0.12)
    o.path('M-26,10 Q-30,-40 0,-46 Q30,-40 26,10 Q20,3 14,12 Q8,3 0,12 Q-8,3 -14,12 Q-20,3 -26,10 Z', body)
    o.path('M-24,-12 Q-38,-18 -40,-6 Q-34,-4 -26,-4 Z', body, w=0.8)
    o.ellipse(-8, -22, 3.2, 4.4, INK, w=0)
    o.ellipse(8, -22, 3.2, 4.4, INK, w=0)
    o.circle(-7, -23.5, 1, '#FFFFFF', w=0)
    o.circle(9, -23.5, 1, '#FFFFFF', w=0)
    o.ellipse(0, -11, 4, 3, INK, w=0)
    o.circle(-15, -14, 3.6, ctx.c('#F4A6AE'), w=0, extra=' opacity="0.8"')
    o.circle(15, -14, 3.6, ctx.c('#F4A6AE'), w=0, extra=' opacity="0.8"')
    o.hi(-12, -36, 6, 3.5)
    o.done()


def bat(ctx, x, y, s=1.0, flip=False, rot=0):
    o = Ob(ctx, x, y, s, flip=flip, rot=rot)
    col = ctx.c('#5A4870', '#3E3152')
    wing = 'M0,-4 Q-8,-14 -24,-10 Q-19,-4 -18,3 Q-14,-1 -10,4 Q-6,0 -2,5 Z'
    o.path(wing, col, w=0.7)
    o.p.append(f'<g transform="scale(-1 1)"><path d="{wing}" fill="{col}"{o._st(0.7)}/></g>')
    o.blob([('e', 0, 0, 6, 8), ('c', 0, -9, 5.5)], col, w=0.7)
    o.path('M-4,-12 L-5,-19 L-1,-14 Z M4,-12 L5,-19 L1,-14 Z', col, w=0.5)
    o.circle(-2, -9, 1.2, LIT if ctx.dark else '#FFFFFF', w=0)
    o.circle(2, -9, 1.2, LIT if ctx.dark else '#FFFFFF', w=0)
    o.done()


def pickets(ctx, x0, x1, fn):
    col = ctx.c('#F6EFE6', t=0.55)
    o = Ob(ctx, 0, 0)
    xs = list(range(int(x0), int(x1) + 1, 18))
    for h in (28, 12):
        o.iline('M' + ' L'.join(f'{x},{n(fn(x) + 4 - h)}' for x in xs), col, 5, w=0.7)
    for i, x in enumerate(xs):
        y = fn(x) + 4
        tilt = (-4, 2, -1, 3, 0)[i % 5]
        o.path(f'M{x - 5},{n(y + 2)} L{x - 5 + tilt * 0.3},{n(y - 36)} L{x + tilt},{n(y - 44)} L{x + 5 + tilt * 0.3},{n(y - 36)} '
               f'L{x + 5},{n(y + 2)} Z', col, w=0.8)
    o.done()


# ---------------------------------------------------------------- Silvester

def building(ctx, x, base, w, h, color, roof, windows, rnd):
    o = Ob(ctx, x, base)
    col = ctx.c(color, t=0.5)
    if roof == 'gable':
        o.path(f'M{-w / 2 - 4},{n(-h + 2)} L0,{n(-h - w * 0.45)} L{w / 2 + 4},{n(-h + 2)} Z', ctx.c('#D98B6B', t=0.5))
    elif roof == 'step':
        q = w / 6
        o.path(f'M{-w / 2},{n(-h)} V{n(-h - 10)} H{n(-w / 2 + q)} V{n(-h - 20)} H{n(-q)} V{n(-h - 30)} H{n(q)} '
               f'V{n(-h - 20)} H{n(w / 2 - q)} V{n(-h - 10)} H{w / 2} V{n(-h)} Z', col)
    o.rect(-w / 2, -h, w, h + 4, col, rx=2)
    lit, dim = (LIT if ctx.dark else '#F7C548'), (mix(col, INK, 0.3) if ctx.dark else mix(color, '#FFFFFF', 0.55))
    cols = max(1, int((w - 10) // 14))
    x0 = -((cols - 1) * 14) / 2
    yy = -h + 12
    while yy < -18:
        for i in range(cols):
            on = rnd.random() < (0.5 if ctx.dark else 0.25)
            o.rect(x0 + i * 14 - 3.5, yy, 7, 9, lit if on else dim, w=0, rx=1.5)
        yy += 17
    if windows == 'door':
        o.rect(-6, -16, 12, 18, ctx.c('#8B5A3C', t=0.5), w=0.6, rx=2)
    o.done()


def tv_tower(ctx, x, base, h):
    o = Ob(ctx, x, base)
    grey = ctx.c('#C9CED8', t=0.5)
    o.path(f'M-10,4 L-5,{n(-h * 0.72)} L5,{n(-h * 0.72)} L10,4 Z', grey)
    o.rect(-3, -h, 6, h * 0.2, ctx.c('#FFFFFF', t=0.5), rx=2)
    for i in range(3):
        o.rect(-3, -h + 6 + i * h * 0.06, 6, h * 0.03, ctx.c('#E5484D', t=0.5), w=0)
    o.circle(0, -h * 0.75, 22, grey)
    o.rect(-22, -h * 0.75 - 3, 44, 7, ctx.c('#B48BE0', t=0.5), w=0.6)
    lit = LIT if ctx.dark else '#F7C548'
    for i in range(-2, 3):
        o.rect(i * 7 - 2, -h * 0.75 - 1.5, 4, 4, lit, w=0)
    o.circle(0, -h + 2, 4, '#E5484D', w=0.5)
    o.glow(0, -h + 2, 10, '#E5484D', 0.35)
    o.hi(-8, -h * 0.75 - 10, 5, 3)
    o.done()


def church(ctx, x, base, s=1.0):
    o = Ob(ctx, x, base, s)
    wall = ctx.c('#F3D3B8', t=0.5)
    o.path('M-20,-110 L0,-190 L20,-110 Z', ctx.c('#5FA67A', t=0.5))
    o.stroke('M0,-190 V-206 M-6,-200 H6', INK, 3)
    o.rect(-20, -112, 40, 116, wall, rx=2)
    o.circle(0, -90, 10, ctx.c('#FFFFFF', t=0.5), w=0.7)
    o.stroke('M0,-90 V-96 M0,-90 L4,-88', INK, 1.8)
    lit = LIT if ctx.dark else '#F7C548'
    o.path('M-6,-56 Q0,-68 6,-56 V-40 H-6 Z', lit, w=0.6)
    o.path('M-8,4 V-14 Q0,-24 8,-14 V4 Z', ctx.c('#8B5A3C', t=0.5), w=0.7)
    o.done()


def skyline(ctx, base, tower_x, church_x, tower_h):
    rnd = ctx.r('skyline')
    pal = ['#B9C4E4', '#D7C5EA', '#F3D3B8', '#C9E0D8', '#F0C7CF', '#E8DDB5']
    W = ctx.w
    x = -16 + rnd.uniform(0, 20)
    while x < W + 30:
        w = rnd.choice([42, 48, 56, 64])
        if abs(x + w / 2 - church_x) > 40:
            building(ctx, x + w / 2, base - 6, w, rnd.uniform(118, 178), mix(rnd.choice(pal), '#8A90B8', 0.25),
                     rnd.choice(['flat', 'flat', 'step']), '', rnd)
        x += w + rnd.choice([2, 8, 14])
    tv_tower(ctx, tower_x, base, tower_h)
    church(ctx, church_x, base, 0.95)
    x = -10 + rnd.uniform(0, 30)
    while x < W + 30:
        w = rnd.choice([40, 46, 52, 60])
        if abs(x + w / 2 - church_x) > 34:
            building(ctx, x + w / 2, base, w, rnd.uniform(60, 104), rnd.choice(pal),
                     rnd.choice(['gable', 'gable', 'flat', 'step']), 'door', rnd)
        x += w + rnd.uniform(18, 46)


def burst(ctx, x, y, r, c1, c2, rays=12, rot=0):
    o = Ob(ctx, x, y, rot=rot)
    o.stroke(f'M0,{n(r + 14)} Q-6,{n(r + 40)} 2,{n(r + 70)} Q8,{n(r + 96)} 0,{n(r + 120)}', c1, 2.4,
             extra=' stroke-dasharray="2 9" opacity="0.8"')
    for i in range(rays):
        a = 2 * math.pi * i / rays
        lng = i % 2 == 0
        r0, r1 = r * 0.34, r * (1 if lng else 0.7)
        c, s = math.cos(a), math.sin(a)
        o.iline(f'M{n(c * r0)},{n(s * r0)} L{n(c * r1)},{n(s * r1)}', c1 if lng else c2, 3.8, w=0.6)
        if lng:
            o.circle(c * (r1 + 8), s * (r1 + 8), 3.6, c2, w=0.5)
    o.circle(0, 0, r * 0.15, '#FFFFFF' if not ctx.dark else LIT, w=0.6)
    o.done()


def confetti(ctx, count, y0, y1):
    r = ctx.r('confetti')
    cols = ['#F7C548', '#F4A6AE', '#5BB8E8', '#7BC67B', '#B48BE0', '#E5484D']
    for i in range(count):
        o = Ob(ctx, r.uniform(10, ctx.w - 10), r.uniform(y0, y1), rot=r.uniform(0, 180))
        o.rect(-2.5, -5, 5, 10, cols[i % len(cols)], w=0.4, rx=1.5)
        o.done()


def rocket(ctx, x, y, s=1.0):
    o = Ob(ctx, x, y, s, rot=-8)
    o.iline('M0,0 V-34', ctx.c('#A86F47'), 2.4, w=0.5)
    o.rect(-5, -58, 10, 24, ctx.c('#E5484D'), rx=2)
    o.path('M-6,-58 L0,-70 L6,-58 Z', ctx.c('#F7C548'), w=0.7)
    o.rect(-5, -48, 10, 4, ctx.c('#FFFFFF'), w=0)
    o.done()


# ---------------------------------------------------------------- Szenen

def christmas(ctx, winter=False):
    W, H, P = ctx.w, ctx.gy, ctx.pick
    if winter:
        ctx.night = '#1B2542'
        sky(ctx, ('#BFDDF3', '#EEF6FC'), ('#16213B', '#2E3D66'))
    else:
        sky(ctx, ('#CFE3F5', '#F1F7FC'), ('#18203A', '#34406A'))
    if ctx.dark:
        stars(ctx, P(12, 26), 40, H * 0.5)
        moon(ctx, P(305, 1090), P(124, 118), P(26, 30), crescent=winter)
    else:
        if winter:
            sun(ctx, P(310, 1090), P(122, 116), P(22, 26), color='#F9D96E')
        cloud(ctx, P(78, 250), P(170, 150), P(0.95, 1.15))
        if ctx.wide:
            cloud(ctx, 760, 230, 0.8, flip=True)
    sx, sy, ss = P(272, 930), P(H - 418, H - 440), P(0.78, 1.0)
    avoid = [] if winter else [(sx - 200 * ss, sy - 110 * ss, sx + 130 * ss, sy + 16)]
    flakes(ctx, P(10, 22), P(4, 8), H * 0.3, H * 0.62, avoid)
    back = wave(H - 262, (18, 520, 0.5), (7, 210, 1.3))
    ground(ctx, back, ctx.snow('back'))
    firs = P([(44, 0.9), (318, 0.75), (354, 1.05)] if not winter else [(40, 1.0), (98, 0.72), (356, 0.9)],
             [(60, 0.95), (132, 0.72), (560, 0.8), (884, 0.92), (946, 0.7), (1180, 1.05), (1240, 0.8)] if not winter else
             [(70, 1.0), (140, 0.74), (690, 0.86), (752, 0.66), (1080, 0.95), (1150, 0.75), (1230, 1.0)])
    for fx, fs in firs:
        fir(ctx, fx, back(fx) + 4, fs, snow=True)
    cx = P(186 if not winter else 236, 380 if not winter else 420)
    cabin(ctx, cx, back(cx) + 10, P(1.0, 1.1), lights=not winter, smoke=winter)
    if not winter:
        sleigh(ctx, sx, sy, ss)
    front = wave(H - 190, (20, 600, 2.0), (6, 180, 0.2))
    ground(ctx, front, ctx.snow('front'))
    ground_marks(ctx, front, 'snow', '', P(9, 22))
    if winter:
        if ctx.wide:
            pond(ctx, 560, front(560) + 50)
        sx = P(108, 830)
        snowman(ctx, sx, front(sx) + 6, P(0.95, 1.05))
        sled(ctx, P(300, 960), front(P(300, 960)) + 4, 0.9)
        for bx, bs in P([(360, 0.8)], [(1200, 0.9), (620, 0.75)]):
            bush(ctx, bx, front(bx) + 4, bs, fill='#3FA34D', snow=True)
        if ctx.wide:
            fir(ctx, 30, front(30) + 6, 1.15, snow=True)
    else:
        tx = P(312, 720)
        fir(ctx, tx, front(tx) + 4, P(0.95, 1.1), deco=True)
        for gx, gs, b, rb in [(-42, 0.8, '#5BB8E8', '#F7C548'), (40, 0.9, '#E5484D', '#FFFFFF'), (66, 0.65, '#B48BE0', '#F7C548')]:
            gift(ctx, tx + gx, front(tx + gx) + 6, gs, b, rb)
        fir(ctx, P(32, 44), front(P(32, 44)) + 6, 1.15, snow=True)
        if ctx.wide:
            fir(ctx, 1150, front(1150) + 6, 1.0, snow=True)
            snowman(ctx, 1010, front(1010) + 6, 0.85)
            bush(ctx, 230, front(230) + 4, 0.8, fill='#3FA34D', snow=True)


def winter(ctx):
    christmas(ctx, winter=True)


def newyear(ctx):
    W, H, P = ctx.w, ctx.gy, ctx.pick
    ctx.night = '#171C36'
    sky(ctx, ('#C9C3EC', '#F7DDE0'), ('#141A33', '#2E3262'))
    if ctx.dark:
        stars(ctx, P(14, 30), 30, H * 0.45)
    bursts = P([(84, 372, 46, '#F7C548', '#F4A6AE'), (318, 404, 38, '#5BB8E8', '#F7C548'),
                (190, 486, 22, '#F4A6AE', '#B48BE0')],
               [(150, 360, 54, '#F7C548', '#F4A6AE'), (420, 430, 38, '#7BC67B', '#F7C548'),
                (600, 340, 30, '#F4A6AE', '#B48BE0'), (960, 350, 58, '#5BB8E8', '#F7C548'),
                (1170, 440, 40, '#F4A6AE', '#5BB8E8')])
    for i, (bx, by, br, c1, c2) in enumerate(bursts):
        burst(ctx, bx, by, br, c1, c2, rays=12 if br > 30 else 10, rot=i * 9)
    r = ctx.r('spark')
    cols = ['#F7C548', '#F4A6AE', '#5BB8E8', '#B48BE0']
    for i in range(P(6, 14)):
        sparkle(ctx, r.uniform(20, W - 20), r.uniform(H * 0.36, H * 0.6), r.uniform(4, 6.5), cols[i % 4])
    base = H - 196
    skyline(ctx, base, P(250, 780), P(96, 300), P(250, 270))
    front = wave(H - 168, (12, 640, 1.0), (5, 230, 0.4))
    ground(ctx, front, ctx.c('#A9CFA0'))
    ground_marks(ctx, front, 'grass', '#A9CFA0', P(12, 28))
    for tx, ts in P([(30, 0.7), (360, 0.62)], [(60, 0.75), (520, 0.6), (1050, 0.7), (1230, 0.62)]):
        round_tree(ctx, tx, front(tx) + 6, ts, crown='#5FA67A')
    for bx, bs in P([(150, 0.6), (270, 0.5)], [(240, 0.6), (330, 0.5), (860, 0.6), (930, 0.5)]):
        bush(ctx, bx, front(bx) + 4, bs, fill='#5FA67A')
    for rx in P([200], [700, 712]):
        rocket(ctx, rx, front(rx) + 4, 0.9)
    confetti(ctx, P(10, 22), H * 0.78, H * 0.95)


def spring(ctx):
    W, H, P = ctx.w, ctx.gy, ctx.pick
    ctx.night = '#15263A'
    sky(ctx, ('#CDEBF7', '#FBF1F4'), ('#142638', '#2A4A5E'))
    if ctx.dark:
        stars(ctx, P(10, 22), 40, H * 0.48)
        moon(ctx, P(305, 1090), P(124, 118), P(24, 28), crescent=True)
    else:
        sun(ctx, P(310, 1100), P(122, 118), P(24, 28))
        cloud(ctx, P(80, 300), P(176, 160), P(0.9, 1.1))
        if ctx.wide:
            cloud(ctx, 780, 220, 0.75, flip=True)
    back = wave(H - 250, (18, 560, 0.8), (6, 200, 2.1))
    ground(ctx, back, ctx.c('#B5DE95'))
    for tx, ts in P([(338, 0.72)], [(560, 0.8), (668, 0.6), (1230, 0.9)]):
        round_tree(ctx, tx, back(tx) + 6, ts, crown='#6FBF5E')
    for cx, cs in P([(88, 1.25)], [(200, 1.45), (1040, 1.1)]):
        round_tree(ctx, cx, back(cx) + 6, cs, crown='#F4A6AE', shade='#E98A96', flowers=('#FFFFFF', '#E5484D'))
    front = wave(H - 184, (14, 620, 2.4), (5, 170, 0.3))
    ground(ctx, front, ctx.c('#86C96E'))
    ground_marks(ctx, front, 'grass', '#86C96E', P(12, 28))
    r = ctx.r('tulips')
    cols = ['#D93A3A', '#F4A6AE', '#F7C548', '#B48BE0', '#F29E4C']
    rows = P([(176, 384)], [(330, 640), (850, 1160)])
    i = 0
    for x0, x1 in rows:
        x = x0
        while x < x1:
            if i % 4 == 3:
                daffodil(ctx, x, front(x) + 8, r.uniform(0.85, 1.05), lean=r.uniform(-8, 8))
            else:
                tulip(ctx, x, front(x) + 8, r.uniform(0.8, 1.05), cols[i % len(cols)], lean=r.uniform(-8, 8))
            x += r.uniform(20, 28)
            i += 1
    for bx in P([30], [60, 760, 1240]):
        bush(ctx, bx, front(bx) + 4, 0.8, fill='#5BB050')
    for dx in P([80, 140], [120, 260, 720, 1200]):
        daisy(ctx, dx, front(dx) + 14, 1.0)
    if ctx.dark:
        r = ctx.r('ff')
        for _ in range(P(5, 10)):
            fx = r.uniform(20, W - 20)
            firefly(ctx, fx, front(fx) - r.uniform(40, 110))
    else:
        for bx, by, bs, c1, c2, rot in P([(276, H - 346, 0.9, '#B48BE0', '#F4A6AE', -12), (338, H - 398, 0.72, '#F7C548', '#F29E4C', 14)],
                                         [(720, H - 360, 1.0, '#B48BE0', '#F4A6AE', -12), (790, H - 412, 0.8, '#F7C548', '#F29E4C', 14),
                                          (1180, H - 330, 0.85, '#5BB8E8', '#B48BE0', -6)]):
            butterfly(ctx, bx, by, bs, c1, c2, rot)
    r = ctx.r('petals')
    for _ in range(P(7, 14)):
        px = r.uniform(10, W - 10)
        petal(ctx, px, r.uniform(H * 0.42, H * 0.72), 1.0, rot=r.uniform(0, 180))


def butterfly(ctx, x, y, s, c1, c2, rot):
    o = Ob(ctx, x, y, s, rot=rot)
    o.ellipse(-8, 8, 7, 6, ctx.c(c2), w=0.7, rot=20)
    o.ellipse(8, 8, 7, 6, ctx.c(c2), w=0.7, rot=-20)
    o.ellipse(-11, -6, 11, 9, ctx.c(c1), w=0.8, rot=-25)
    o.ellipse(11, -6, 11, 9, ctx.c(c1), w=0.8, rot=25)
    o.circle(-12, -7, 3, '#FFFFFF', w=0, extra=' opacity="0.85"')
    o.circle(12, -7, 3, '#FFFFFF', w=0, extra=' opacity="0.85"')
    o.ellipse(0, 1, 3, 11, INK, w=0)
    o.stroke('M-1,-9 Q-4,-17 -8,-19 M1,-9 Q4,-17 8,-19', INK, 1.6)
    o.done()


def easter(ctx):
    W, H, P = ctx.w, ctx.gy, ctx.pick
    ctx.night = '#2A2850'
    sky(ctx, ('#D5EEF6', '#FBF6E6'), ('#262A4E', '#55497A'))
    if ctx.dark:
        stars(ctx, P(9, 20), 40, H * 0.42)
        moon(ctx, P(305, 1090), P(124, 118), P(26, 30))
    else:
        sun(ctx, P(310, 1100), P(122, 118), P(24, 28))
        cloud(ctx, P(84, 300), P(172, 158), P(0.9, 1.1))
    back = wave(H - 246, (16, 540, 1.6), (6, 190, 0.2))
    ground(ctx, back, ctx.c('#C3E6A3'))
    for tx, ts in P([(330, 0.82)], [(190, 1.15), (1110, 0.9)]):
        egg_tree(ctx, tx, back(tx) + 6, ts)
    for bx, bs in P([(60, 0.9)], [(560, 0.9), (640, 0.7), (880, 0.85)]):
        bush(ctx, bx, back(bx) + 4, bs, fill='#7BC67B')
    front = wave(H - 180, (12, 640, 0.6), (5, 210, 2.2))
    ground(ctx, front, ctx.c('#9BD47F'))
    ground_marks(ctx, front, 'grass', '#9BD47F', P(12, 28))
    bx = P(254, 720)
    bunny(ctx, bx, front(bx) + 8, P(0.95, 1.1))
    for cx, cs, flip, shell in P([(92, 0.85, False, False), (150, 0.7, True, True)],
                                 [(400, 0.9, False, False), (460, 0.72, True, True), (1010, 0.85, True, False)]):
        chick(ctx, cx, front(cx) + 8, cs, flip=flip, shell=shell)
    eggs = P([(36, 0.72, -10), (196, 0.62, 12), (350, 0.78, -6)],
             [(110, 0.75, -10), (280, 0.62, 12), (560, 0.7, -6), (850, 0.66, 8), (900, 0.56, -14), (1210, 0.76, 6)])
    for i, (ex, es, rot) in enumerate(eggs):
        b, a, p = EGG_LOOKS[i % len(EGG_LOOKS)]
        egg(ctx, ex, front(ex) + 12, es, b, a, p, rot=rot)
        tuft(ctx, ex - 12, front(ex) + 14, 0.9, '#6FBF5E')
        tuft(ctx, ex + 10, front(ex) + 16, 0.8, '#6FBF5E')
    r = ctx.r('daisy')
    for _ in range(P(6, 16)):
        dx = r.uniform(10, W - 10)
        daisy(ctx, dx, front(dx) + r.uniform(30, 110), 0.9, petal='#FFFFFF' if r.random() < 0.7 else '#F4A6AE')
    if ctx.dark:
        r = ctx.r('ff')
        for _ in range(P(4, 8)):
            fx = r.uniform(20, W - 20)
            firefly(ctx, fx, front(fx) - r.uniform(40, 100))


def summer(ctx):
    W, H, P = ctx.w, ctx.gy, ctx.pick
    ctx.night = '#13213F'
    sky(ctx, ('#95D0F0', '#E3F4FB'), ('#12203D', '#2C4472'))
    mx = P(280, 840)
    if ctx.dark:
        stars(ctx, P(12, 26), 40, H * 0.5)
        moon(ctx, mx, P(150, 140), P(30, 34))
    else:
        sun(ctx, P(310, 1110), P(126, 120), P(26, 30))
        cloud(ctx, P(80, 320), P(176, 156), P(0.9, 1.15))
        if ctx.wide:
            cloud(ctx, 740, 110, 0.8, flip=True)
    hills = wave(H - 350, (16, 360, 0.9), (8, 150, 2.5))
    ground(ctx, hills, ctx.c('#9CCFAE'))
    for tx, ts in P([(54, 0.42), (82, 0.34)], [(140, 0.45), (176, 0.36), (420, 0.4), (900, 0.42), (1160, 0.44), (1196, 0.34)]):
        round_tree(ctx, tx, hills(tx) + 4, ts, crown='#5FA67A')
    lake_y = H - 322
    water = ctx.c('#6FC2E0', '#2B4A73')
    ctx.add(f'<path d="M-20,{lake_y} H{W + 20} V{H + 20} H-20 Z" fill="{water}" stroke="{INK}" stroke-width="{SW}"/>')
    r = ctx.r('shimmer')
    shim = '#FFFFFF' if not ctx.dark else '#7FA2CC'
    for _ in range(P(14, 34)):
        x, y, l = r.uniform(10, W - 10), r.uniform(lake_y + 14, H - 200), r.uniform(10, 26)
        ctx.add(f'<path d="M{n(x)},{n(y)} h{n(l)}" stroke="{shim}" stroke-width="2.6" stroke-linecap="round" opacity="0.75"/>')
    if ctx.dark:
        for i in range(7):
            y = lake_y + 12 + i * 16
            l = 46 - i * 4
            ctx.add(f'<path d="M{n(mx - l / 2)},{n(y)} h{n(l)}" stroke="#F7E7A8" stroke-width="4" stroke-linecap="round" '
                    f'opacity="{n(0.7 - i * 0.06, 2)}"/>')
    if ctx.wide:
        sailboat(ctx, 980, lake_y + 34, 0.45, flip=True)
    bx = P(168, 600)
    sailboat(ctx, bx, H - 244, P(0.95, 1.1))
    ctx.add(f'<path d="M{bx - 54},{H - 240} q10,-5 20,0 t20,0 M{bx + 20},{H - 238} q10,-5 20,0 t20,0" fill="none" '
            f'stroke="{shim}" stroke-width="2.6" stroke-linecap="round" opacity="0.8"/>')
    jetty(ctx, -20, P(96, 250), H - 226)
    front = wave(H - 192, (10, 520, 0.4), (5, 170, 1.7))
    ground(ctx, front, ctx.c('#8FCB6B'))
    ground_marks(ctx, front, 'grass', '#8FCB6B', P(12, 28))
    for x0, x1 in P([(306, 400)], [(60, 130), (990, 1290)]):
        reeds(ctx, x0, x1, front, seed=f'reeds{x0}')
    for sx, ss, lean in P([(326, 0.9, -4), (364, 1.04, 5)], [(1080, 0.95, -5), (1140, 1.1, 3), (1200, 0.9, 6), (1250, 1.05, -2)]):
        sunflower(ctx, sx, front(sx) + 8, ss, lean)
    for tx in P([150, 220], [320, 420, 760, 880]):
        tuft(ctx, tx, front(tx) + 12, 1.0, '#6FB24E')
    r = ctx.r('daisy')
    for _ in range(P(5, 12)):
        dx = r.uniform(10, W - 10)
        daisy(ctx, dx, front(dx) + r.uniform(40, 120), 0.9)
    if ctx.dark:
        r = ctx.r('ff')
        for _ in range(P(8, 16)):
            fx = r.uniform(20, W - 20)
            if abs(fx - bx) > 70:
                firefly(ctx, fx, front(fx) - r.uniform(14, 80))
    else:
        for gx, gy, gs in P([(96, H - 430, 1.0), (146, H - 458, 0.8)], [(330, H - 440, 1.1), (384, H - 470, 0.85), (860, H - 420, 0.95)]):
            gull(ctx, gx, gy, gs)


def autumn(ctx):
    W, H, P = ctx.w, ctx.gy, ctx.pick
    ctx.night = '#1E2036'
    sky(ctx, ('#F6D7A8', '#FCF0DC'), ('#1B1E34', '#3C3654'))
    mx, my = P(300, 1090), P(132, 124)
    if ctx.dark:
        stars(ctx, P(10, 22), 40, H * 0.48)
        moon(ctx, mx, my, P(30, 34), color='#F2B05E')
    else:
        sun(ctx, mx, my, P(28, 32), color='#F9CF6E', rays=False, halo=True)
        birds(ctx, P(150, 520), P(H - 446, H - 470), 5)
    back = wave(H - 254, (16, 500, 2.2), (6, 180, 0.7))
    ground(ctx, back, ctx.c('#C8C77A'))
    trees = P([(28, 0.95, '#D93A3A'), (104, 0.72, '#F7C548'), ('fir', 268, 0.72), (326, 0.95, '#F29E4C'), (384, 0.74, '#D93A3A')],
              [(36, 1.1, '#D93A3A'), (128, 0.8, '#F7C548'), (212, 0.92, '#F29E4C'), ('fir', 470, 0.76), (560, 0.82, '#D93A3A'),
               (664, 0.96, '#F7C548'), (964, 1.0, '#F29E4C'), ('fir', 1060, 0.82), (1146, 1.05, '#D93A3A'), (1246, 0.9, '#F7C548')])
    for t in trees:
        if t[0] == 'fir':
            fir(ctx, t[1], back(t[1]) + 4, t[2], green='#3F8F4D')
        else:
            tx, ts, col = t
            round_tree(ctx, tx, back(tx) + 6, ts, crown=col, flip=tx % 2 == 0)
    front = wave(H - 180, (12, 600, 1.1), (5, 200, 2.6))
    ground(ctx, front, ctx.c('#A7BE6A'))
    ground_marks(ctx, front, 'grass', '#A7BE6A', P(12, 28), avoid=(P(206, 700) - 110, P(206, 700) + 110))
    px = P(206, 700)
    path_d = (f'M{px - 70},{H + 20} C{px - 40},{H - 90} {px + 60},{H - 110} {px + 6},{n(front(px + 6) + 4)} '
              f'L{px + 26},{n(front(px + 26) + 4)} C{px + 90},{H - 100} {px + 40},{H - 70} {px + 70},{H + 20} Z')
    ctx.add(f'<path d="{path_d}" fill="{ctx.c("#E8D3A8")}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>')
    fence(ctx, P(-14, -14), P(112, 250), front)
    for mx_, ms, lean in P([(140, 0.8, -6), (162, 0.58, 8)], [(380, 0.85, -6), (402, 0.6, 8), (860, 0.7, 4)]):
        mushroom(ctx, mx_, front(mx_) + 6, ms, lean)
    hx = P(300, 1010)
    leaf_pile(ctx, hx + 36, front(hx + 36) + 8, P(1.0, 1.1))
    hedgehog(ctx, hx - 20, front(hx - 20) + 6, P(0.9, 1.0))
    r = ctx.r('leaves')
    cols = ['#F29E4C', '#D93A3A', '#F7C548']
    for i in range(P(10, 22)):
        lx = r.uniform(10, W - 10)
        leaf(ctx, lx, front(lx) + r.uniform(20, 150), 1.0, cols[i % 3], rot=r.uniform(-80, 80))
    for i in range(P(4, 8)):
        leaf(ctx, r.uniform(10, W - 10), r.uniform(H * 0.42, H * 0.62), 0.9, cols[i % 3], rot=r.uniform(-80, 80))


def halloween(ctx):
    W, H, P = ctx.w, ctx.gy, ctx.pick
    ctx.night = '#22183A'
    sky(ctx, ('#F3B98A', '#FBE3C9'), ('#1E1530', '#432D5C'))
    mx, my, mr = P(286, 920), P(H - 440, H - 452), P(42, 52)
    if ctx.dark:
        stars(ctx, P(12, 26), 40, H * 0.5)
        moon(ctx, mx, my, mr, color='#F7E3A0')
    else:
        sun(ctx, mx, my, mr, color='#F9C46B', rays=False, halo=True)
    for bx, by, bs, rot in P([(mx - 52, my - 34, 0.9, -10), (mx + 40, my - 58, 0.7, 12), (mx + 10, my + 30, 0.8, 4)],
                             [(mx - 70, my - 30, 1.0, -10), (mx + 56, my - 66, 0.8, 12), (mx + 20, my + 40, 0.9, 4),
                              (300, H - 470, 0.75, -6)]):
        bat(ctx, bx, by, bs, rot=rot)
    back = wave(H - 250, (16, 520, 1.9), (6, 200, 0.6))
    ground(ctx, back, ctx.c('#CDB98E'))
    for tx, ts, flip in P([(34, 1.0, False), (360, 0.82, True)], [(110, 1.1, False), (760, 0.9, True), (1210, 1.0, False)]):
        bare_tree(ctx, tx, back(tx) + 6, ts, flip=flip)
    hx = P(150, 420)
    spooky_house(ctx, hx, back(hx) + 10, P(1.0, 1.15))
    gx, gy = P(332, 620), P(H - 300, H - 330)
    front = wave(H - 180, (12, 580, 0.3), (5, 190, 2.0))
    ground(ctx, front, ctx.c('#9BB07A'))
    ground_marks(ctx, front, 'grass', '#9BB07A', P(12, 28))
    pickets(ctx, P(200, 880), P(400, 1290), front)
    ghost(ctx, gx, gy, P(0.9, 1.05))
    for px, ps, face in P([(70, 1.0, True), (126, 0.7, False), (262, 0.85, True)],
                          [(230, 1.0, True), (292, 0.7, False), (560, 0.9, True), (1000, 1.05, True), (1078, 0.72, False)]):
        pumpkin(ctx, px, front(px) + 10, ps, face)
    r = ctx.r('leaves')
    cols = ['#F29E4C', '#D93A3A', '#F7C548']
    for i in range(P(8, 18)):
        lx = r.uniform(10, W - 10)
        leaf(ctx, lx, front(lx) + r.uniform(30, 150), 0.9, cols[i % 3], rot=r.uniform(-80, 80))


SCENES = {'newyear': newyear, 'winter': winter, 'spring': spring, 'easter': easter, 'summer': summer,
          'autumn': autumn, 'halloween': halloween, 'christmas': christmas}


def build(season, fmt, dark):
    ctx = Ctx(season, fmt, dark)
    SCENES[season](ctx)
    return ctx


def chat_mock(ctx):
    """Attrappe des Chats: Kopfzeile, Blasen, Eingabe; der Hintergrund scheint dazwischen durch."""
    W, H, night = ctx.w, ctx.h, ctx.dark
    surf = '#1E1F25' if night else '#FFFFFF'
    bar = '#22232A' if night else '#F6F7FB'
    text = '#ECECF1' if night else '#1B1B1F'
    mine = '#3B4F8F' if night else '#D7E2FF'
    theirs = '#2A2B33' if night else '#FFFFFF'

    def bubble(y, w, lines, me):
        x = W - 14 - w if me else 14
        h = 20 + 19 * len(lines)
        t = ''.join(f'<text x="{x + 14}" y="{y + 26 + i * 19}" font-family="Helvetica" font-size="15" fill="{text}">{s}</text>'
                    for i, s in enumerate(lines))
        return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="18" fill="{mine if me else theirs}" opacity="0.97"/>' + t

    return (
        f'<rect width="{W}" height="96" fill="{bar}" opacity="0.94"/>'
        f'<circle cx="40" cy="64" r="18" fill="#A5AEBA"/>'
        f'<text x="68" y="70" font-family="Helvetica" font-size="17" font-weight="bold" fill="{text}">Elena</text>'
        + bubble(150, 230, ['Hast du die Plätzchen schon?'], False)
        + bubble(212, 200, ['Ja, zwei Bleche'], True)
        + bubble(268, 262, ['Super, ich bring den Glühwein', 'mit heute Abend'], False)
        + bubble(350, 120, ['Perfekt!'], True)
        + bubble(410, 250, ['Und denk an die Lichterkette'], False)
        + bubble(470, 150, ['Mach ich :)'], True)
        + f'<rect x="10" y="{H - 74}" width="{W - 20}" height="52" rx="26" fill="{surf}" opacity="0.96"/>'
        f'<text x="58" y="{H - 42}" font-family="Helvetica" font-size="15" fill="#8A8B93">Nachricht</text>'
        f'<circle cx="{W - 38}" cy="{H - 48}" r="18" fill="{mine}"/>'
    )


if __name__ == '__main__':
    args = sys.argv[1:]
    mock = args and args[0] == '--mock'
    if mock:
        args = args[1:]
    out, seasons = args[0], args[1:] or SEASONS
    os.makedirs(out, exist_ok=True)
    for season in seasons:
        for dark in (False, True):
            mode = 'dark' if dark else 'light'
            if mock:
                ctx = build(season, 'portrait', dark)
                ctx.add(chat_mock(ctx))
                open(os.path.join(out, f'chat_{season}_{mode}.svg'), 'w').write(ctx.svg())
                continue
            for fmt in FORMATS:
                open(os.path.join(out, f'{season}_{mode}_{fmt}.svg'), 'w').write(build(season, fmt, dark).svg())
