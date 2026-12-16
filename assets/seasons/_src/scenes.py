#!/usr/bin/env python3
"""Saison-Szenen für den Chat-Hintergrund, im Stil der Sticker unter assets/stickers/_src.

Vorbild sind die Szenen der Mod ds-seasons (hooks/scenes/*.ts): gleiche Motive, gleiche Bewegungen, gleiche Zeiten,
nur gezeichnet wie unsere Sticker. Dicke dunkle Kontur, flache Pastellflächen, runde Formen, kleine weiße Glanzlichter.
Hell ist Tag, dunkel ist Nacht mit gedämpften Flächen und hellen Lichtern.

Jede Szene wird in Ebenen zerlegt:
  - ein Hintergrund ohne bewegte Teile (bg_<light|dark>_<portrait|landscape>.webp),
  - jedes bewegte Teil als eigenes Bild mit Transparenz (<teil>_<light|dark>[_<frame>].webp),
  - scene.json: wo die Teile sitzen und wie sie sich bewegen. Die App zeichnet und bewegt sie.
Was vor einem bewegten Teil steht und selbst still ist, wird ebenfalls eine Ebene (ohne motion), damit die Tiefe stimmt.

Aufruf:
  python3 scenes.py [season ...]   schreibt assets/seasons/<season>/ neu (Hintergründe, Teile, scene.json)

Braucht rsvg-convert und ImageMagick 7 (magick). check.py prüft das Ergebnis und baut die Vorschau.
"""
import concurrent.futures as cf
import json
import math
import os
import random
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.dirname(HERE)

INK = '#2A211D'
SW = 4.5  # Konturbreite in logischen Pixeln
FORMATS = {'portrait': (390, 844), 'landscape': (1280, 800)}
BG_ZOOM = {'portrait': 2, 'landscape': 1.5}
PX = 3  # Teile: Pixel je Szeneneinheit
PX_WIDE = 2  # Teile nur fürs Querformat: das zeigt eine Einheit auf etwa 2 Pixeln (Hintergrund 1,5)
MODES = ('light', 'dark')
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


# ---------------------------------------------------------------- Bewegungen (Format von scene.json)

def bob(amp, seconds, phase=0):
    return {'type': 'bob', 'amp': amp, 'seconds': seconds, 'phase': phase}


def hop(height, seconds, phase=0):
    return {'type': 'hop', 'height': height, 'seconds': seconds, 'phase': phase}


def sway(deg, seconds, phase=0):
    return {'type': 'sway', 'deg': deg, 'seconds': seconds, 'phase': phase}


def drift(dx, seconds, phase=0):
    return {'type': 'drift', 'dx': dx, 'seconds': seconds, 'phase': phase}


def glow(lo, hi, seconds, phase=0):
    return {'type': 'glow', 'min': lo, 'max': hi, 'seconds': seconds, 'phase': phase}


def blink(seconds, on, phase=0):
    return {'type': 'blink', 'seconds': seconds, 'on': on, 'phase': phase}


def rise(dy, seconds, phase=0):
    return {'type': 'rise', 'dy': dy, 'seconds': seconds, 'phase': phase}


def burst(period, delay, rocket, bloom, frm):
    return {'type': 'burst', 'period': period, 'delay': delay, 'rocket': rocket, 'bloom': bloom,
            'from': [round(frm[0], 1), round(frm[1], 1)]}


def cross(period, active, delay, y0, y1, ltr=True):
    """Querflug: y0/y1 sind die y-Werte des Ursprungs des Teils am Anfang und am Ende; x ergibt sich aus der Breite."""
    return {'period': period, 'active': active, 'delay': delay, 'y0': y0, 'y1': y1, 'ltr': ltr}


class Ctx:
    """Eine Szene in einem Format und Modus: sammelt den Hintergrund und die Ebenen."""

    def __init__(self, season, fmt, dark):
        self.season, self.fmt, self.dark = season, fmt, dark
        self.mode = 'dark' if dark else 'light'
        self.w, self.h = FORMATS[fmt]
        self.wide = fmt == 'landscape'
        self.F = 1.4 if self.wide else 1.0  # Figuren im Querformat größer
        self.night = '#1C2442'
        self.parts = []
        self.layers = []
        self.sprites = {}
        self.particles = None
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

    def capture(self, draw, *args):
        saved, self.parts = self.parts, []
        draw(*args)
        body, self.parts = ''.join(self.parts), saved
        return body

    def layer(self, lid, draw=None, at=(0, 0), frames=1, motion=(), pivot=None, modes=MODES, fsec=None,
              sprite=None, order=None, cross=None, k=1.0, clip=None):
        """Eine Ebene. draw(frame) zeichnet das Teil in eigenen Koordinaten; at verschiebt sie in die Szene.

        sprite: Name des Bildes (Vorgabe: lid); mehrere Ebenen können ein Bild teilen (Sterne, Rauch).
        order: Reihenfolge der Frames, Einträge dürfen sich wiederholen (Küken: fünfmal stehen, einmal picken).
        clip: SVG-Pfad in eigenen Koordinaten, auf den das Teil beschnitten wird.
        """
        name = sprite or lid
        if self.mode in modes and draw is not None and name not in self.sprites:
            clips = [clip] if clip else []
            if not cross and not sprite:
                # Auf die Szene beschneiden (in eigenen Koordinaten), mit Rand fürs Wiegen und die Weite des drift.
                m = 6 + max([abs(mo['dx']) for mo in motion if mo['type'] == 'drift'] or [0])
                ax, ay = at
                clips.append(f'M{n((-m - ax) / k)},{n((-6 - ay) / k)} H{n((self.w + m - ax) / k)} '
                             f'V{n((self.h + 6 - ay) / k)} H{n((-m - ax) / k)} Z')
            out = []
            for f in range(frames):
                body = self.capture(draw, f)
                for c in clips:
                    cid = self.nid('clip')
                    body = f'<clipPath id="{cid}"><path d="{c}"/></clipPath><g clip-path="url(#{cid})">{body}</g>'
                out.append(body)
            self.sprites[name] = dict(frames=out, fixed=None)
        self.layers.append(dict(id=lid, sprite=name, at=at, k=k, motion=list(motion), pivot=pivot,
                                modes=list(modes), fsec=fsec, order=order, cross=cross, nframes=frames))

    def set_particles(self, kind, count, size, fall, variants, box):
        name = {'snow': 'flake', 'leaves': 'leaf', 'petals': 'petal'}[kind]
        self.sprites[name] = dict(frames=[self.capture(v) for v in variants], fixed=(-box, -box, 2 * box, 2 * box))
        self.particles = dict(kind=kind, count=count, size=size, fallSeconds=fall, sprite=name)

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

    @staticmethod
    def _geo(sh):
        """Anfang eines SVG-Elements für eine Form aus blob: ('c', x, y, r), ('e', x, y, rx, ry[, rot]), ('r', …), ('p', d)."""
        kind = sh[0]
        if kind == 'c':
            _, cx, cy, r = sh
            return f'<circle cx="{n(cx)}" cy="{n(cy)}" r="{n(r)}"'
        if kind == 'e':
            _, cx, cy, rx, ry, *rot = sh
            t = f' transform="rotate({n(rot[0])} {n(cx)} {n(cy)})"' if rot and rot[0] else ''
            return f'<ellipse cx="{n(cx)}" cy="{n(cy)}" rx="{n(rx)}" ry="{n(ry)}"{t}'
        if kind == 'p':
            return f'<path d="{sh[1]}"'
        _, x, y, ww, hh, *rx = sh
        r = f' rx="{n(rx[0])}"' if rx else ''
        return f'<rect x="{n(x)}" y="{n(y)}" width="{n(ww)}" height="{n(hh)}"{r}'

    def blob(self, shapes, fill, w=1.0):
        """Vereinigung von Kreisen, Ellipsen, Rechtecken und Pfaden mit einer gemeinsamen Außenkontur."""
        ink, body = [], []
        for sh in shapes:
            geo = self._geo(sh)
            ink.append(f'{geo} fill="{INK}" stroke="{INK}" stroke-width="{n(2 * self.k(w), 2)}" stroke-linejoin="round"/>')
            body.append(f'{geo} fill="{fill}"/>')
        self.p += ink + body

    def clip(self, shapes):
        """Beschneidet alles bis zu unclip() auf die Vereinigung der Formen (Schatten, Bauch, Muster)."""
        cid = self.ctx.nid('fc')
        self.p.append(f'<clipPath id="{cid}">' + ''.join(f'{self._geo(sh)}/>' for sh in shapes) + '</clipPath>'
                      f'<g clip-path="url(#{cid})">')

    def unclip(self):
        self.p.append('</g>')

    def eye(self, cx, cy, rx, ry, color=INK, shine=1.0):
        """Großes glänzendes Auge wie bei den Stickern: dunkles Oval, Glanzpunkt oben, kleiner Punkt unten."""
        self.ellipse(cx, cy, rx, ry, color, w=0)
        op = 0.95 if not self.ctx.dark else 0.85
        self.circle(cx + rx * 0.3, cy - ry * 0.36, rx * 0.46 * shine, '#FFFFFF', w=0, extra=f' opacity="{op}"')
        self.circle(cx - rx * 0.32, cy + ry * 0.42, rx * 0.22 * shine, '#FFFFFF', w=0, extra=f' opacity="{op}"')

    def blush(self, cx, cy, rx, ry=None):
        """Rosiges Bäckchen."""
        self.ellipse(cx, cy, rx, ry or rx * 0.62, self.ctx.c('#F4A6AE', t=0.3), w=0, extra=' opacity="0.85"')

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


def above(ctx, fn, step=5):
    """Fläche über einer Bodenlinie, als Beschnitt für stille Ebenen, die hinter dem Boden stehen."""
    W = ctx.w
    pts = ' L'.join(f'{x},{n(fn(x))}' for x in range(W + 40, -41, -step))
    return f'M-40,-200 L{W + 40},-200 L{pts} Z'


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


def star_layers(ctx, count, y0, y1, color='#F3E6B0', modes=('dark',)):
    """Funkelnde Sterne (ds-seasons: Sterne blinken 4 s weich zwischen voll und halb)."""
    r = ctx.r('stars')
    for i in range(count):
        x, y = r.uniform(12, ctx.w - 12), r.uniform(y0, y1)
        sec = r.choice((3.2, 4.0, 4.8))
        ph = round(r.uniform(0, sec), 2)
        if i % 4 == 0:
            size = r.uniform(5, 7.5)
            ctx.layer(f'star{i}', lambda f: sparkle(ctx, 0, 0, 7.5, color), at=(x, y), k=size / 7.5,
                      sprite='star_spark', motion=[glow(0.35, 1, sec, ph)], modes=modes)
        else:
            size = r.uniform(1.3, 2.4)
            ctx.layer(f'star{i}', lambda f: ctx.add(f'<circle r="2.4" fill="{color}"/>'), at=(x, y), k=size / 2.4,
                      sprite='star_dot', motion=[glow(0.2, 0.8, sec, ph)], modes=modes)


def cloud(ctx, x, y, s=1.0, flip=False):
    o = Ob(ctx, x, y, s, flip=flip)
    o.blob([('c', -24, -12, 15), ('c', 0, -22, 22), ('c', 22, -13, 15), ('r', -40, -14, 80, 14, 7)], ctx.c('#FFFFFF'))
    o.hi(-6, -32, 7, 3.5, rot=-15)
    o.done()


def cloud_layer(ctx, lid, x, y, s, flip=False, dx=30, sec=70, ph=0, modes=('light',)):
    """Wolke, die langsam hin und her zieht."""
    ctx.layer(lid, lambda f: cloud(ctx, 0, 0, s, flip), at=(x, y), motion=[drift(dx, sec, ph)], modes=modes)


def firefly(ctx, x, y):
    ctx.add(f'<circle cx="{n(x)}" cy="{n(y)}" r="9" fill="{LIT}" opacity="0.22"/>'
            f'<circle cx="{n(x)}" cy="{n(y)}" r="2.8" fill="#FFF1A8"/>')


