#!/usr/bin/env python3
"""Animated stickers of the `cats` pack (keys ending in _anim), drawn with the helpers of gen.py.

Run:  python3 anim.py [key ...]   -> writes ../../cats/<key>.webp (see ../animate.py)
gen.py stays untouched; its static SVGs are not affected.
"""
import math, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]
import gen as G  # noqa: E402
from animate import wave, ease, life, g, main  # noqa: E402

INK, SW, ln, thick = G.INK, G.SW, G.ln, G.thick


def bend(pts, base, amp, t, lag=0.18):
    """Rotate each point of a tail about base, more towards the tip and a little later (a travelling swish)."""
    bx, by = base
    out = []
    n = len(pts) - 1
    for i, (x, y) in enumerate(pts):
        w = (i / n) ** 1.2
        a = math.radians(amp * w * wave(t, 1, lag * i / n))
        dx, dy = x - bx, y - by
        out.append((bx + dx * math.cos(a) - dy * math.sin(a), by + dx * math.sin(a) + dy * math.cos(a)))
    p = [f'{x:.1f},{y:.1f}' for x, y in out]
    return f'M{p[0]} C{p[1]} {p[2]} {p[3]} C{p[4]} {p[5]} {p[6]}'


# Schwanz wedelt: sitting cat, the tail swishes, one blink
def tail_anim(t):
    tail = bend([(330, 414), (410, 428), (446, 370), (428, 326), (416, 296), (436, 268), (462, 282)], (330, 414), 22, t)
    eye = 'closed' if 0.55 <= t < 0.63 else 'big'
    return G.cat_sit(G.head(256, 200, eye), tail=tail)


# schnurrt: slow blink, purr lines vibrate, hearts float up
def purr_anim(t):
    j = 4 * wave(t, 4)
    vib = (g(ln('M118,318 Q104,342 118,366 M96,306 Q78,342 96,378', INK, 7), tx=-j)
           + g(ln('M394,318 Q408,342 394,366 M416,306 Q434,342 416,378', INK, 7), tx=j))
    eye = 'closed' if 0.3 <= t < 0.7 else 'happy'
    hearts = ''
    for x0, y0, s, rot, ph in ((408, 150, 1.1, 15, 0.0), (96, 170, 0.8, -15, 0.34), (462, 240, 0.6, 20, 0.67), (48, 260, 0.55, -10, 0.17)):
        u = (t + ph) % 1
        k = life(u, 0.2)
        if k > 0:
            hearts += G.heart(x0 + 10 * wave(u, 1.5), y0 - 120 * u, s * k, rot)
    return vib + G.cat_sit(G.head(256, 200, eye, 'w', bl=1.0), tail=None) + hearts


# schubst die Tasse vom Tisch: push, tip, fall, Klirr!
def cup(x, y, rot):
    return (f'<g transform="translate({x:.1f},{y:.1f}) rotate({rot:.1f})">'
            f'<path d="M36,-30 Q66,-30 64,0 Q62,26 34,26" fill="none" stroke="{INK}" stroke-width="{14 + 2 * SW}" stroke-linecap="round"/>'
            f'<path d="M36,-30 Q66,-30 64,0 Q62,26 34,26" fill="none" stroke="#fff" stroke-width="14" stroke-linecap="round"/>'
            f'<path d="M-42,-46 L42,-46 L36,40 Q34,52 22,52 L-22,52 Q-34,52 -36,40 Z" fill="#fff" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
            f'<path d="M-40,-20 L40,-20 L39,-4 L-39,-4 Z" fill="#5BB8E8"/>'
            f'<ellipse cx="0" cy="-46" rx="42" ry="9" fill="#6B3E26" stroke="{INK}" stroke-width="6"/></g>')


def cup_anim(t):
    table = f'<rect x="-34" y="404" width="420" height="38" rx="10" fill="#C98B55" stroke="{INK}" stroke-width="{SW}"/>'
    if t < 0.35:                                   # the paw pushes the cup to the edge
        u = ease(t / 0.35)
        cx, cy, rot, px = 330 + 50 * u, 352, 0, 278 + 50 * u
    elif t < 0.75:                                 # it tips over the edge and falls
        u = (t - 0.35) / 0.4
        cx, cy, rot, px = 380 + 70 * u, 352 + 150 * u * u, 140 * u ** 1.3, 328 - 20 * u
    else:
        cx, px = None, 308 - 30 * ease((t - 0.75) / 0.25)
    out = table + g(G.cat_sit(G.head(256, 200, 'smug', 'smirk', edx=8 if cx is None or cx < 390 else 14,
                                     edy=0 if cx is None or cy < 400 else 12), tail=G.TAIL_L), tx=-74, ty=-22)
    out += thick(f'M268,318 L{px:.1f},330') + G.paw(px + 6, 330, 22, -20)
    if t < 0.35:
        out += ln('M262,262 Q244,250 222,254 M258,300 Q240,292 224,296', INK, 7) if t > 0.05 else ''
    if cx is not None:
        out += cup(cx, cy, rot)
        if t >= 0.35:
            out += ln(f'M{cx - 50:.0f},{cy - 70:.0f} Q{cx - 60:.0f},{cy - 100:.0f} {cx - 56:.0f},{cy - 120:.0f}', INK, 7)
    else:
        u = (t - 0.75) / 0.25
        k = min(1.0, 0.4 + u * 3)
        crash = ''.join(G.drop(x, y, 0.8, '#6B3E26') for x, y in ((420, 440), (490, 430), (456, 402)))
        shards = ''.join(f'<path d="M{x},{y} l18,-6 l-4,20 Z" fill="#fff" stroke="{INK}" stroke-width="6" stroke-linejoin="round" '
                         f'transform="rotate({r} {x} {y})"/>' for x, y, r in ((400, 486, 20), (470, 494, -30), (512, 470, 60), (436, 466, 0)))
        out += g(crash + shards + G.text(456, 530, 'Klirr!', 64, '#F7C548'), cx=456, cy=480, s=k)
    return out


# schläft auf der Tastatur: breathing, Zzz rising
def keyboard_anim(t):
    b = wave(t)
    body = g(G.body(G.LIE, 'bc', None, ln('M270,262 Q262,290 272,318 M318,258 Q310,290 320,320 M366,262 Q358,292 368,322 M410,276 Q404,300 412,326', G.STRIPE, 11)),
             cx=320, cy=390, sx=1 + 0.01 * b, sy=1 + 0.05 * b)
    zz = ''
    for i in range(3):
        u = (t + i / 3) % 1
        k = life(u, 0.25)
        if k > 0:
            x, y = 304 + 150 * u, 236 - 170 * u
            zz += g(G.text(x, y, 'Z' if u < 0.5 else 'z', 48 + 28 * u, '#fff', rot=-10), cx=x, cy=y - 20, s=k)
    return (G.kb + body
            + thick('M432,372 C474,384 484,424 462,452 C448,470 420,468 414,452', 32, stripes=True)
            + g(G.head(176, 292, 'closed', 'w', rot=-12, s=0.94, bl=1.0), ty=-3 * b)
            + G.paw(132, 380, 22) + G.paw(204, 388, 22) + zz)


# Brotlaib: the loaf breathes, a slow blink, the tail tip twitches
def loaf_anim(t):
    b = wave(t)
    k = 1 + 0.045 * b
    body = g(G.body(G.LOAF, 'bc', None, ln('M112,318 Q144,326 160,308 M104,354 Q138,362 156,344 M400,318 Q368,326 352,308 M408,354 Q374,362 356,344', G.STRIPE, 11)),
             cx=256, cy=434, sx=1 + 0.015 * b, sy=k)
    tip = 8 * wave(t, 2)
    eye = 'closed' if 0.4 <= t < 0.6 else 'half'
    tw = lambda x, y, r, ph: g(G.sparkle(x, y, r), cx=x, cy=y, s=0.5 + 0.5 * abs(wave(t, 1, ph)))
    return (body + G.paw(210, 430, 17) + G.paw(278, 432, 17)
            + thick(f'M398,392 C410,440 356,450 {318 + tip / 2:.1f},{442 - tip:.1f}', 30, stripes=True)
            + g(G.head(256, 236, eye, 'w', bl=0.9), ty=-(434 - 258) * (k - 1)) + tw(448, 150, 20, 0) + tw(70, 190, 15, 0.5))


A = {
    'tail_anim': (tail_anim, 16, 70, 'Katze schwingt den Schwanz (animiert)'),
    'purr_anim': (purr_anim, 16, 80, 'Katze schnurrt mit Herzen (animiert)'),
    'cup_anim': (cup_anim, 20, 70, 'Katze schubst die Tasse vom Tisch (animiert)'),
    'keyboard_anim': (keyboard_anim, 18, 80, 'Katze schläft auf der Tastatur (animiert)'),
    'loaf_anim': (loaf_anim, 16, 80, 'Katze in Brotlaib-Position atmet (animiert)'),
}

if __name__ == '__main__':
    main(A, G.svg, os.path.join(HERE, '..', '..', 'cats'), sys.argv[1:])