def firefly_layers(ctx, pts, seconds=6):
    """Glühwürmchen: glimmen versetzt auf und ab und schweben dabei ein wenig."""
    for i, (x, y) in enumerate(pts):
        ph = round(i * seconds / 3 % seconds + (i // 3) * 0.7, 2)
        ctx.layer(f'firefly{i}', lambda f: firefly(ctx, 0, 0), at=(x, y), sprite='firefly',
                  motion=[glow(0, 1, seconds, ph), bob(4, 4 + i % 3, ph)], modes=('dark',))


# ---------------------------------------------------------------- Teilchen (zeichnet die App)

def snow_particles(ctx):
    def dot():
        ctx.add(f'<circle r="7.6" fill="{ctx.snow("flake")}"/>')

    def crystal():
        col = ctx.snow('flake')
        arms = ''.join(f'M0,0 l{n(6.4 * c)},{n(6.4 * d)} '
                       for c, d in [(1, 0), (-1, 0), (0.5, 0.87), (-0.5, -0.87), (0.5, -0.87), (-0.5, 0.87)])
        ctx.add(f'<path d="{arms}" stroke="{INK}" stroke-width="4.4" stroke-linecap="round"/>'
                f'<path d="{arms}" stroke="{col}" stroke-width="2" stroke-linecap="round"/>')

    ctx.set_particles('snow', 40, [6, 12], [14, 24], [dot, crystal], 8.6)


def leaf_particles(ctx, count=16):
    cols = ['#F29E4C', '#D93A3A', '#F7C548']
    ctx.set_particles('leaves', count, [12, 18], [16, 26],
                      [lambda c=c: leaf(ctx, 0, 0, 0.95, c, rot=0) for c in cols], 10)


def petal_particles(ctx):
    ctx.set_particles('petals', 18, [8, 12], [16, 26],
                      [lambda c=c: petal(ctx, 0, 0, 1.4, 0, c) for c in ('#F4A6AE', '#FFFFFF')], 8)


# ---------------------------------------------------------------- Pflanzen

TREE_LIGHTS = [(-28, -23), (4, -24), (-12, -38), (9, -42), (-22, -54), (24, -54), (-4, -68), (-12, -80), (12, -80)]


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
        # Lämpchen der Lichterkette, aus: die Ebenen treelights0/1 schalten sie an.
        off = mix(LIT, ctx.night, 0.6) if ctx.dark else '#E9E2C8'
        for lx, ly in TREE_LIGHTS:
            o.circle(lx, ly, 2.6, off, w=0.4)
        star5(o, 0, -104, 12, '#F7C548')
    o.done()


def tree_light_layers(ctx, x, y, s):
    """Lämpchen am Weihnachtsbaum blinken in zwei Gruppen im Wechsel, der Stern glimmt."""
    for g in range(2):
        def draw(f, g=g):
            o = Ob(ctx, x, y, s)
            for i, (lx, ly) in enumerate(TREE_LIGHTS):
                if i % 2 == g:
                    o.glow(lx, ly, 7, LIT, 0.45)
                    o.circle(lx, ly, 2.6, LIT if ctx.dark else '#FFF3B0', w=0.4)
            o.done()

        ctx.layer(f'treelights{g}', draw, motion=[blink(1.6, 0.5, g * 0.8)])

    def star(f):
        o = Ob(ctx, x, y, s)
        o.glow(0, -104, 24, LIT, 0.4)
        star5(o, 0, -104, 12, '#F7C548')
        o.done()

    ctx.layer('treestar', star, modes=('dark',), motion=[glow(0.25, 1, 3)])


def star5(o, cx, cy, r, fill, w=0.7):
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        rr = r if i % 2 == 0 else r * 0.48
        pts.append(f'{n(cx + rr * math.cos(a))},{n(cy + rr * math.sin(a))}')
    o.path('M' + ' L'.join(pts) + ' Z', fill, w=w)
    o.hi(cx - r * 0.15, cy - r * 0.35, r * 0.12, r * 0.08)


CROWN = [('c', 0, -96, 40), ('c', -32, -74, 30), ('c', 32, -76, 30), ('c', -14, -124, 28), ('c', 18, -118, 28)]


def round_tree(ctx, x, y, s=1.0, crown='#3FA34D', shade=None, flowers=None, trunk='#8B5A3C', flip=False, seed=None):
    """Laubbaum mit runder Krone; flowers=(Blütenfarbe, Mittenfarbe) für die Kirschblüte."""
    o = Ob(ctx, x, y, s, flip=flip)
    o.path('M-8,2 Q-5,-30 -9,-62 L9,-62 Q5,-30 8,2 Z', ctx.c(trunk))
    o.iline('M3,-50 Q14,-58 18,-68', ctx.c(trunk), 4, w=0.7)
    o.blob(CROWN, ctx.c(crown))
    sh = ctx.c(shade or mix(crown, INK, 0.12))
    for cx, cy, r in [(-22, -68, 9), (26, -84, 8), (4, -104, 7), (-30, -96, 6), (14, -132, 6)]:
        o.circle(cx, cy, r, sh, w=0)
    if flowers:
        rnd = random.Random(f'flowers{x if seed is None else seed}')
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


def bush(ctx, x, y, s=1.0, fill='#4DB35A', snow=False):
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


def reeds(ctx, x0, x1, fn, seed='reeds', s=1.0):
    r = ctx.r(seed)
    x = x0
    while x < x1:
        h = r.uniform(50, 80)
        o = Ob(ctx, x, fn(x) + 4, s, rot=r.uniform(-6, 6))
        o.iline(f'M0,0 Q{n(r.uniform(-3, 3))},{n(-h / 2)} 0,{n(-h)}', ctx.c('#5E9A3E'), 2.6, w=0.5)
        if r.random() < 0.7:
            o.rect(-3.5, -h + 6, 7, 20, ctx.c('#8B5A3C'), w=0.6, rx=3.5)
        else:
            o.path(f'M0,{n(-h * 0.4)} Q10,{n(-h * 0.6)} 12,{n(-h * 0.8)} Q4,{n(-h * 0.62)} 0,{n(-h * 0.5)} Z',
                   ctx.c('#6FB24E'), w=0.5)
        o.done()
        x += r.uniform(9, 16) * s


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


# ---------------------------------------------------------------- Hütte, Schneemann, Weihnachtsmann

CAB_X, CAB_Y = -60, -108
BULBS = ['#E5484D', '#F7C548', '#3FA34D', '#5BB8E8'] * 3


def win_dim(ctx):
    """Fenster, deren Licht eine Ebene flackern lässt: nachts gedämpft, tags wie immer."""
    return mix(LIT, '#5A4A3A', 0.5) if ctx.dark else '#F7C548'


def cabin(ctx, x, y, s=1.0, lights=True):
    """Holzhütte mit verschneitem Dach; Ursprung unten in der Mitte. Rauch, Fensterlicht und Lichterkette sind Ebenen."""
    o = Ob(ctx, x, y, s)
    X, Y = CAB_X, CAB_Y
    win = win_dim(ctx)
    o.rect(X + 88, Y - 10, 18, 34, ctx.c('#9A9AA6'), rx=3)
    o.rect(X, Y + 30, 120, 78, ctx.c('#C98B5E'), rx=6)
    o.stroke(f'M{X + 3},{Y + 52} H{X + 117} M{X + 3},{Y + 74} H{X + 117} M{X + 3},{Y + 92} H{X + 70}', ctx.c('#A86F47'), 3)
    o.rect(X + 18, Y + 48, 32, 28, win, rx=4)
    o.stroke(f'M{X + 34},{Y + 50} V{Y + 74} M{X + 20},{Y + 62} H{X + 48}', INK, 3)
    o.rect(X + 72, Y + 58, 30, 50, ctx.c('#8B5A3C'), rx=4)
    o.circle(X + 95, Y + 84, 3, LIT if ctx.dark else '#F7C548', w=0)
    o.path(f'M{X - 14},{Y + 34} L{X + 60},{Y - 14} L{X + 134},{Y + 34} Z', ctx.c('#D93A3A'))
    o.path(f'M{X - 16},{Y + 34} Q{X - 10},{Y + 22} {X + 4},{Y + 24} L{X + 60},{Y - 12} L{X + 116},{Y + 24} '
           f'Q{X + 130},{Y + 22} {X + 136},{Y + 34} Q{X + 120},{Y + 40} {X + 100},{Y + 33} Q{X + 80},{Y + 42} {X + 60},{Y + 33} '
           f'Q{X + 40},{Y + 42} {X + 20},{Y + 33} Q{X},{Y + 42} {X - 16},{Y + 34} Z', ctx.snow('cap'))
    if lights:
        for i, c in enumerate(BULBS):
            cx, cy = X - 8 + i * 13, Y + 37 + (3 if i % 2 else 0)
            o.circle(cx, cy, 4.2, mix(c, ctx.night, 0.62) if ctx.dark else mix(c, '#FFFFFF', 0.55), w=0.45)
    o.done()


def smoke_layers(ctx, x, y, s, prefix='smoke'):
    """Drei Rauchwölkchen steigen versetzt aus dem Schornstein (ds-seasons: 4 s)."""
    def puff(f):
        o = Ob(ctx, 0, 0, s)
        o.circle(0, 0, 8, ctx.c('#FFFFFF', '#7E88A2'), w=0.6)
        o.circle(-2.5, -2.5, 2.2, '#FFFFFF', w=0, extra=f' opacity="{0.3 if ctx.dark else 0.9}"')
        o.done()

    for i, ph in enumerate((0, 1.33, 2.67)):
        ctx.layer(f'{prefix}{i}', puff, at=(x, y - 4 * s), sprite='puff', motion=[rise(round(-50 * s, 1), 4, ph)])


def cabin_layers(ctx, x, y, s, lights=True):
    X, Y = CAB_X, CAB_Y
    smoke_layers(ctx, x + s * (X + 97), y + s * (Y - 10), s)

    def window(f):
        o = Ob(ctx, x, y, s)
        o.glow(X + 34, Y + 62, 38, LIT, 0.3)
        o.rect(X + 18, Y + 48, 32, 28, LIT, rx=4)
        o.stroke(f'M{X + 34},{Y + 50} V{Y + 74} M{X + 20},{Y + 62} H{X + 48}', INK, 3)
        o.done()

    ctx.layer('window', window, modes=('dark',), motion=[glow(0.5, 1, 2)])
    if lights:
        for g in range(3):
            def bulbs(f, g=g):
                o = Ob(ctx, x, y, s)
                for i, c in enumerate(BULBS):
                    if i % 3 == g:
                        cx, cy = X - 8 + i * 13, Y + 37 + (3 if i % 2 else 0)
                        o.glow(cx, cy, 9, c, 0.4)
                        o.circle(cx, cy, 4.2, c, w=0.45)
                o.done()

            ctx.layer(f'lights{g}', bulbs, motion=[blink(3.6, 0.67, round(g * 1.2, 1))])


# Zwei Kugeln wie ein japanischer Yukidaruma: kurz und rund statt lang gestreckt.
SNOWMAN_BALLS = [(0, -34, 35), (0, -86, 26)]


def snowman(ctx, x, y, s=1.0, wool='#D93A3A', stripe='#FFFFFF'):
    """Schneemann: großer Kopf auf rundem Bauch, Ast-Arme, Strickmütze mit Bommel, Schal mit Fransen.

    wool ist die Farbe von Mütze und Schal, stripe die ihrer Streifen.
    """
    o = Ob(ctx, x, y, s)
    body = ctx.snow('cap')
    shade = ctx.c('#DCE7F3', mix(SNOW['cap'][1], ctx.night, 0.28))
    coal = mix(INK, '#3B3F52', 0.4)
    wl, st = ctx.c(wool), ctx.c(stripe)
    # Ast-Arme hinter dem Bauch, der linke winkt.
    arm = ctx.c('#9A6A45')
    o.iline('M-24,-50 Q-38,-58 -52,-72 M-43,-62 L-53,-60 M-52,-72 L-55,-82 M-52,-72 L-62,-74', arm, 4.6, w=0.55)
    o.iline('M24,-46 Q40,-50 55,-46 M45,-48 L50,-58 M55,-46 L63,-51 M55,-46 L62,-40', arm, 4.6, w=0.55)
    # Kugeln: von unten nach oben, jede mit Schatten unten rechts und Glanzlicht.
    for cx, cy, r in SNOWMAN_BALLS:
        o.circle(cx, cy, r, body)
        o.clip([('c', cx, cy, r)])
        o.path(f'M{n(cx - r)},{n(cy + r * 0.1)} Q{n(cx + r * 0.1)},{n(cy + r * 0.95)} {n(cx + r)},{n(cy - r * 0.25)} '
               f'L{n(cx + r + 4)},{n(cy + r + 4)} L{n(cx - r - 4)},{n(cy + r + 4)} Z', shade, w=0)
        o.unclip()
        o.circle(cx, cy, r, 'none')
        o.hi(cx - r * 0.45, cy - r * 0.5, r * 0.22, r * 0.12, rot=-40)
    # Knöpfe aus Kohle.
    for by in (-40, -24):
        o.circle(0, by, 3.3, coal, w=0)
        o.circle(-0.9, by - 1, 1, '#FFFFFF', w=0, extra=' opacity="0.7"')
    # Gesicht: Kohleaugen mit Glanz, Bäckchen, Karottennase, Lächeln aus Kohlestücken.
    hx, hy = 0, -86
    o.eye(hx - 8.5, hy - 3, 3.4, 4.0, coal)
    o.eye(hx + 8.5, hy - 3, 3.4, 4.0, coal)
    o.blush(hx - 14.5, hy + 6, 4.0)
    o.blush(hx + 15, hy + 8.5, 3.8)
    for i in range(5):
        t = (i - 2) / 2
        o.circle(hx + t * 8.5, hy + 10.5 + (1 - t * t) * 2.8, 1.55, coal, w=0)
    o.path(f'M{hx - 1},{hy - 0.5} Q{hx + 8},{hy + 0.5} {hx + 14},{hy + 3} Q{hx + 8},{hy + 6.5} {hx - 1},{hy + 5.5} '
           f'Q{hx - 3},{hy + 2.5} {hx - 1},{hy - 0.5} Z', ctx.c('#F29E4C'), w=0.5)
    o.stroke(f'M{hx + 5},{hy + 0.4} l0.8,2.2 M{hx + 10},{hy + 1.3} l0.6,1.8', ctx.c('#D9792E'), 1.2)
    # Schal: Band um den Hals, ein Ende hängt vorn mit Fransen herab.
    o.stroke('M9.5,-41 L9,-33.5 M12.5,-41 L12.5,-33 M15.5,-41 L16,-33 M18.5,-41 L19.5,-33.5', mix(wl, INK, 0.12), 2)
    o.path('M5,-66 L18,-65 L20,-39 L8,-40 Z', wl, w=0.7)
    o.stroke('M7,-57 L18.6,-57.4 M7.6,-49 L19.3,-49.3', st, 2.6)
    o.path('M-23,-70 Q0,-60 23,-70 Q25,-65 23,-60 Q0,-51 -23,-60 Q-25,-65 -23,-70 Z', wl, w=0.7)
    o.stroke('M-16,-65.5 L-16,-59 M-5.5,-62 L-5.5,-55.5 M5.5,-62 L5.5,-55.5 M16,-65.5 L16,-59', st, 2.4)
    # Strickmütze mit Umschlag und Bommel.
    o.path('M-20,-105 Q-20,-126 0,-127 Q20,-126 20,-105 Z', wl, w=0.8)
    o.stroke('M-9,-124 Q-12,-114 -11,-107 M9,-124 Q12,-114 11,-107 M0,-127 V-107', mix(wl, INK, 0.18), 1.6)
    o.rect(-24, -110, 48, 10, st, w=0.7, rx=5)
    o.hi(-10, -120, 3.6, 1.7, rot=-30)
    o.circle(0, -128, 8.5, st, w=0.8)
    o.hi(-3, -131, 2.5, 1.3, rot=-30)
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


def birdhouse(ctx, x, y, s=1.0):
    """Vogelhaus auf einem Pfahl mit Schneehaube und einem Rotkehlchen."""
    o = Ob(ctx, x, y, s)
    wood = ctx.c('#B07A4E')
    o.rect(-4, -70, 8, 72, ctx.c('#8B5A3C'), rx=2)
    o.rect(-22, -104, 44, 36, wood, rx=4)
    o.circle(0, -88, 7, INK, w=0)
    o.iline('M-12,-74 H12', ctx.c('#8B5A3C'), 3, w=0.6)
    o.path('M-30,-102 L0,-126 L30,-102 Z', ctx.c('#D93A3A'))
    o.path('M-32,-102 Q-26,-112 -16,-110 L0,-124 L16,-110 Q26,-112 32,-102 Q16,-98 0,-103 Q-16,-98 -32,-102 Z',
           ctx.snow('cap'), w=0.8)
    # Rotkehlchen auf der Sitzstange
    b = o.sub(14, -76)
    b.blob([('e', 0, -9, 9, 8), ('c', 6, -17, 6)], ctx.c('#8B6A50'))
    b.ellipse(3, -7, 5, 5, ctx.c('#E8763A'), w=0)
    b.path('M11,-18 L16,-16 L11,-14 Z', ctx.c('#F7C548'), w=0.5)
    b.circle(8, -18, 1.3, INK, w=0)
    b.path('M-8,-8 L-15,-4 L-8,-4 Z', ctx.c('#8B6A50'), w=0.6)
    b.done()
    o.done()


# Beine des Rentiers (nach links): vorn nah, vorn fern, hinten nah, hinten fern; je Pose ein Pfad mit Knie.
DEER_LEGS = [
    # 0: gestreckt im Galopp, Vorderbeine nach vorn, Hinterbeine nach hinten
    ['M-9,-20 Q-15,-13 -23,-12', 'M-3,-20 Q-9,-11 -17,-8', 'M14,-20 Q21,-13 29,-13', 'M19,-21 Q26,-15 33,-16'],
    # 1: angezogen, Beine unter dem Bauch
    ['M-9,-20 Q-19,-15 -13,-6', 'M-3,-20 Q-12,-13 -5,-5', 'M14,-20 Q23,-14 13,-6', 'M19,-21 Q28,-14 20,-6'],
    # 2: stehend
    ['M-9,-20 L-10,-3', 'M-3,-20 L-3,-3', 'M13,-20 L13,-3', 'M19,-21 L20,-3'],
]


def reindeer(o, nose='red', pose=0, harness=True):
    """Rentier nach links, im Stil der Sticker: runder Körper, großer Kopf, große Augen, Knubbelnase.

    pose 0 gestreckt im Galopp, 1 Beine angezogen, 2 stehend. nose: 'glow' rote Nase, die nachts leuchtet (Rudolph),
    'red' rote Nase ohne Schein, 'dark' braune Nase (Rentier im Wald).
    """
    ctx = o.ctx
    fur = ctx.c('#C68E5E')
    far = ctx.c(mix('#C68E5E', INK, 0.16))
    cream, antler = ctx.c('#F8EDDD', mix('#F8EDDD', fur, 0.5)), ctx.c('#EBCB98', t=0.4)
    hoof = ctx.c('#6E4A35')
    legs = DEER_LEGS[pose]
    # Ferne Beine, Schwänzchen und Geweih hinter Körper und Kopf.
    for i in (1, 3, 0, 2):
        o.iline(legs[i], far if i % 2 else fur, 6.4, w=0.6)
        ex, ey = legs[i].replace('Q', ' ').replace('L', ' ').split()[-1].split(',')
        o.circle(float(ex), float(ey), 3.3, hoof, w=0.45)
    o.blob([('e', 24, -36, 5, 4, -30)], cream, w=0.6)
    o.iline('M-24,-60 Q-27,-67 -31,-72 M-26.5,-66 Q-31,-65.5 -34,-62 M-13,-61 Q-10,-68 -5,-72 M-11,-66.5 Q-6,-66.5 -3,-62',
            antler, 3.6, w=0.55)
    o.ellipse(-34, -55, 6.4, 3.4, fur, w=0.6, rot=-25)
    o.ellipse(-2.5, -57, 6.4, 3.4, fur, w=0.6, rot=25)
    # Körper mit hellem Bauch.
    body = ('e', 3, -28, 20, 13.5, -6)
    o.blob([body], fur, w=0.8)
    o.clip([body])
    o.ellipse(2, -16, 15, 6.5, cream, w=0)
    o.unclip()
    o.hi(10, -37, 4.5, 2.2, rot=-10)
    if harness:
        o.clip([body])
        o.path('M2,-44 Q-2,-28 3,-12 L10,-12 Q5,-28 9,-44 Z', ctx.c('#D93A3A'), w=0.45)
        o.unclip()
    # Kopf mit Schnauze in einer Kontur, Schnauze heller.
    o.blob([('c', -18, -48, 15), ('e', -29, -42, 10.5, 7.8)], fur, w=0.8)
    o.ellipse(-30, -41, 8.2, 5.6, cream, w=0)
    o.hi(-24, -58, 3.6, 1.8, rot=-25)
    o.eye(-23.5, -51, 3.1, 3.9)
    o.eye(-11.5, -51, 3.1, 3.9)
    o.blush(-7, -43, 3.4)
    o.stroke('M-33,-37.5 Q-30.5,-35.5 -28,-37.5', INK, 1.2)
    if nose == 'glow':
        o.glow(-38, -44, 10, '#E5484D', 0.4)
    r = 4.4 if nose == 'glow' else 3.8
    col = {'glow': '#E5484D', 'red': ctx.c('#E5484D', t=0.3), 'dark': ctx.c('#6E4A35')}[nose]
    o.circle(-38, -44, r, col, w=0.5)
    o.circle(-38 - r * 0.32, -44 - r * 0.36, r * 0.3, '#FFFFFF', w=0, extra=f' opacity="{0.6 if ctx.dark else 0.9}"')


def sleigh(ctx, x, y, s=1.0, pose=0):
    """Weihnachtsmann im Schlitten, zwei Rentiere davor; fliegt nach links."""
    o = Ob(ctx, x, y, s)
    red, white, skin, gold = ctx.c('#D93A3A'), ctx.c('#FFFFFF', '#C9CEDC'), ctx.c('#F6D3B3', t=0.32), ctx.c('#F7C548')
    b0, b1 = (2 if pose % 2 else 0), (0 if pose % 2 else 2)
    o.stroke(f'M-21,-49 Q-60,-38 -93,{-58 + b0} M-93,{-58 + b0} Q-128,{-56 + b0} -157,{-66 + b1}', INK, 1.8)
    for i, (dx, dy, nose) in enumerate([(-98, -14, 'red'), (-162, -22, 'glow')]):
        r = o.sub(dx, dy + (2 if (pose + i) % 2 else 0))
        reindeer(r, nose, (pose + i) % 2)
        r.done()
    # Sack, Körper, Arm mit Fäustling an den Zügeln.
    o.blob([('c', 22, -50, 15), ('c', 33, -42, 11)], ctx.c('#B9824F'))
    o.stroke('M14,-62 Q20,-58 28,-62', INK, 2)
    o.hi(18, -58, 4, 2, rot=-30)
    o.circle(0, -46, 16, red)
    o.iline('M-6,-50 L-17,-50', red, 7, w=0.7)
    o.circle(-20, -49.5, 4.6, ctx.c('#3FA34D'), w=0.6)
    # Kopf: freundliches Gesicht, Bart als weiche Wolke, Mütze mit Bommel.
    hx, hy = -3, -71
    o.circle(hx, hy, 13, skin)
    o.eye(hx - 6, hy - 2.5, 2.3, 2.9)
    o.eye(hx + 4.5, hy - 2.5, 2.3, 2.9)
    o.blush(hx - 10.5, hy + 3, 2.8)
    o.blush(hx + 8.5, hy + 3, 2.8)
    o.blob([('c', hx, hy + 13, 9.5), ('c', hx - 8.5, hy + 9, 6), ('c', hx + 8, hy + 9, 6), ('c', hx - 6, hy + 18, 6),
            ('c', hx + 5.5, hy + 18, 6), ('c', hx - 11, hy + 4, 3.6), ('c', hx + 10.5, hy + 4, 3.6)], white, w=0.75)
    o.ellipse(hx - 4, hy + 6, 4.6, 2.8, white, w=0.45, rot=12)
    o.ellipse(hx + 3.5, hy + 6, 4.6, 2.8, white, w=0.45, rot=-12)
    o.circle(hx - 0.3, hy + 3.4, 2.7, ctx.c('#F2A28A'), w=0.45)
    o.circle(hx - 1.1, hy + 2.5, 0.8, '#FFFFFF', w=0, extra=' opacity="0.8"')
    o.path(f'M{hx - 12},{hy - 9} Q{hx - 6},{hy - 27} {hx + 12},{hy - 25} Q{hx + 23},{hy - 22} {hx + 26},{hy - 12} '
           f'L{hx + 18},{hy - 9.5} Q{hx + 6},{hy - 16} {hx - 12},{hy - 9} Z', red)
    o.rect(hx - 15, hy - 14.5, 29, 8.5, white, w=0.6, rx=4.25)
    o.circle(hx + 26, hy - 11, 4.6, white, w=0.7)
    o.hi(hx - 4, hy - 20, 3, 1.5, rot=-20)
    o.path('M-34,-36 Q-38,-30 -34,-10 L32,-10 Q40,-10 40,-20 L40,-42 Q40,-48 33,-46 Q20,-34 -34,-36 Z', red)
    o.stroke('M-32,-28 Q0,-24 34,-36', gold, 3)
    o.iline('M-24,-10 V0 M24,-10 V0', gold, 3, w=0.6)
    o.iline('M-46,-12 Q-52,0 -40,1 L36,1', gold, 3.5, w=0.7)
    o.hi(-26, -30, 4, 2, rot=-10)
    o.done()
    sp = Ob(ctx, x, y, s)
    for i, (dx, dy, r) in enumerate([(58, -30, 5), (78, -22, 3.6), (96, -12, 4.4), (116, -4, 3)]):
        if (i + pose) % 2 == 0 or i == 0:
            sparkle(ctx, dx, dy, r * 1.3, '#F7C548', w=0.5, parent=sp)
        else:
            sp.circle(dx, dy, r * 0.55, '#F7C548', w=0.4)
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


def chick(ctx, x, y, s=1.0, flip=False, shell=False, peck=False):
    """Küken nach rechts; peck neigt es nach vorn, der Schnabel zum Boden."""
    o = Ob(ctx, x, y, s, flip=flip, rot=(-32 if flip else 32) if peck else 0)
    yel = ctx.c('#FFD95E', t=0.28)
    o.iline('M-5,-2 L-7,4 M5,-2 L7,4', ctx.c('#F29E4C'), 2.4, w=0.5)
    o.blob([('c', 0, -19, 19), ('c', 6, -41, 13)], yel)
    o.stroke('M5,-53 Q2,-62 -3,-60 M8,-53 Q10,-62 15,-60', INK, 2.2)
    o.path('M18,-44 L28,-40 L18,-35 Z', ctx.c('#F29E4C'), w=0.6)
    o.eye(10.5, -44.5, 2.8, 3.4)
    o.circle(8, -36, 3, ctx.c('#F4A6AE'), w=0, extra=' opacity="0.8"')
    o.path('M-13,-24 Q-4,-12 7,-21 Q-2,-26 -13,-24 Z', ctx.c('#F7C548'), w=0.6)
    if shell:
        o.path('M-22,-12 L-16,-19 L-10,-12 L-4,-19 L2,-12 L8,-19 L14,-12 L20,-19 L23,-12 Q22,4 0,4 Q-22,4 -22,-12 Z',
               ctx.c('#F6EFE6'), w=0.8)
    o.hi(-7, -28, 4, 6)
    o.done()


def hare(ctx, x, y, s=1.0):
    """Osterhase von der Seite, nach rechts hoppelnd, mit einem Körbchen voll Eier auf dem Rücken."""
    o = Ob(ctx, x, y, s)
    fur, inner, cream = ctx.c('#D9C7B3'), ctx.c('#F4A6AE'), ctx.c('#F6EFE6')
    o.ellipse(12, -76, 6, 21, fur, rot=-34)
    o.ellipse(-14, -5, 17, 5.5, fur, w=0.9)
    o.blob([('e', -16, -24, 19, 17), ('e', 4, -27, 26, 14, -14), ('e', 22, -31, 12, 12), ('e', 26, -9, 6.5, 4.5)], fur)
    o.ellipse(10, -17, 13, 5.5, cream, w=0)
    o.circle(-35, -31, 7.5, ctx.c('#FFFFFF'))
    # Körbchen auf dem Rücken
    for i, (ex, ey, sc, rot) in enumerate([(-15, -43, 0.27, -14), (-6, -45, 0.3, 4), (3, -42, 0.26, 16)]):
        b, a, p = EGG_LOOKS[(i * 2 + 1) % len(EGG_LOOKS)]
        egg(ctx, ex, ey, sc, b, a, p, rot=rot, parent=o)
    o.path('M-20,-46 L8,-46 L5,-34 Q-6,-31 -17,-34 Z', ctx.c('#C98B5E'), w=0.8)
    o.stroke('M-19,-40 L6,-40', ctx.c('#A86F47'), 2)
    o.stroke('M-17,-34 Q-2,-22 16,-28', ctx.c('#A86F47'), 2.2)
    # Kopf mit zweitem Ohr
    o.ellipse(22, -78, 6.5, 22, fur, rot=-16)
    o.ellipse(22, -78, 2.8, 15, inner, w=0, rot=-16)
    o.blob([('c', 30, -50, 14), ('e', 40, -45, 8, 7)], fur)
    o.eye(34, -53.5, 3, 3.7)
    o.ellipse(47.5, -47, 2.4, 2, inner, w=0.4)
    o.stroke('M47,-44 Q45,-40 41,-41', INK, 1.4)
    o.circle(36, -44, 3.6, inner, w=0, extra=' opacity="0.7"')
    o.hi(24, -60, 5, 3)
    o.done()


def basket(ctx, x, y, s=1.0):
    """Osterkorb mit Gras und bunten Eiern."""
    o = Ob(ctx, x, y, s)
    o.iline('M-34,-38 Q0,-96 34,-38', ctx.c('#A86F47'), 5, w=0.8)
    for i, (ex, ey, sc, rot) in enumerate([(-22, -30, 0.5, -16), (0, -36, 0.58, 4), (22, -30, 0.5, 18), (-10, -28, 0.44, -6),
                                           (11, -28, 0.46, 10)]):
        b, a, p = EGG_LOOKS[(i + 1) % len(EGG_LOOKS)]
        egg(ctx, ex, ey, sc, b, a, p, rot=rot, parent=o)
    o.path('M-40,-40 L-34,-50 L-28,-40 L-22,-48 L-16,-40 L-8,-50 L0,-40 L8,-48 L16,-40 L24,-50 L30,-40 L36,-48 L40,-40 Z',
           ctx.c('#7BC67B'), w=0.7)
    o.path('M-44,-42 L44,-42 L36,0 Q0,6 -36,0 Z', ctx.c('#C98B5E'))
    o.stroke('M-41,-28 L41,-28 M-38,-14 L38,-14', ctx.c('#A86F47'), 3)
    o.stroke('M-24,-40 L-22,-2 M0,-40 L0,2 M24,-40 L22,-2', ctx.c('#A86F47'), 2.4)
    o.rect(-46, -48, 92, 10, ctx.c('#B07A4E'), rx=5)
    o.hi(-30, -45, 6, 2, rot=0)
    o.done()


# ---------------------------------------------------------------- Sommer

def sailboat(ctx, x, y, s=1.0, flip=False, wake=False):
    o = Ob(ctx, x, y, s, flip=flip)
    if wake:
        shim = '#FFFFFF' if not ctx.dark else '#7FA2CC'
        o.stroke('M-62,4 q10,-5 20,0 t20,0 M28,6 q10,-5 20,0 t20,0', shim, 2.6, extra=' opacity="0.85"')
    o.iline('M0,-14 V-100', ctx.c('#8B5A3C'), 3.4, w=0.6)
    o.path('M0,-98 L-10,-94 L0,-90 Z', ctx.c('#D93A3A'), w=0.5)
    o.path('M5,-94 L5,-22 Q30,-26 50,-22 Q36,-58 5,-94 Z', ctx.c('#FFFFFF', '#B9C0D2'))
    o.path('M-5,-84 L-5,-24 Q-24,-26 -38,-24 Q-28,-54 -5,-84 Z', ctx.c('#F6EFE6', '#ADA89F'))
    o.stroke('M12,-60 Q22,-50 26,-36', ctx.c('#F4A6AE'), 3)
    o.path('M-44,-18 L46,-18 Q42,-2 30,0 L-30,0 Q-40,-4 -44,-18 Z', ctx.c('#D93A3A'))
    o.stroke('M-40,-11 L42,-11', ctx.c('#FFFFFF'), 3)
    o.hi(12, -78, 2.5, 7, rot=0)
    o.done()


def gull(ctx, x, y, s=1.0, flip=False, pose=0):
    o = Ob(ctx, x, y, s, flip=flip)
    d = 'M-13,0 Q-7,-8 0,-1 Q7,-9 14,-2' if pose == 0 else 'M-13,4 Q-7,-2 0,-1 Q7,-2 14,5'
    o.iline(d, ctx.c('#FFFFFF'), 3.2, w=0.6)
    o.done()


def jetty(ctx, x0, x1, y, s=1.0):
    o = Ob(ctx, 0, y)
    post = ctx.c('#8B5A3C')
    for px in range(int(x0) + 14, int(x1), int(40 * s)):
        o.rect(px - 4 * s, -2, 8 * s, 30 * s, post, rx=2)
    o.rect(x0, -10 * s, x1 - x0, 12 * s, ctx.c('#C98B5E'), rx=3)
    o.stroke(' '.join(f'M{px},{n(-8 * s)} V0' for px in range(int(x0) + 20, int(x1) - 4, int(16 * s))), ctx.c('#A86F47'), 2)
    o.rect(x1 - 10 * s, -36 * s, 7 * s, 30 * s, post, rx=2)
    o.glow(x1 - 6.5 * s, -40 * s, 12 * s, LIT, 0.3)
    o.circle(x1 - 6.5 * s, -40 * s, 5 * s, LIT if ctx.dark else '#F7C548', w=0.6)
    o.done()


# ---------------------------------------------------------------- Herbst

def hedgehog(ctx, x, y, s=1.0, flip=False):
    """Igel nach rechts: runder Stachelrücken mit weichen Spitzen, helles rundes Gesicht, großes Auge, Knubbelnase."""
    o = Ob(ctx, x, y, s, flip=flip)
    spines, light = ctx.c('#8B5E3F'), ctx.c('#B78560')
    face, foot = ctx.c('#F1D7B0', t=0.38), ctx.c('#D9B88E', t=0.38)
    o.ellipse(-12, -1.5, 6, 3.6, foot, w=0.6)
    o.ellipse(14, -1.5, 6, 3.6, foot, w=0.6)
    # Rücken: weiche, abgerundete Stacheln auf einem Halbrund.
    cx, cy, rv, rt, n_ = -3, -2, 24, 33, 9
    a0, a1 = math.pi * 1.0, math.pi * 1.84
    pt = lambda a, r: (cx + r * math.cos(a) * 1.05, cy + r * math.sin(a))
    x0, y0 = pt(a0, rv)
    d = f'M{n(x0)},{n(y0)}'
    for i in range(n_):
        am = a0 + (a1 - a0) * (i + 0.5) / n_
        ae = a0 + (a1 - a0) * (i + 1) / n_
        qx, qy = pt(am, rt)
        ex, ey = pt(ae, rv)
        d += f' Q{n(qx)},{n(qy)} {n(ex)},{n(ey)}'
    d += f' L18,0 L{n(x0)},0 Z'
    o.path(d, spines)
    marks = []
    for i in range(n_ - 1):
        am = a0 + (a1 - a0) * (i + 0.5) / n_
        (sx, sy), (tx, ty) = pt(am, 13), pt(am, 21)
        marks.append(f'M{n(sx)},{n(sy)} L{n(tx)},{n(ty)}')
    o.stroke(' '.join(marks), light, 2.6)
    o.hi(-15, -21, 4.5, 2.2, rot=-35)
    leaf(ctx, -9, -28, 0.85, '#F29E4C', rot=-30, parent=o)
    # Rundes Gesicht mit kurzem Schnäuzchen, Öhrchen oben.
    o.circle(8, -28, 4, face, w=0.6)
    o.circle(8, -28, 1.8, ctx.c('#F4A6AE', t=0.3), w=0)
    o.blob([('c', 16, -14.5, 12.5), ('e', 27, -11.5, 8, 6, -12)], face, w=0.8)
    o.eye(18.5, -18, 3, 3.6)
    o.blush(15.5, -9, 3.2)
    o.stroke('M25.5,-6.5 Q28,-4.5 30.5,-6.5', INK, 1.2)
    o.circle(34.5, -13.5, 3.2, INK, w=0)
    o.circle(33.5, -14.6, 0.9, '#FFFFFF', w=0, extra=' opacity="0.8"')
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


def fence(ctx, x0, x1, fn, step=36, s=1.0):
    wood = ctx.c('#B07A4E')
    xs = list(range(int(x0), int(x1) + 1, int(step * s)))
    o = Ob(ctx, 0, 0)
    for h in (30 * s, 14 * s):
        d = 'M' + ' L'.join(f'{x},{n(fn(x) + 4 - h)}' for x in xs)
        o.iline(d, wood, 6 * s, w=0.8)
    for x in xs:
        y = fn(x) + 4
        a, b, c = 5 * s, 40 * s, 46 * s
        o.path(f'M{n(x - a)},{n(y + 2)} L{n(x - a)},{n(y - b)} L{x},{n(y - c)} L{n(x + a)},{n(y - b)} L{n(x + a)},{n(y + 2)} Z', wood)
    o.done()


def birds(ctx, x, y, count, s=1.0, color=INK, pose=0):
    o = Ob(ctx, x, y, s)
    for i in range(count):
        side = 1 if i % 2 else -1
        dx, dy = side * ((i + 1) // 2) * 16, ((i + 1) // 2) * 10
        if pose == 0:
            d = f'M{dx - 7},{dy - 3} Q{dx - 3},{dy - 5} {dx},{dy} Q{dx + 3},{dy - 5} {dx + 7},{dy - 3}'
        else:
            d = f'M{dx - 7},{dy + 3} Q{dx - 3},{dy + 1} {dx},{dy} Q{dx + 3},{dy + 1} {dx + 7},{dy + 3}'
        o.stroke(d, color, 2.4)
    o.done()


def fog(ctx, y, depth, dx, light='#FFF4DC', dark='#9AA4C0', op=(0.42, 0.2), seed='fog'):
    """Nebelband ohne Kontur, breiter als die Szene, damit beim Ziehen kein Rand sichtbar wird."""
    r = ctx.r(seed)
    col = dark if ctx.dark else light
    x, shapes = -dx - 40, []
    while x < ctx.w + dx + 40:
        rx = r.uniform(50, 90)
        shapes.append(f'<ellipse cx="{n(x)}" cy="{n(y + r.uniform(-4, 6))}" rx="{n(rx)}" ry="{n(depth * r.uniform(0.45, 0.7))}"/>')
        x += rx * 1.1
    body = ''.join(shapes) + f'<rect x="{-dx - 40}" y="{n(y)}" width="{ctx.w + 2 * dx + 80}" height="{n(depth * 0.5)}" rx="{n(depth * 0.25)}"/>'
    ctx.add(f'<g fill="{col}" opacity="{op[1] if ctx.dark else op[0]}">{body}</g>')


# ---------------------------------------------------------------- Halloween

HOUSE_WINDOWS = ['M-38,-86 L-12,-88 L-11,-60 L-37,-58 Z', 'M14,-84 L38,-82 L37,-58 L14,-59 Z']


def house_windows(o, color):
    o.circle(-6, -130, 11, color)
    o.stroke('M-6,-140 V-120 M-16,-130 H4', INK, 2.6)
    o.path(HOUSE_WINDOWS[0], color)
    o.stroke('M-24.5,-87 V-59 M-37.5,-72 H-11.5', INK, 2.6)
    o.path(HOUSE_WINDOWS[1], color)
    o.stroke('M26,-83 V-58', INK, 2.6)


def spooky_house(ctx, x, y, s=1.0):
    o = Ob(ctx, x, y, s)
    win = win_dim(ctx)
    o.path('M20,-138 L23,-178 L38,-176 L35,-132 Z', ctx.c('#8E7FA8'))
    o.path('M-48,2 L-52,-104 L50,-98 L46,2 Z', ctx.c('#A898C2'))
    o.path('M-66,-100 L-8,-176 L64,-96 Q0,-110 -66,-100 Z', ctx.c('#5E4B7A'))
    house_windows(o, win)
    o.path('M-8,2 L-8,-30 Q2,-44 12,-30 L12,2 Z', ctx.c('#6B4A3A'))
    o.circle(7, -14, 2, LIT if ctx.dark else '#F7C548', w=0)
    o.stroke('M-50,-30 L-44,-26 M-48,-48 L-42,-46 M40,-20 L46,-24', ctx.c('#7F6F9C'), 2.6)
    o.done()


def house_glow(ctx, x, y, s):
    o = Ob(ctx, x, y, s)
    o.glow(-24, -72, 30, LIT, 0.28)
    o.glow(27, -72, 28, LIT, 0.28)
    o.glow(-6, -130, 20, LIT, 0.28)
    house_windows(o, LIT)
    o.done()


PUMPKIN_FACE = ['M-17,-24 Q-11,-36 -5,-24 Q-11,-21 -17,-24 Z', 'M5,-24 Q11,-36 17,-24 Q11,-21 5,-24 Z',
                'M-15,-16 Q0,-2 15,-16 Q8,-12 3,-14 L3,-10 L-3,-10 L-3,-14 Q-8,-12 -15,-16 Z']


def pumpkin(ctx, x, y, s=1.0, face=True):
    o = Ob(ctx, x, y, s)
    org = ctx.c('#F29E4C', t=0.3)
    o.iline('M0,-42 Q1,-52 8,-56', ctx.c('#5E8A3A'), 5, w=0.7)
    o.blob([('e', -15, -22, 17, 22), ('e', 15, -22, 17, 22), ('e', 0, -23, 19, 24)], org)
    o.stroke('M-7,-44 Q-15,-22 -7,-1 M7,-44 Q15,-22 7,-1', INK, o.k(0.45))
    if face:
        fc = mix(LIT, '#6B3A1E', 0.55) if ctx.dark else '#6B3A1E'
        for d in PUMPKIN_FACE:
            o.path(d, fc, w=0.4)
    o.hi(-22, -32, 3, 6, rot=15)
    o.done()


def pumpkin_glow(ctx, x, y, s):
    o = Ob(ctx, x, y, s)
    o.glow(0, -24, 40, '#FFB347', 0.22)
    for d in PUMPKIN_FACE:
        o.path(d, LIT, w=0.4)
    o.done()


def ghost(ctx, x, y, s=1.0):
    o = Ob(ctx, x, y, s)
    body = ctx.c('#FFFFFF', '#D6D2E6')
    o.glow(0, -24, 40, '#E8E4FF', 0.12)
    o.path('M-26,10 Q-30,-40 0,-46 Q30,-40 26,10 Q20,3 14,12 Q8,3 0,12 Q-8,3 -14,12 Q-20,3 -26,10 Z', body)
    o.path('M-24,-12 Q-38,-18 -40,-6 Q-34,-4 -26,-4 Z', body, w=0.8)
    o.eye(-8, -22, 3.6, 4.6)
    o.eye(8, -22, 3.6, 4.6)
    o.ellipse(0, -11, 4, 3, INK, w=0)
    o.circle(-15, -14, 3.6, ctx.c('#F4A6AE'), w=0, extra=' opacity="0.8"')
    o.circle(15, -14, 3.6, ctx.c('#F4A6AE'), w=0, extra=' opacity="0.8"')
    o.hi(-12, -36, 6, 3.5)
    o.done()


BAT_WINGS = ['M-6,-4 Q-14,-14 -27,-9 Q-22,-5 -24,1 Q-19,-2 -16,5 Q-13,0 -9,5 Q-8,1 -5,3 Z',
             'M-6,-4 Q-13,-1 -21,9 Q-16,6 -13,12 Q-11,7 -7,10 Q-6,5 -4,5 Z']


def bat(ctx, x, y, s=1.0, flip=False, rot=0, pose=0, parent=None):
    """Freundliche Fledermaus: runder Körper, große helle Augen, Bäckchen; pose 0 Flügel oben, 1 unten."""
    o = parent.sub(x, y, s, flip=flip, rot=rot) if parent else Ob(ctx, x, y, s, flip=flip, rot=rot)
    col = ctx.c('#6E5A92', '#3E3152')
    wing = BAT_WINGS[pose]
    o.path(wing, col, w=0.7)
    o.p.append(f'<g transform="scale(-1 1)"><path d="{wing}" fill="{col}"{o._st(0.7)}/></g>')
    o.blob([('e', 0, 0.5, 8.5, 9.5), ('p', 'M-7.5,-4 L-7.5,-14 L-2,-8.5 Z M7.5,-4 L7.5,-14 L2,-8.5 Z')], col, w=0.7)
    white = LIT if ctx.dark else '#FFFFFF'
    for ex in (-3.3, 3.3):
        o.ellipse(ex, -1.5, 2.7, 3.1, white, w=0)
        o.ellipse(ex + 0.2, -1, 1.6, 2.1, INK, w=0)
        o.circle(ex + 0.8, -2, 0.65, '#FFFFFF', w=0)
    o.ellipse(-5.6, 3.2, 1.8, 1.1, ctx.c('#F4A6AE', t=0.2), w=0, extra=' opacity="0.9"')
    o.ellipse(5.6, 3.2, 1.8, 1.1, ctx.c('#F4A6AE', t=0.2), w=0, extra=' opacity="0.9"')
    o.path('M0.4,4.2 L2.2,4.2 L1.3,6.2 Z', '#FFFFFF', w=0)
    o.stroke('M-2,3.8 Q0,5.2 2.4,3.8', mix(col, '#FFFFFF', 0.55), 0.9)
    o.done()


def pickets(ctx, x0, x1, fn, s=1.0):
    col = ctx.c('#F6EFE6', t=0.55)
    o = Ob(ctx, 0, 0)
    xs = list(range(int(x0), int(x1) + 1, int(18 * s)))
    for h in (28 * s, 12 * s):
        o.iline('M' + ' L'.join(f'{x},{n(fn(x) + 4 - h)}' for x in xs), col, 5 * s, w=0.7)
    for i, x in enumerate(xs):
        y = fn(x) + 4
        tilt = (-4, 2, -1, 3, 0)[i % 5] * s
        a, b, c = 5 * s, 36 * s, 44 * s
        o.path(f'M{n(x - a)},{n(y + 2)} L{n(x - a + tilt * 0.3)},{n(y - b)} L{n(x + tilt)},{n(y - c)} '
               f'L{n(x + a + tilt * 0.3)},{n(y - b)} L{n(x + a)},{n(y + 2)} Z', col, w=0.8)
    o.done()


CAT_EYES = [(-5.5, -96), (5.5, -96)]


def cat_on_post(ctx, x, y, s=1.0):
    """Pfosten mit flacher Kappe, darauf eine schwarze Katze von vorn; die offenen Augen sind eine Ebene."""
    o = Ob(ctx, x, y, s)
    o.rect(-9, -48, 18, 50, ctx.c('#F6EFE6', t=0.55), rx=2)
    o.rect(-13, -55, 26, 9, ctx.c('#E4DACB', t=0.55), rx=3)
    cat = ctx.c('#3B3346', '#120D1A')
    pink = ctx.c('#F4A6AE', t=0.6)
    o.iline('M10,-58 Q28,-58 27,-74 Q26,-86 18,-88', cat, 5, w=0.8)
    o.blob([('e', 0, -73, 12.5, 18), ('e', 0, -61, 16, 7.5)], cat)
    o.path('M-12,-99 L-11,-114 L-2,-107 Z M12,-99 L11,-114 L2,-107 Z', cat, w=0.8)
    o.circle(0, -95, 13, cat, w=0.9)
    o.path('M-9.5,-104 L-9,-110 L-5,-106 Z M9.5,-104 L9,-110 L5,-106 Z', pink, w=0)
    o.stroke('M-5,-55 V-60 M5,-55 V-60', mix(cat, '#FFFFFF', 0.3), 1.2)
    # geschlossene Augen: zu sehen, wenn die Augen-Ebene kurz aus ist
    lid = mix(cat, '#FFFFFF', 0.4)
    for ex, ey in CAT_EYES:
        o.stroke(f'M{ex - 3.4},{ey} Q{ex},{ey + 2} {ex + 3.4},{ey}', lid, 1.5)
    o.path('M-1.6,-90.5 L1.6,-90.5 L0,-88.5 Z', pink, w=0)
    o.stroke('M-4,-89 L-13,-91 M-4,-87 L-13,-85 M4,-89 L13,-91 M4,-87 L13,-85', mix(cat, '#FFFFFF', 0.45), 0.9)
    o.done()


def cat_eyes(ctx, x, y, s):
    o = Ob(ctx, x, y, s)
    eye = '#C8E04A' if not ctx.dark else '#D9F25A'
    for ex, ey in CAT_EYES:
        o.ellipse(ex, ey, 3.8, 3.4, eye, w=0.35)
        o.ellipse(ex, ey + 0.2, 1.9, 2.6, INK, w=0)
        o.circle(ex + 0.9, ey - 1, 0.8, '#FFFFFF', w=0)
    o.done()


# ---------------------------------------------------------------- Silvester

def building(ctx, x, base, w, h, color, roof, door, rnd, s=1.0, row=0):
    """Haus der Skyline, w und h in Szeneneinheiten. Fenster werden für die blinkenden Ebenen gemerkt."""
    o = Ob(ctx, x, base, s)
    w, h = w / s, h / s
    col = ctx.c(color, t=0.5)
    if roof == 'gable':
        o.path(f'M{n(-w / 2 - 4)},{n(-h + 2)} L0,{n(-h - w * 0.45)} L{n(w / 2 + 4)},{n(-h + 2)} Z', ctx.c('#D98B6B', t=0.5))
    elif roof == 'step':
        q = w / 6
        o.path(f'M{n(-w / 2)},{n(-h)} V{n(-h - 10)} H{n(-w / 2 + q)} V{n(-h - 20)} H{n(-q)} V{n(-h - 30)} H{n(q)} '
               f'V{n(-h - 20)} H{n(w / 2 - q)} V{n(-h - 10)} H{n(w / 2)} V{n(-h)} Z', col)
    o.rect(-w / 2, -h, w, h + 4, col, rx=2)
    lit, dim = (LIT if ctx.dark else '#F7C548'), (mix(col, INK, 0.3) if ctx.dark else mix(color, '#FFFFFF', 0.55))
    cols = max(1, int((w - 10) // 14))
    x0 = -((cols - 1) * 14) / 2
    yy = -h + 12
    while yy < -18:
        for i in range(cols):
            on = rnd.random() < (0.5 if ctx.dark else 0.25)
            o.rect(x0 + i * 14 - 3.5, yy, 7, 9, lit if on else dim, w=0, rx=1.5)
            ctx.wins.append(dict(x=x + s * (x0 + i * 14 - 3.5), y=base + s * yy, w=7 * s, h=9 * s, on=on, row=row))
        yy += 17
    if door:
        o.rect(-6, -16, 12, 18, ctx.c('#8B5A3C', t=0.5), w=0.6, rx=2)
    o.done()
    top = h + (w * 0.45 if roof == 'gable' else 30 if roof == 'step' else 0)
    ctx.boxes.append((row, x - s * (w / 2 + 4), base - s * top, x + s * (w / 2 + 4), base + 4))


def tv_tower(ctx, x, base, h, s=1.0):
    o = Ob(ctx, x, base, s)
    h = h / s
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
    o.circle(0, -h + 2, 4, ctx.c('#B05A5E', '#6E3A4A'), w=0.5)
    o.hi(-8, -h * 0.75 - 10, 5, 3)
    o.done()
    ctx.boxes.append((0.5, x - 24 * s, base - s * h, x + 24 * s, base))
    return x, base - s * (h - 2)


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
    ctx.boxes.append((0.5, x - 24 * s, base - 206 * s, x + 24 * s, base))


def skyline(ctx, base, tower_x, church_x, tower_h, s=1.0):
    rnd = ctx.r('skyline')
    pal = ['#B9C4E4', '#D7C5EA', '#F3D3B8', '#C9E0D8', '#F0C7CF', '#E8DDB5']
    W = ctx.w
    x = -16 + rnd.uniform(0, 20)
    while x < W + 30:
        w = rnd.choice([42, 48, 56, 64]) * s
        if abs(x + w / 2 - church_x) > 40 * s:
            building(ctx, x + w / 2, base - 6, w, rnd.uniform(118, 178) * s, mix(rnd.choice(pal), '#8A90B8', 0.25),
                     rnd.choice(['flat', 'flat', 'step']), False, rnd, s, row=0)
        x += w + rnd.choice([2, 8, 14]) * s
    tip = tv_tower(ctx, tower_x, base, tower_h, s)
    church(ctx, church_x, base, 0.95 * s)
    x = -10 + rnd.uniform(0, 30)
    while x < W + 30:
        w = rnd.choice([40, 46, 52, 60]) * s
        if abs(x + w / 2 - church_x) > 34 * s:
            building(ctx, x + w / 2, base, w, rnd.uniform(60, 104) * s, rnd.choice(pal),
                     rnd.choice(['gable', 'gable', 'flat', 'step']), True, rnd, s, row=1)
        x += w + rnd.uniform(18, 46) * s
    return tip


def firework(ctx, x, y, r, c1, c2, rays=12, rot=0):
    o = Ob(ctx, x, y, rot=rot)
    for i in range(rays):
        a = 2 * math.pi * i / rays
        lng = i % 2 == 0
        r0, r1 = r * 0.34, r * (1 if lng else 0.7)
        c, s = math.cos(a), math.sin(a)
        o.iline(f'M{n(c * r0)},{n(s * r0)} L{n(c * r1)},{n(s * r1)}', c1 if lng else c2, 3.8, w=0.6)
        if lng:
            o.circle(c * (r1 + 8), s * (r1 + 8), 3.6, c2, w=0.5)
    for i in range(rays):
        a = 2 * math.pi * (i + 0.5) / rays
        o.circle(math.cos(a) * r * 0.86, math.sin(a) * r * 0.86, 1.6, '#FFFFFF' if not ctx.dark else LIT, w=0)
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
    """ds-seasons cabin.ts: Hütte im Schnee. Weihnachten mit Lichterkette, Baum und Weihnachtsmann, Winter ohne."""
    W, H, P, F = ctx.w, ctx.gy, ctx.pick, ctx.F
    if winter:
        ctx.night = '#1B2542'
        sky(ctx, ('#BFDDF3', '#EEF6FC'), ('#16213B', '#2E3D66'))
    else:
        sky(ctx, ('#CFE3F5', '#F1F7FC'), ('#18203A', '#34406A'))
    if ctx.dark:
        moon(ctx, P(305, 1090), P(124, 118), P(26, 30), crescent=winter)
    else:
        if winter:
            sun(ctx, P(310, 1090), P(122, 116), P(22, 26), color='#F9D96E')
        cloud(ctx, P(78, 250), P(170, 150), P(0.95, 1.15))
        cloud(ctx, P(250, 760), P(250, 230), P(0.7, 0.8), flip=True)
    star_layers(ctx, P(14, 28), 40, H * 0.5)
    back = wave(H - P(262, 290), (18, 520, 0.5), (7, 210, 1.3))
    ground(ctx, back, ctx.snow('back'))
    firs = P([(44, 0.9), (318, 0.75), (354, 1.05)] if not winter else [(40, 1.0), (98, 0.72), (356, 0.9)],
             [(50, 1.25), (140, 0.95), (620, 1.0), (930, 1.2), (1010, 0.9), (1190, 1.35)] if not winter else
             [(50, 1.3), (140, 0.95), (760, 1.15), (838, 0.85), (1100, 1.25), (1200, 0.95)])
    for fx, fs in firs:
        fir(ctx, fx, back(fx) + 4, fs, snow=True)
    if winter and ctx.wide:
        fir(ctx, 680, back(680) + 4, 0.75, snow=True)
        birdhouse(ctx, 960, back(960) + 10, 1.25)
        deer = Ob(ctx, 640, back(640) + 6, 1.3, flip=True)
        reindeer(deer, nose='dark', pose=2, harness=False)
        deer.done()
    cx = P(186 if not winter else 236, 400 if not winter else 450)
    cs = P(1.0, 1.1 * F)
    cabin(ctx, cx, back(cx) + 10, cs, lights=not winter)
    front = wave(H - P(190, 200), (20, 600, 2.0), (6, 180, 0.2))
    ground(ctx, front, ctx.snow('front'))
    ground_marks(ctx, front, 'snow', '', P(9, 22))
    if winter:
        if ctx.wide:
            pond(ctx, 620, front(620) + 90, 1.4)
        sx = P(108, 860)
        snowman(ctx, sx, front(sx) + 6, P(0.95, 1.05 * F), wool='#5BB8E8')
        sled(ctx, P(300, 1060), front(P(300, 1060)) + 4, 0.9 * F)
        for bx, bs in P([(360, 0.8)], [(1220, 0.9 * F), (250, 0.75 * F)]):
            bush(ctx, bx, front(bx) + 4, bs, fill='#3FA34D', snow=True)
        if ctx.wide:
            fir(ctx, 36, front(36) + 6, 1.15 * F, snow=True)
        cabin_layers(ctx, cx, back(cx) + 10, cs, lights=False)
    else:
        tx = P(312, 760)
        ts = P(0.95, 1.1 * F)
        fir(ctx, tx, front(tx) + 4, ts, deco=True)
        for gx, gs, b, rb in [(-42, 0.8, '#5BB8E8', '#F7C548'), (40, 0.9, '#E5484D', '#FFFFFF'), (66, 0.65, '#B48BE0', '#F7C548')]:
            gift(ctx, tx + gx * F, front(tx + gx * F) + 6, gs * F, b, rb)
        fir(ctx, P(32, 44), front(P(32, 44)) + 6, 1.15 * F, snow=True)
        if ctx.wide:
            fir(ctx, 1230, front(1230) + 6, 1.0 * F, snow=True)
            snowman(ctx, 1070, front(1070) + 6, 0.85 * F)
            bush(ctx, 230, front(230) + 4, 0.8 * F, fill='#3FA34D', snow=True)
        cabin_layers(ctx, cx, back(cx) + 10, cs, lights=True)
        tree_light_layers(ctx, tx, front(tx) + 4, ts)
        ss = P(0.78, 1.0 * F)
        ctx.layer('santa', lambda f: sleigh(ctx, 0, 0, ss, f), frames=2, fsec=0.2,
                  cross=cross(60, 24, 4, P(262, 250), P(196, 170), ltr=False), motion=[bob(3, 1.2)])
    snow_particles(ctx)


def winter(ctx):
    christmas(ctx, winter=True)


def newyear(ctx):
    """ds-seasons newyear.ts: Stadt bei Nacht, Feuerwerk links und rechts oben im 12-s-Zyklus, Fenster blinken."""
    W, H, P, F = ctx.w, ctx.gy, ctx.pick, ctx.F
    ctx.night = '#171C36'
    ctx.wins, ctx.boxes = [], []
    sky(ctx, ('#C9C3EC', '#F7DDE0'), ('#141A33', '#2E3262'))
    star_layers(ctx, P(14, 30), 30, H * 0.45)
    # Funkelnde bunte Sternchen über der Stadt, auch tags.
    r = ctx.r('spark')
    cols = ['#F7C548', '#F4A6AE', '#5BB8E8', '#B48BE0']
    for i in range(P(6, 12)):
        c = cols[i % 4]
        sz = r.uniform(4, 6.5)
        sec = r.choice((2.4, 3.2, 4.0))
        ctx.layer(f'glitter{i}', lambda f, c=c: sparkle(ctx, 0, 0, 6.5, c), at=(r.uniform(20, W - 20), r.uniform(H * 0.36, H * 0.56)),
                  k=sz / 6.5, sprite=f'glitter{i % 4}', motion=[glow(0.15, 1, sec, round(r.uniform(0, sec), 2))])
    # Feuerwerk: je Rakete 0,8 s Aufstieg und 2,5 s Blüte, versetzt im 12-s-Zyklus.
    base = H - 196
    launch = base - P(150, 170)
    shows = P([(84, 196, 46, '#F7C548', '#F4A6AE', 0), (306, 232, 40, '#5BB8E8', '#F7C548', 3),
               (122, 312, 32, '#F4A6AE', '#B48BE0', 6), (286, 140, 50, '#E5484D', '#F7C548', 9)],
              [(170, 190, 54, '#F7C548', '#F4A6AE', 0), (1090, 230, 58, '#5BB8E8', '#F7C548', 2),
               (420, 300, 40, '#7BC67B', '#F7C548', 4), (900, 160, 48, '#F4A6AE', '#B48BE0', 6),
               (260, 340, 36, '#E5484D', '#F7C548', 8), (1180, 360, 42, '#B48BE0', '#5BB8E8', 10)])
    for i, (bx, by, br, c1, c2, at) in enumerate(shows):
        br *= P(1, 1.15)
        ctx.layer(f'firework{i}', lambda f, br=br, c1=c1, c2=c2, i=i: firework(ctx, 0, 0, br, c1, c2, 12 if br > 30 else 10, i * 9),
                  at=(bx, by), motion=[burst(12, at, 0.8, 2.5, (bx + (-14 if i % 2 else 14), launch))])
    tip = skyline(ctx, base, P(250, 780), P(96, 300), P(250, 300), P(1, 1.2))
    front = wave(H - 168, (12, 640, 1.0), (5, 230, 0.4))
    ground(ctx, front, ctx.c('#A9CFA0'))
    ground_marks(ctx, front, 'grass', '#A9CFA0', P(12, 28))
    for tx, ts in P([(30, 0.7), (360, 0.62)], [(60, 0.75 * F), (520, 0.6 * F), (1050, 0.7 * F), (1230, 0.62 * F)]):
        round_tree(ctx, tx, front(tx) + 6, ts, crown='#5FA67A')
        ctx.boxes.append((2, tx - 72 * ts, front(tx) + 6 - 160 * ts, tx + 72 * ts, H))
    for bx, bs in P([(150, 0.6), (270, 0.5)], [(240, 0.6 * F), (330, 0.5 * F), (860, 0.6 * F), (930, 0.5 * F)]):
        bush(ctx, bx, front(bx) + 4, bs, fill='#5FA67A')
        ctx.boxes.append((2, bx - 46 * bs, front(bx) + 4 - 54 * bs, bx + 46 * bs, H))
    for rx in P([200], [700, 712]):
        rocket(ctx, rx, front(rx) + 4, 0.9 * F)
        ctx.boxes.append((2, rx - 16 * F, front(rx) - 70 * F, rx + 16 * F, H))
    confetti(ctx, P(10, 22), H * 0.78, H * 0.95)
    # Fenster, die an- und ausgehen: nur dunkle Fenster, die nichts verdeckt.
    def hidden(wd):
        return any(row > wd['row'] and wd['x'] < x1 and wd['x'] + wd['w'] > x0 and wd['y'] < y1 and wd['y'] + wd['h'] > y0
                   for row, x0, y0, x1, y1 in ctx.boxes)

    cand = [wd for wd in ctx.wins if not wd['on'] and not hidden(wd)]
    r = ctx.r('blink')
    groups = [[], [], []]
    for wd in cand:
        if r.random() < 0.5:
            groups[r.randrange(3)].append(wd)
    lit = LIT if ctx.dark else '#F7C548'
    for g, (sec, on, ph) in enumerate([(6, 0.55, 0), (8, 0.5, 3), (10, 0.6, 6.5)]):
        def draw(f, g=g):
            ctx.add(''.join(f'<rect x="{n(wd["x"], 2)}" y="{n(wd["y"], 2)}" width="{n(wd["w"], 2)}" height="{n(wd["h"], 2)}" '
                            f'rx="{n(1.5 * wd["w"] / 7, 2)}" fill="{lit}"/>' for wd in groups[g]))

        ctx.layer(f'windows{g}', draw, motion=[blink(sec, on, ph)])

    def beacon(f):
        o = Ob(ctx, tip[0], tip[1], P(1, 1.2))
        o.glow(0, 0, 12, '#E5484D', 0.45)
        o.circle(0, 0, 4, '#E5484D', w=0.5)
        o.done()

    ctx.layer('beacon', beacon, motion=[blink(2, 0.5)])


def spring(ctx):
    """ds-seasons spring.ts: Wiese mit Tulpen, Kirschbaum in Blüte, Wolken, Blütenblätter, zwei Schmetterlinge."""
    W, H, P, F = ctx.w, ctx.gy, ctx.pick, ctx.F
    ctx.night = '#15263A'
    sky(ctx, ('#CDEBF7', '#FBF1F4'), ('#142638', '#2A4A5E'))
    if ctx.dark:
        moon(ctx, P(305, 1090), P(124, 118), P(24, 28), crescent=True)
    else:
        sun(ctx, P(310, 1100), P(122, 118), P(24, 28))
    star_layers(ctx, P(10, 22), 40, H * 0.48)
    cloud_layer(ctx, 'cloud0', P(80, 300), P(176, 160), P(0.9, 1.1 * F), dx=P(26, 60), sec=80)
    cloud_layer(ctx, 'cloud1', P(250, 800), P(262, 230), P(0.62, 0.8 * F), flip=True, dx=P(22, 50), sec=64, ph=20)
    back = wave(H - P(250, 270), (18, 560, 0.8), (6, 200, 2.1))
    ground(ctx, back, ctx.c('#B5DE95'))
    for tx, ts in P([(338, 0.72)], [(600, 0.8 * F), (720, 0.6 * F), (1236, 0.82 * F)]):
        round_tree(ctx, tx, back(tx) + 6, ts, crown='#6FBF5E')
    front = wave(H - P(184, 196), (14, 620, 2.4), (5, 170, 0.3))
    ground(ctx, front, ctx.c('#86C96E'))
    ground_marks(ctx, front, 'grass', '#86C96E', P(12, 28))
    r = ctx.r('tulips')
    cols = ['#D93A3A', '#F4A6AE', '#F7C548', '#B48BE0', '#F29E4C']
    rows = P([(176, 384)], [(380, 660), (860, 1150)])
    i = 0
    for x0, x1 in rows:
        x = x0
        while x < x1:
            if i % 4 == 3:
                daffodil(ctx, x, front(x) + 8, r.uniform(0.85, 1.05) * F, lean=r.uniform(-8, 8))
            else:
                tulip(ctx, x, front(x) + 8, r.uniform(0.8, 1.05) * F, cols[i % len(cols)], lean=r.uniform(-8, 8))
            x += r.uniform(20, 28) * F
            i += 1
    for bx in P([30], [60, 780, 1240]):
        bush(ctx, bx, front(bx) + 4, 0.8 * F, fill='#5BB050')
    for dx in P([80, 140], [120, 300, 700, 1200]):
        daisy(ctx, dx, front(dx) + 14, 1.0 * F)
    # Kirschbäume wiegen sich (8 s).
    for j, (cx, cs) in enumerate(P([(88, 1.25)], [(200, 1.45 * 1.2), (1050, 1.1 * 1.2)])):
        ctx.layer(f'cherry{j}', lambda f, cs=cs, j=j: round_tree(ctx, 0, 0, cs, crown='#F4A6AE', shade='#E98A96',
                                                                   flowers=('#FFFFFF', '#E5484D'), seed=j),
                  at=(cx, back(cx) + 6), pivot=(0, 0), motion=[sway(1.4, 8, j * 2.5)])
    # Zwei Schmetterlinge auf eigenen Bahnen (40 s und 52 s), Flügel in zwei Posen.
    flies = P([(300, H - 360, 0.9, '#B48BE0', '#F4A6AE', -12, 40, 30, 18), (330, H - 430, 0.72, '#F7C548', '#F29E4C', 14, 52, 26, 16)],
              [(760, H - 400, 1.0 * F, '#B48BE0', '#F4A6AE', -12, 40, 60, 26), (860, H - 470, 0.8 * F, '#F7C548', '#F29E4C', 14, 52, 50, 22),
               (300, H - 480, 0.85 * F, '#5BB8E8', '#B48BE0', -6, 46, 44, 20)])
    for j, (bx, by, bs, c1, c2, rot, sec, dx, amp) in enumerate(flies):
        ctx.layer(f'butterfly{j}', lambda f, bs=bs, c1=c1, c2=c2, rot=rot: butterfly(ctx, 0, 0, bs, c1, c2, rot, f),
                  at=(bx, by), frames=2, fsec=0.2, modes=('light',),
                  motion=[drift(dx, sec, j * 7), bob(amp, sec / 2, j * 5), bob(2.5, 1.2)])
    r = ctx.r('ff')
    pts = []
    for _ in range(P(6, 10)):
        fx = r.uniform(20, W - 20)
        pts.append((fx, front(fx) - r.uniform(40, 110)))
    firefly_layers(ctx, pts)
    petal_particles(ctx)


def butterfly(ctx, x, y, s, c1, c2, rot, pose=0):
    o = Ob(ctx, x, y, s, rot=rot)
    q = 1 if pose == 0 else 0.4
    o.ellipse(-8 * q, 8, 7 * q, 6, ctx.c(c2), w=0.7, rot=20)
    o.ellipse(8 * q, 8, 7 * q, 6, ctx.c(c2), w=0.7, rot=-20)
    o.ellipse(-11 * q, -6, 11 * q, 9, ctx.c(c1), w=0.8, rot=-25)
    o.ellipse(11 * q, -6, 11 * q, 9, ctx.c(c1), w=0.8, rot=25)
    o.circle(-12 * q, -7, 3 * q, '#FFFFFF', w=0, extra=' opacity="0.85"')
    o.circle(12 * q, -7, 3 * q, '#FFFFFF', w=0, extra=' opacity="0.85"')
    o.ellipse(0, 1, 3, 11, INK, w=0)
    o.stroke('M-1,-9 Q-4,-17 -8,-19 M1,-9 Q4,-17 8,-19', INK, 1.6)
    o.done()


def easter(ctx):
    """ds-seasons easter.ts: Osterwiese mit Eiern, Küken, Osterstrauch; der Osterhase hoppelt alle 40 s vorbei."""
    W, H, P, F = ctx.w, ctx.gy, ctx.pick, ctx.F
    ctx.night = '#2A2850'
    sky(ctx, ('#D5EEF6', '#FBF6E6'), ('#262A4E', '#55497A'))
    if ctx.dark:
        moon(ctx, P(305, 1090), P(124, 118), P(26, 30))
    else:
        sun(ctx, P(310, 1100), P(122, 118), P(24, 28))
    star_layers(ctx, P(9, 20), 40, H * 0.42)
    cloud_layer(ctx, 'cloud0', P(84, 300), P(172, 158), P(0.9, 1.1 * F), dx=P(16, 30), sec=60)
    cloud_layer(ctx, 'cloud1', P(260, 780), P(250, 226), P(0.6, 0.8 * F), flip=True, dx=P(14, 26), sec=60, ph=30)
    back = wave(H - P(246, 268), (16, 540, 1.6), (6, 190, 0.2))
    ground(ctx, back, ctx.c('#C3E6A3'))
    for tx, ts in P([(330, 0.82)], [(170, 1.15 * 1.2), (1110, 0.9 * 1.2)]):
        egg_tree(ctx, tx, back(tx) + 6, ts)
    for bx, bs in P([(60, 0.9)], [(560, 0.9 * F), (660, 0.7 * F), (880, 0.85 * F)]):
        bush(ctx, bx, back(bx) + 4, bs, fill='#7BC67B')
    front = wave(H - P(180, 196), (12, 640, 0.6), (5, 210, 2.2))
    ground(ctx, front, ctx.c('#9BD47F'))
    ground_marks(ctx, front, 'grass', '#9BD47F', P(12, 28))
    bx = P(254, 720)
    basket(ctx, bx, front(bx) + 10, P(0.9, 0.95 * F))
    chicks = P([(92, 0.85, False, False), (150, 0.7, True, True), (196, 0.62, True, False)],
               [(400, 0.9 * F, False, False), (470, 0.72 * F, True, True), (1000, 0.85 * F, True, False), (560, 0.62 * F, True, False)])
    for cx, cs, flip, shell in chicks:
        if shell:
            chick(ctx, cx, front(cx) + 8, cs, flip=flip, shell=True)
    eggs = P([(36, 0.72, -10), (330, 0.78, -6)],
             [(110, 0.75 * F, -10), (280, 0.62 * F, 12), (850, 0.66 * F, 8), (1210, 0.76 * F, 6)])
    for i, (ex, es, rot) in enumerate(eggs):
        b, a, p = EGG_LOOKS[i % len(EGG_LOOKS)]
        egg(ctx, ex, front(ex) + 12, es, b, a, p, rot=rot)
        tuft(ctx, ex - 12 * F, front(ex) + 14, 0.9 * F, '#6FBF5E')
        tuft(ctx, ex + 10 * F, front(ex) + 16, 0.8 * F, '#6FBF5E')
    r = ctx.r('daisy')
    for _ in range(P(6, 16)):
        dx = r.uniform(10, W - 10)
        daisy(ctx, dx, front(dx) + r.uniform(30, 110), 0.9 * F, petal='#FFFFFF' if r.random() < 0.7 else '#F4A6AE')
    # Küken picken (3 s): fünf Sechstel stehen, ein Sechstel picken, jedes zu seiner Zeit.
    j = 0
    for cx, cs, flip, shell in chicks:
        if shell:
            continue
        order = [0] * 6
        order[(2 * j + 5) % 6] = 1
        ctx.layer(f'chick{j}', lambda f, cs=cs, flip=flip: chick(ctx, 0, 0, cs, flip=flip, peck=f == 1),
                  at=(cx, front(cx) + 8), frames=2, fsec=0.5, order=order)
        j += 1
    r = ctx.r('ff')
    pts = []
    for _ in range(P(4, 8)):
        fx = r.uniform(20, W - 20)
        pts.append((fx, front(fx) - r.uniform(40, 100)))
    firefly_layers(ctx, pts)
    # Der Osterhase hoppelt in 14 s quer über die Wiese, einmal alle 40 s; ein Sprung dauert 1 s.
    hy = P(H - 104, H - 100)
    ctx.layer('hare', lambda f: hare(ctx, 0, 0, P(1.0, 1.0 * F)), cross=cross(40, 14, 3, hy, hy, ltr=True),
              motion=[hop(P(16, 22), 1)])


def summer(ctx):
    """ds-seasons summer.ts: See mit Steg, Schilf und Sonnenblumen; Boot treibt vorbei, Möwen gleiten, Wasser glitzert."""
    W, H, P, F = ctx.w, ctx.gy, ctx.pick, ctx.F
    ctx.night = '#13213F'
    sky(ctx, ('#95D0F0', '#E3F4FB'), ('#12203D', '#2C4472'))
    mx = P(280, 840)
    if ctx.dark:
        moon(ctx, mx, P(150, 140), P(30, 34))
    else:
        sun(ctx, P(310, 1110), P(126, 120), P(26, 30))
    star_layers(ctx, P(12, 26), 40, H * 0.5)
    cloud_layer(ctx, 'cloud0', P(80, 320), P(176, 156), P(0.9, 1.15 * F), dx=P(30, 70), sec=100)
    cloud_layer(ctx, 'cloud1', P(240, 700), P(250, 110), P(0.6, 0.8 * F), flip=True, dx=P(24, 60), sec=80, ph=30)
    hills = wave(H - 350, (16, 360, 0.9), (8, 150, 2.5))
    ground(ctx, hills, ctx.c('#9CCFAE'))
    for tx, ts in P([(54, 0.42), (82, 0.34)], [(140, 0.45), (176, 0.36), (420, 0.4), (900, 0.42), (1160, 0.44), (1196, 0.34)]):
        round_tree(ctx, tx, hills(tx) + 4, ts, crown='#5FA67A')
    lake_y = H - 322
    water = ctx.c('#6FC2E0', '#2B4A73')
    ctx.add(f'<path d="M-20,{lake_y} H{W + 20} V{H + 20} H-20 Z" fill="{water}" stroke="{INK}" stroke-width="{SW}"/>')
    front = wave(H - 192, (10, 520, 0.4), (5, 170, 1.7))
    ground(ctx, front, ctx.c('#8FCB6B'))
    ground_marks(ctx, front, 'grass', '#8FCB6B', P(12, 28))
    for tx in P([150, 220], [320, 420, 760, 880]):
        tuft(ctx, tx, front(tx) + 12, 1.0 * F, '#6FB24E')
    r = ctx.r('daisy')
    for _ in range(P(5, 12)):
        dx = r.uniform(10, W - 10)
        daisy(ctx, dx, front(dx) + r.uniform(40, 120), 0.9 * F)
    # Wasser glitzert: zwei Gruppen von Glanzstrichen im Wechsel (4 s).
    r = ctx.r('shimmer')
    shim = '#FFFFFF' if not ctx.dark else '#7FA2CC'
    lines = [[], []]
    for i in range(P(16, 38)):
        x, l = r.uniform(10, W - 40), r.uniform(10, 26)
        y = r.uniform(lake_y + 14, min(front(x), front(x + l)) - 12)
        lines[i % 2].append(f'M{n(x)},{n(y)} h{n(l)}')
    for g in range(2):
        ctx.layer(f'shimmer{g}', lambda f, g=g: ctx.add(f'<path d="{" ".join(lines[g])}" stroke="{shim}" stroke-width="2.6" '
                                                         f'stroke-linecap="round"/>'),
                  motion=[glow(0.15, 0.9, 4, g * 2)])

    def moonpath(f):
        for i in range(7):
            y = lake_y + 12 + i * 16
            l = 46 - i * 4
            ctx.add(f'<path d="M{n(mx - l / 2)},{n(y)} h{n(l)}" stroke="#F7E7A8" stroke-width="4" stroke-linecap="round" '
                    f'opacity="{n(0.75 - i * 0.07, 2)}"/>')

    ctx.layer('moonpath', moonpath, modes=('dark',), motion=[glow(0.45, 1, 6)])
    if ctx.wide:
        ctx.layer('farboat', lambda f: sailboat(ctx, 0, 0, 0.5, flip=True), at=(1000, lake_y + 34), motion=[drift(40, 60), bob(1, 3)])
    # Segelboot treibt in 90 s quer über den See und wippt dabei.
    ctx.layer('boat', lambda f: sailboat(ctx, 0, 0, P(0.95, 1.1 * F), wake=True),
              cross=cross(90, 90, 72, H - P(244, 246), H - P(244, 246)), motion=[bob(2, 3)])
    # Vor dem Boot: Steg (bis zur Uferlinie beschnitten), Schilf, Sonnenblumen.
    ctx.layer('jetty', lambda f: jetty(ctx, -20, P(96, 250), H - 226, P(1, 1.2)), clip=above(ctx, front))
    reed_rows = P([(306, 400)], [(40, 130), (990, 1290)])
    ctx.layer('reeds', lambda f: [reeds(ctx, x0, x1, front, seed=f'reeds{x0}', s=P(1, 1.2)) for x0, x1 in reed_rows],
              clip=f'M0,-200 H{W} V{H + 40} H0 Z')
    for j, (sx, ss, lean) in enumerate(P([(326, 0.9, -4), (364, 1.04, 5)],
                                         [(1050, 0.95 * F, -5), (1120, 1.1 * F, 3), (1190, 0.9 * F, 6), (1250, 1.05 * F, -2)])):
        ctx.layer(f'sunflower{j}', lambda f, ss=ss, lean=lean: sunflower(ctx, 0, 0, ss, lean), at=(sx, front(sx) + 8),
                  pivot=(0, 0), motion=[sway(2.5, 8, j * 2.2)])
    r = ctx.r('ff')
    pts = []
    for _ in range(P(8, 16)):
        fx = r.uniform(20, W - 20)
        pts.append((fx, front(fx) - r.uniform(14, 80)))
    firefly_layers(ctx, pts, seconds=3)
    # Möwen gleiten in 60 s vorbei, dann bleibt der Himmel 60 s leer; Flügelschlag 1,2 s.
    def gulls(f):
        for gx, gy, gs in [(0, 0, 1.0), (40, -26, 0.8), (78, 8, 0.9)]:
            gull(ctx, gx, gy, gs * P(1, F), pose=(f + (1 if gx == 40 else 0)) % 2)

    ctx.layer('gulls', gulls, frames=2, fsec=0.6, modes=('light',), cross=cross(120, 60, 8, P(250, 220), P(200, 160)),
              motion=[bob(3, 4)])


def autumn(ctx):
    """ds-seasons autumn.ts: Waldrand mit bunten Bäumen, Pfad, Zaun, Pilzen, Igel; Nebel, Vogelzug, fallende Blätter."""
    W, H, P, F = ctx.w, ctx.gy, ctx.pick, ctx.F
    ctx.night = '#1E2036'
    sky(ctx, ('#F6D7A8', '#FCF0DC'), ('#1B1E34', '#3C3654'))
    mx, my = P(300, 1090), P(132, 124)
    if ctx.dark:
        moon(ctx, mx, my, P(30, 34), color='#F2B05E')
    else:
        sun(ctx, mx, my, P(28, 32), color='#F9CF6E', rays=False, halo=True)
    star_layers(ctx, P(10, 22), 40, H * 0.48)
    back = wave(H - P(254, 270), (16, 500, 2.2), (6, 180, 0.7))
    ground(ctx, back, ctx.c('#C8C77A'))
    front = wave(H - P(180, 190), (12, 600, 1.1), (5, 200, 2.6))
    ground(ctx, front, ctx.c('#A7BE6A'))
    px = P(206, 700)
    ground_marks(ctx, front, 'grass', '#A7BE6A', P(12, 28), avoid=(px - 110, px + 110))
    path_d = (f'M{px - 70},{H + 20} C{px - 40},{H - 90} {px + 60},{H - 110} {px + 6},{n(front(px + 6) + 4)} '
              f'L{px + 26},{n(front(px + 26) + 4)} C{px + 90},{H - 100} {px + 40},{H - 70} {px + 70},{H + 20} Z')
    ctx.add(f'<path d="{path_d}" fill="{ctx.c("#E8D3A8")}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>')
    r = ctx.r('leaves')
    cols = ['#F29E4C', '#D93A3A', '#F7C548']
    for i in range(P(10, 22)):
        lx = r.uniform(10, W - 10)
        leaf(ctx, lx, front(lx) + r.uniform(20, 150), 1.0 * F, cols[i % 3], rot=r.uniform(-80, 80))
    # Nebel hinter den Bäumen, die Bäume wiegen sich (5 bis 8 s), Nebel davor.
    fd = P(40, 90)
    ctx.layer('fog0', lambda f: fog(ctx, back(W / 2) - P(40, 50), P(46, 56), fd, seed='fog0'), motion=[drift(fd, 180)])
    trees = P([(28, 0.95, '#D93A3A'), (104, 0.72, '#F7C548'), ('fir', 268, 0.72), (326, 0.95, '#F29E4C'), (384, 0.74, '#D93A3A')],
              [(40, 1.1, '#D93A3A'), (150, 0.8, '#F7C548'), (250, 0.92, '#F29E4C'), ('fir', 500, 0.76), (590, 0.82, '#D93A3A'),
               (700, 0.96, '#F7C548'), (980, 1.0, '#F29E4C'), ('fir', 1076, 0.82), (1160, 1.05, '#D93A3A'), (1252, 0.9, '#F7C548')])
    speeds = [(8, 1.2), (6, 1.6), (5, 2.2)]
    for j, t in enumerate(trees):
        sec, deg = speeds[j % 3]
        if t[0] == 'fir':
            fx, fs = t[1], t[2] * P(1, 1.25)
            ctx.layer(f'tree{j}', lambda f, fs=fs: fir(ctx, 0, 0, fs, green='#3F8F4D'), at=(fx, back(fx) + 4), pivot=(0, 0),
                      motion=[sway(deg * 0.6, sec, j * 1.3)])
        else:
            tx, ts, col = t
            ts *= P(1, 1.25)
            ctx.layer(f'tree{j}', lambda f, ts=ts, col=col, tx=tx: round_tree(ctx, 0, 0, ts, crown=col, flip=tx % 2 == 0),
                      at=(tx, back(tx) + 6), pivot=(0, 0), motion=[sway(deg, sec, j * 1.3)])
    fd2 = P(30, 70)
    ctx.layer('fog1', lambda f: fog(ctx, back(W / 2) + P(4, 0), P(34, 42), fd2, op=(0.34, 0.16), seed='fog1'),
              motion=[drift(fd2, 180, 90)])
    # Vorn, still: Zaun und Pilze, Igel am Laubhaufen.
    def left(f):
        fence(ctx, -14, P(112, 290), front, s=P(1, 1.2))
        for mx_, ms, lean in P([(140, 0.8, -6), (162, 0.58, 8)], [(400, 0.85 * F, -6), (430, 0.6 * F, 8), (880, 0.7 * F, 4)]):
            mushroom(ctx, mx_, front(mx_) + 6, ms, lean)

    ctx.layer('fence', left, clip=f'M0,-200 H{W} V{H + 40} H0 Z')
    hx = P(300, 1040)

    def hog(f):
        leaf_pile(ctx, hx + 36 * F, front(hx + 36 * F) + 8, P(1.0, 1.1 * F))
        hedgehog(ctx, hx - 20 * F, front(hx - 20 * F) + 6, P(0.9, 1.0 * F))

    ctx.layer('hedgehog', hog)
    # Vogelzug: in 30 s von rechts nach links, einmal pro Minute; Flügel 0,8 s.
    bc = INK if not ctx.dark else '#9A98B0'
    ctx.layer('birds', lambda f: birds(ctx, 0, 0, 5, P(1, F), bc, f), frames=2, fsec=0.4,
              cross=cross(60, 30, 5, P(220, 200), P(170, 150), ltr=False))
    leaf_particles(ctx)


def halloween(ctx):
    """ds-seasons halloween.ts: schiefes Haus, kahle Bäume, Zaun mit Katze, Kürbisse, Geist; Fledermäuse am Mond."""
    W, H, P, F = ctx.w, ctx.gy, ctx.pick, ctx.F
    ctx.night = '#22183A'
    sky(ctx, ('#F3B98A', '#FBE3C9'), ('#1E1530', '#432D5C'))
    mx, my, mr = P(286, 960), P(H - 440, H - 470), P(42, 52)
    if ctx.dark:
        moon(ctx, mx, my, mr, color='#F7E3A0')
    else:
        sun(ctx, mx, my, mr, color='#F9C46B', rays=False, halo=True)
    star_layers(ctx, P(12, 26), 40, H * 0.5)
    back = wave(H - P(250, 266), (16, 520, 1.9), (6, 200, 0.6))
    ground(ctx, back, ctx.c('#CDB98E'))
    for tx, ts, flip in P([(34, 1.0, False), (360, 0.82, True)], [(90, 1.1 * F, False), (720, 0.9 * F, True), (1210, 1.0 * F, False)]):
        bare_tree(ctx, tx, back(tx) + 6, ts, flip=flip)
    hx, hs = P(150, 400), P(1.0, 1.15 * F)
    spooky_house(ctx, hx, back(hx) + 10, hs)
    front = wave(H - P(180, 190), (12, 580, 0.3), (5, 190, 2.0))
    ground(ctx, front, ctx.c('#9BB07A'))
    ground_marks(ctx, front, 'grass', '#9BB07A', P(12, 28))
    r = ctx.r('leaves')
    cols = ['#F29E4C', '#D93A3A', '#F7C548']
    for i in range(P(8, 18)):
        lx = r.uniform(10, W - 10)
        leaf(ctx, lx, front(lx) + r.uniform(30, 150), 0.9 * F, cols[i % 3], rot=r.uniform(-80, 80))
    fx0, fx1 = P(212, 870), P(400, 1290)
    pickets(ctx, fx0 + P(18, 24), fx1, front, P(1, 1.2))
    cs = P(1.0, 1.2 * F)
    cat_on_post(ctx, fx0, front(fx0) + 6, cs)
    pumpkins = P([(70, 1.0, True), (126, 0.7, False), (262, 0.85, True)],
                 [(200, 1.0 * F, True), (280, 0.7 * F, False), (560, 0.9 * F, True), (1010, 1.05 * F, True), (1100, 0.72 * F, False)])
    for px, ps, face in pumpkins:
        pumpkin(ctx, px, front(px) + 10, ps, face)
    # Fenster und Kürbisse flackern nachts, der Geist schwebt, die Katze blinzelt.
    ctx.layer('windows', lambda f: house_glow(ctx, hx, back(hx) + 10, hs), modes=('dark',), motion=[glow(0.55, 1, 3.2, 0.6)])
    gx, gy = P(332, 620), P(H - 300, H - 340)
    ctx.layer('ghost', lambda f: ghost(ctx, 0, 0, P(0.9, 1.05 * F)), at=(gx, gy), motion=[bob(6, 4)])
    ctx.layer('cateyes', lambda f: cat_eyes(ctx, fx0, front(fx0) + 6, cs), motion=[blink(4.5, 0.93, 1)])
    for j, (px, ps, face) in enumerate([p for p in pumpkins if p[2]]):
        sec = (2, 2.6)[j % 2]
        ctx.layer(f'pumpkin{j}', lambda f, px=px, ps=ps: pumpkin_glow(ctx, px, front(px) + 10, ps), modes=('dark',),
                  motion=[glow(0.5, 1, sec, j * 1.3)])
    # Fledermäuse flattern alle 45 s am Mond vorbei; Flügel 0,4 s.
    def bats(f):
        for bx, by, bs, rot in [(0, 0, 1.0, -8), (38, -22, 0.75, 10), (64, 12, 0.85, 4)]:
            bat(ctx, bx, by, bs * P(1, F), rot=rot, pose=(f + (1 if bx == 38 else 0)) % 2)

    ctx.layer('bats', bats, frames=2, fsec=0.2, cross=cross(45, 18, 6, my + P(60, 70), my - P(70, 90)), motion=[bob(4, 1.6)])
    leaf_particles(ctx, count=10)


SCENES = {'newyear': newyear, 'winter': winter, 'spring': spring, 'easter': easter, 'summer': summer,
          'autumn': autumn, 'halloween': halloween, 'christmas': christmas}


# ---------------------------------------------------------------- Ausgabe

def run(cmd, **kw):
    return subprocess.run(cmd, check=True, capture_output=True, **kw)


def render(body, box, zoom, png):
    x, y, w, h = box
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{n(x, 3)} {n(y, 3)} {n(w, 3)} {n(h, 3)}" '
           f'width="{n(w * zoom, 3)}" height="{n(h * zoom, 3)}">{body}</svg>')
    run(['rsvg-convert', '-o', png], input=svg.encode())


def trim(png):
    """Begrenzungsrahmen der sichtbaren Pixel: (x, y, w, h) oder None."""
    out = run(['magick', png, '-alpha', 'extract', '-format', '%@', 'info:'], text=True).stdout.strip()
    wh, x, y = out.split('+')
    w, h = map(int, wh.split('x'))
    if w <= 1 and h <= 1:
        return None
    return int(x), int(y), w, h


def measure(body, tmp, tag):
    """Grober Rahmen in Szeneneinheiten (eine halbe Einheit genau)."""
    B, z = 1500, 0.5
    png = os.path.join(tmp, f'{tag}_m.png')
    render(body, (-B, -B, 2 * B, 2 * B), z, png)
    t = trim(png)
    if not t:
        raise SystemExit(f'leeres Teil: {tag}')
    x, y, w, h = t
    if x <= 0 or y <= 0 or x + w >= 2 * B * z or y + h >= 2 * B * z:
        raise SystemExit(f'Teil zu groß: {tag}')
    return -B + x / z, -B + y / z, -B + (x + w) / z, -B + (y + h) / z


def render_sprite(stem, spr, tmp, outdir):
    """Alle Frames und Modi eines Teils auf einem gemeinsamen Rahmen, bei PX Pixeln je Einheit."""
    content, fixed = spr['content'], spr['fixed']
    px = PX_WIDE if spr['fmts'] == {'landscape'} else PX
    if fixed:
        box = fixed
    else:
        boxes = [measure(body, tmp, f'{stem}_{m}_{i}') for m, frames in content.items() for i, body in enumerate(frames)]
        x0 = math.floor(min(b[0] for b in boxes) - 1.5)
        y0 = math.floor(min(b[1] for b in boxes) - 1.5)
        x1 = math.ceil(max(b[2] for b in boxes) + 1.5)
        y1 = math.ceil(max(b[3] for b in boxes) + 1.5)
        box = (x0, y0, x1 - x0, y1 - y0)
    files = {}
    for m, frames in content.items():
        names = []
        for i, body in enumerate(frames):
            name = f'{stem}_{m}' + (f'_{i}' if len(frames) > 1 else '') + '.webp'
            png = os.path.join(tmp, f'{stem}_{m}_{i}.png')
            render(body, box, px, png)
            run(['magick', png, '-strip', '-quality', '85', '-define', 'webp:method=6', '-define', 'webp:alpha-quality=90',
                 os.path.join(outdir, name)])
            names.append(name)
        files[m] = names
    return stem, box, files


def pretty(v, ind=0):
    """JSON mit Einrückung, kurze Objekte und Listen auf einer Zeile."""
    flat = json.dumps(v, ensure_ascii=False, separators=(', ', ': '))
    if len(flat) + ind <= 118 or not isinstance(v, (dict, list)) or not v:
        return flat
    pad = ' ' * (ind + 2)
    if isinstance(v, dict):
        items = [f'{pad}{json.dumps(k)}: {pretty(x, ind + 2)}' for k, x in v.items()]
        return '{\n' + ',\n'.join(items) + '\n' + ' ' * ind + '}'
    return '[\n' + ',\n'.join(pad + pretty(x, ind + 2) for x in v) + '\n' + ' ' * ind + ']'


def r2(v):
    v = round(v, 2)
    return int(v) if v == int(v) else v


def build_season(season, pool):
    outdir = os.path.join(OUT, season)
    if os.path.isdir(outdir):
        shutil.rmtree(outdir)
    os.makedirs(outdir)
    tmp = tempfile.mkdtemp(prefix=f'season-{season}-')
    reg, plans = {}, {}
    particles = None
    for fmt in FORMATS:
        cs = {m: Ctx(season, fmt, m == 'dark') for m in MODES}
        for c in cs.values():
            SCENES[season](c)
        ids = [l['id'] for l in cs['light'].layers]
        if ids != [l['id'] for l in cs['dark'].layers] or len(set(ids)) != len(ids):
            raise SystemExit(f'{season}/{fmt}: Ebenen in hell und dunkel ungleich oder doppelt')
        names = {l['sprite'] for l in cs['light'].layers}
        if cs['light'].particles:
            names.add(cs['light'].particles['sprite'])
        rename = {}
        for name in sorted(names):
            content = {m: cs[m].sprites[name]['frames'] for m in MODES if name in cs[m].sprites}
            fixed = next(cs[m].sprites[name]['fixed'] for m in MODES if name in cs[m].sprites)
            stem = name
            if stem in reg and reg[stem]['content'] != content:
                stem = name + '_wide'
            if stem in reg and reg[stem]['content'] != content:
                raise SystemExit(f'{season}: Teil {stem} doppelt vergeben')
            reg.setdefault(stem, dict(content=content, fixed=fixed, fmts=set()))['fmts'].add(fmt)
            rename[name] = stem
        plans[fmt] = dict(layers=cs['light'].layers, rename=rename, bg={m: cs[m].svg() for m in MODES})
        if fmt == 'portrait' and cs['light'].particles:
            particles = dict(cs['light'].particles, sprite=rename[cs['light'].particles['sprite']])
    jobs = [pool.submit(render_sprite, stem, spr, tmp, outdir) for stem, spr in reg.items()]
    bgjobs = []
    for fmt, plan in plans.items():
        for m in MODES:
            def bg(fmt=fmt, m=m, svg=plan['bg'][m]):
                svgp, png = os.path.join(tmp, f'bg_{m}_{fmt}.svg'), os.path.join(tmp, f'bg_{m}_{fmt}.png')
                open(svgp, 'w').write(svg)
                run(['rsvg-convert', '-z', str(BG_ZOOM[fmt]), svgp, '-o', png])
                run(['magick', png, '-strip', '-define', 'webp:method=6', '-quality', '82',
                     os.path.join(outdir, f'bg_{m}_{fmt}.webp')])
            bgjobs.append(pool.submit(bg))
    info = {}
    for j in jobs:
        stem, box, files = j.result()
        info[stem] = dict(box=box, files=files)
    for j in bgjobs:
        j.result()
    shutil.rmtree(tmp)

    scene = {'season': season}
    if particles:
        files = info[particles['sprite']]['files']
        scene['particles'] = {'kind': particles['kind'], 'count': particles['count'],
                              'sprites': {m: files[m] for m in MODES if m in files},
                              'size': particles['size'], 'fallSeconds': particles['fallSeconds']}
    else:
        scene['particles'] = {'kind': 'none'}
    scene['orientations'] = {}
    for fmt, plan in plans.items():
        W, H = FORMATS[fmt]
        layers = []
        for l in plan['layers']:
            spr = info[plan['rename'][l['sprite']]]
            bx, by, bw, bh = spr['box']
            k, (ax, ay) = l['k'], l['at']
            rect = [ax + k * bx, ay + k * by, k * bw, k * bh]
            motion = list(l['motion'])
            if l['cross']:
                c = l['cross']
                fx, tx = (-rect[2] - 4, W + 4) if c['ltr'] else (W + 4, -rect[2] - 4)
                frm, to = [fx, c['y0'] + k * by], [tx, c['y1'] + k * by]
                rect[0], rect[1] = frm
                motion.insert(0, {'type': 'cross', 'period': c['period'], 'active': c['active'], 'delay': c['delay'],
                                  'from': [r2(v) for v in frm], 'to': [r2(v) for v in to]})
            px_, py_ = l['pivot'] if l['pivot'] else (bx + bw / 2, by + bh / 2)
            order = l['order'] or list(range(l['nframes']))
            frames = {m: [spr['files'][m][i] for i in order] for m in l['modes']}
            entry = {'id': l['id'], 'frames': frames}
            if len(order) > 1:
                entry['frameSeconds'] = l['fsec']
            entry['rect'] = [r2(v) for v in rect]
            entry['anchor'] = [round((px_ - bx) / bw, 3), round((py_ - by) / bh, 3)]
            entry['modes'] = l['modes']
            entry['motion'] = [{k_: (r2(v) if isinstance(v, float) else v) for k_, v in mo.items()} for mo in motion]
            layers.append(entry)
        scene['orientations'][fmt] = {'size': [W, H],
                                      'background': {m: f'bg_{m}_{fmt}.webp' for m in MODES},
                                      'layers': layers}
    with open(os.path.join(outdir, 'scene.json'), 'w') as fh:
        fh.write(pretty(scene) + '\n')
    size = sum(os.path.getsize(os.path.join(outdir, f)) for f in os.listdir(outdir))
    print(f'{season}: {len(os.listdir(outdir)) - 1} Bilder, {size // 1024} KB')
    return size


if __name__ == '__main__':
    seasons = sys.argv[1:] or SEASONS
    with cf.ThreadPoolExecutor(max_workers=os.cpu_count() or 4) as pool:
        total = sum(build_season(s, pool) for s in seasons)
    print(f'zusammen {total // 1024} KB')
