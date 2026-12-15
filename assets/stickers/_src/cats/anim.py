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

# ---------------------------------------------------------------- seasonal and more (second batch)
from animate import pop  # noqa: E402

GOLD = G.GOLD


def rp(x, y, a, cx, cy):
    """Point (x, y) rotated by a degrees about (cx, cy)."""
    r = math.radians(a)
    dx, dy = x - cx, y - cy
    return cx + dx * math.cos(r) - dy * math.sin(r), cy + dx * math.sin(r) + dy * math.cos(r)


def op(inner, o):
    return f'<g opacity="{o:.3f}">{inner}</g>' if o < 0.999 else inner


def twinkle(t, x, y, r, ph, col=GOLD):
    return g(G.sparkle(x, y, r, col), cx=x, cy=y, s=0.55 + 0.45 * abs(wave(t, 1, ph)))


def snow(t, flakes, fall=170):
    """flakes: (x, y0, r, phase). Each flake drifts down by fall px per loop, swaying and turning, fading in and out."""
    out = ''
    for x, y0, r, ph in flakes:
        u = (t + ph) % 1
        k = life(u, 0.18)
        if k > 0:
            x1, y1 = x + 12 * wave(u, 1, ph), y0 + fall * u
            out += g(G.snowflake(round(x1, 1), round(y1, 1), r), rot=80 * u, cx=x1, cy=y1, s=k)
    return out


def burst(t, x, y, r, col, ph, n=12):
    """A firework that bursts open, hangs and fades once per loop (phase ph)."""
    u = (t + ph) % 1
    if u < 0.5:
        k = 0.3 + 0.7 * ease(u / 0.5) ** 0.7
        return G.firework(x, y, r * k, col, n)
    if u < 0.85:
        return op(G.firework(x, y, r, col, n), 1 - (u - 0.5) / 0.35)
    v = (u - 0.85) / 0.15                                  # the rocket rises towards the burst point
    return f'<circle cx="{x}" cy="{y + 60 * (1 - v):.1f}" r="7" fill="{col}" stroke="{G.INK}" stroke-width="4"/>'


def sparkler(t, x0, y0, x1, y1, r, fi):
    """G.sparkler with flickering rays (long and short swap every frame) and sparks flying off."""
    rot = 11.25 * (fi % 2) + 7 * wave(t, 3)
    rays = ''.join(f'M{x1 + 10 * math.cos(math.radians(rot) + 2 * math.pi * i / 16):.1f},{y1 + 10 * math.sin(math.radians(rot) + 2 * math.pi * i / 16):.1f} '
                   f'L{x1 + (r if (i + fi) % 2 == 0 else r * 0.6) * math.cos(math.radians(rot) + 2 * math.pi * i / 16):.1f},'
                   f'{y1 + (r if (i + fi) % 2 == 0 else r * 0.6) * math.sin(math.radians(rot) + 2 * math.pi * i / 16):.1f} ' for i in range(16))
    out = (f'<path d="M{x0},{y0} L{x1},{y1}" stroke="{G.INK}" stroke-width="16" stroke-linecap="round"/>'
           f'<path d="M{x0},{y0} L{x1},{y1}" stroke="#9AA3AD" stroke-width="6" stroke-linecap="round"/>'
           f'<path d="{rays}" stroke="{G.INK}" stroke-width="13" stroke-linecap="round"/>'
           f'<path d="{rays}" stroke="{GOLD}" stroke-width="6" stroke-linecap="round"/>'
           + g(G.sparkle(x1, y1, r * 0.45, '#fff'), rot=20 * wave(t, 2), cx=x1, cy=y1, s=0.85 + 0.2 * abs(wave(t, 4))))
    for j, a in enumerate((0.4, 1.2, 1.9, 2.6, 3.3, 4.0, 4.6, 5.6)):
        u = (2 * t + j * 0.37) % 1
        d = r * (0.7 + 0.6 * u)
        out += (f'<circle cx="{x1 + d * math.cos(a):.1f}" cy="{y1 + d * math.sin(a) + 18 * u * u:.1f}" r="{6.5 * (1 - u) + 1:.1f}" '
                f'fill="{GOLD if j % 2 else "#fff"}" stroke="{G.INK}" stroke-width="3"/>')
    return out


def cake(x, y, w, h, candles, t, ch=36, col='#F4A6AE'):
    """G.cake with flickering flames."""
    out = G.cake(x, y, w, h, candles, ch, col)
    for i, c in enumerate(candles):
        tt = y - ch
        flame = (f'<path d="M{c},{tt - 48} Q{c + 18},{tt - 22} {c},{tt - 8} Q{c - 18},{tt - 22} {c},{tt - 48} Z" fill="{GOLD}" stroke="{G.INK}" stroke-width="5" stroke-linejoin="round"/>'
                 f'<path d="M{c},{tt - 30} Q{c + 7},{tt - 18} {c},{tt - 12} Q{c - 7},{tt - 18} {c},{tt - 30} Z" fill="{G.PUMPKIN}"/>')
        old = flame
        sy = 1 + 0.16 * wave(t, 3, i * 0.31) + 0.06 * wave(t, 5, i * 0.17)
        new = g(flame, rot=7 * wave(t, 2, i * 0.4), cx=c, cy=tt - 8, sx=1 - 0.08 * (sy - 1) / 0.16, sy=sy)
        out = out.replace(old, new, 1)
    return out


def confetti(t, n=14, seed=3):
    """Confetti fluttering down in the free space around the character."""
    import random
    rnd = random.Random(seed)
    cols = ['#F7C548', '#5BB8E8', '#E5484D', '#7BC67B', '#B48BE0']
    out = ''
    for i in range(n):
        x = rnd.choice((rnd.uniform(30, 120), rnd.uniform(392, 486)))
        y0, ph, spin = rnd.uniform(-10, 40), i / n, rnd.choice((-1, 1)) * rnd.uniform(200, 400)
        u = (t + ph) % 1
        k = life(u, 0.12)
        if k <= 0:
            continue
        cx, cy, c = x + 14 * wave(u, 1.5, ph), y0 + 300 * u, cols[i % 5]
        shape = (f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="11" fill="{c}" stroke="{G.INK}" stroke-width="5"/>' if i % 3 == 0 else
                 f'<rect x="{cx - 8:.1f}" y="{cy - 16:.1f}" width="16" height="32" rx="4" fill="{c}" stroke="{G.INK}" stroke-width="5"/>')
        out += g(shape, rot=spin * u, cx=cx, cy=cy, s=k)
    return out


def flap(x, y, s, t, ph=0.0):
    """A bat that flaps (vertical squash of the wings) and bobs."""
    f = wave(t, 2, ph)
    return g(G.bat(x, y, s), ty=6 * f, cx=x, cy=y, sx=1 - 0.12 * (f + 1) / 2, sy=0.72 + 0.28 * f)


def glow_pumpkin(x, y, s, t):
    """G.pumpkin with a candle-lit face that flickers."""
    k = 0.5 + 0.5 * abs(wave(t, 2)) * (0.8 + 0.2 * wave(t, 7))
    lit = '#FFD24A' if k > 0.55 else '#F7A83A'
    p = G.pumpkin(x, y, s).replace(f'fill="{G.INK}" stroke="{G.INK}" stroke-width="6"', f'fill="{lit}" stroke="{G.INK}" stroke-width="6"')
    halo = f'<ellipse cx="{x}" cy="{y}" rx="{150 * s:.1f}" ry="{130 * s:.1f}" fill="#FFD24A" opacity="{0.18 + 0.22 * k:.2f}"/>'
    return halo + p


# Frohe Weihnachten: snow falls, the gift wiggles between the paws
def weihnachten_anim(t):
    flakes = ((56, 30, 30, 0.0), (476, 20, 26, 0.5), (36, 50, 22, 0.33), (486, 50, 22, 0.83), (96, 20, 18, 0.66), (430, 10, 18, 0.16))
    a = 6 * wave(t, 4) * math.sin(math.pi * min(1.0, t / 0.5)) if t < 0.5 else 0
    hop = -10 * abs(math.sin(math.pi * min(1.0, t / 0.5) * 4)) if t < 0.5 else 0
    cx, cy = 256, 416
    (lx, ly), (rx, ry) = rp(194, 334, a, cx, cy), rp(318, 334, a, cx, cy)
    front = (G.on_head(256, 200, G.CAT_SANTA) + g(G.gift(190, 326, 132, 90, G.SANTA), rot=a, cx=cx, cy=cy, ty=hop)
             + G.paw(round(lx, 1), round(ly + hop, 1), 22, -20 + a) + G.paw(round(rx, 1), round(ry + hop, 1), 22, 20 + a))
    blink = 0.7 <= t < 0.78
    return (snow(t, flakes, 300) + G.cat_sit(G.head(256, 200, 'closed' if blink else 'happy', 'open', bl=1.0), front=front)
            + G.text(256, 510, 'Frohe Weihnachten', 56, G.SANTA))


# klettert in den Weihnachtsbaum: the tree sways under the cat, baubles drop off one after another
def weihnachtsbaum_anim(t):
    a = -5 + 3 * wave(t)
    climb = (G.thick('M296,318 C370,330 404,380 384,446', 32, stripes=True)
             + G.tree(226, 26, 1.0, ((-80, 340, '#5BB8E8'), (70, 350, GOLD), (-50, 230, '#B48BE0'), (-20, 110, G.RED)))
             + G.head(318, 200, 'huge', 'open', rot=12, s=0.72, bl=1.0)
             + G.paw(236, 262, 21, -20) + G.paw(398, 286, 21, 20) + G.paw(292, 352, 20, 10))
    drops = ''
    for (x0, y0), (x1, y1), r, col, ph in (((150, 300), (72, 440), 20, G.RED, 0.0), ((330, 220), (452, 400), 18, '#7BC67B', 0.25),
                                           ((170, 390), (118, 452), 17, GOLD, 0.5), ((330, 380), (470, 446), 16, '#E8789B', 0.75)):
        u = (t + ph) % 1
        if u < 0.12:                                   # it comes loose: pops in on the branch
            k = ease(u / 0.12)
            drops += g(G.bauble(x0, y0, r, col), cx=x0, cy=y0, s=k)
        elif u < 0.62:                                 # falls
            v = (u - 0.12) / 0.5
            x, y = x0 + (x1 - x0) * v, y0 + (y1 - y0) * v * v
            drops += g(G.falling(round(x, 1), round(y, 1), r, col) if v > 0.2 else G.bauble(round(x, 1), round(y, 1), r, col),
                       rot=200 * v, cx=x, cy=y)
        elif u < 0.9:                                  # lies on the floor, then fades
            drops += op(G.bauble(x1, y1, r, col), 1 - max(0.0, (u - 0.75) / 0.15))
    return (g(climb, rot=a, cx=226, cy=444) + drops + g(G.text(450, 130, '!', 80, '#F7C548', rot=14), cx=450, cy=110, s=1 + 0.12 * abs(wave(t, 2))))


# Frohes neues Jahr: the sparkler fizzles and sprays sparks
def neujahr_anim(t):
    fi = int(round(t * 12))
    arm = sparkler(t, 404, 236, 454, 118, 50, fi) + G.thick('M342,318 L398,250') + G.paw(402, 242, 27, beans=True)
    return (G.cat_sit(G.head(256, 200, 'happy', 'open', bl=1.0), tail=G.TAIL_L, front=arm)
            + G.text(98, 40, '2027', 72, GOLD, rot=-10) + twinkle(t, 470, 300, 18, 0) + G.sparkle(30, 150, 16, '#fff')
            + G.text(256, 510, 'Frohes neues Jahr!', 54, '#5BB8E8'))


# versteckt sich im Osterkorb: the cat peeks out of the basket, looks around and ducks again
def osterkorb_anim(t):
    S = G.S['osterkorb']
    head = G.head(256, 214, 'huge', 'w', bl=1.0)
    if t < 0.18:
        dy, ex = 96, 0
    elif t < 0.32:
        dy, ex = 96 * (1 - ease((t - 0.18) / 0.14)), 0
    elif t < 0.75:
        dy, ex = 0, 14 * wave((t - 0.32) / 0.43)
    elif t < 0.88:
        dy, ex = 96 * ease((t - 0.75) / 0.13), 0
    else:
        dy, ex = 96, 0
    blink = 0.5 <= t < 0.56
    new = G.head(256, round(214 + dy, 1), 'closed' if blink else 'huge', 'w', bl=1.0, edx=round(ex, 1))
    out = S.replace(head, new, 1)
    tw = twinkle(t, 460, 160, 22, 0) + twinkle(t, 56, 190, 16, 0.5, '#FF8FA3')
    return out.replace(G.sparkle(460, 160, 22) + G.sparkle(56, 190, 16, '#FF8FA3'), tw)


# Alles Gute: the candles flicker, confetti flutters down
def geburtstag_anim(t):
    return (confetti(t) + G.cat_sit(G.head(256, 190, 'happy', 'w', bl=1.0), paws=False,
                                    front=G.on_head(256, 190, G.CAT_PHAT) + cake(136, 336, 240, 94, (196, 256, 316), t)
                                    + G.paw(150, 346, 22, -20) + G.paw(362, 346, 22, 20))
            + G.text(256, 512, 'Alles Gute!', 76, '#E8789B'))


# Buh!: the bats flap, the fur bristles, the pumpkin glows
def halloween_anim(t):
    S = G.S['halloween']
    S = S.replace(G.bat(290, 54, 1.1) + G.bat(470, 40, 0.8), flap(290, 54, 1.1, t) + flap(470, 40, 0.8, t, 0.35))
    S = S.replace(G.pumpkin(442, 400, 0.5), glow_pumpkin(442, 400, 0.5, t))
    i = S.index('<polygon')
    j = S.index('/>', i) + 2
    S = S[:i] + g(S[i:j], cx=258, cy=230, s=1 + 0.05 * abs(wave(t, 2))) + S[j:]
    return S


# sitzt im Karton: peeks out, ducks away, pops up again
def box_anim(t):
    if t < 0.2:
        dy = 0
    elif t < 0.32:
        dy = 120 * ease((t - 0.2) / 0.12)
    elif t < 0.56:
        dy = 120
    elif t < 0.68:
        dy = 120 * (1 - pop(t, 0.56, 0.12))
    else:
        dy = 0
    ex = 12 * wave((t - 0.68) / 0.32) if t >= 0.68 else 0
    blink = 0.08 <= t < 0.14
    hd = G.head(256, round(210 + dy, 1), 'closed' if blink else 'big', 'w', edx=round(ex, 1))
    pw = 0.7 * dy
    paws = G.paw(200, 306 + pw, 23) + G.paw(312, 306 + pw, 23) + G.toes(200, 310 + pw) + G.toes(312, 310 + pw)
    out = G.box_back + hd
    out += (paws + G.box_front) if dy > 8 else (G.box_front + paws)
    return out + twinkle(t, 452, 150, 22, 0) + twinkle(t, 64, 170, 16, 0.5)


# Montag: rain falls from the grey cloud onto the tired cat
def montag_anim(t):
    rain = ''
    for i, x in enumerate((176, 212, 248, 284, 320, 196, 300)):
        u = (t * 2 + i * 0.29) % 1
        k = life(u, 0.15)
        if k > 0:
            rain += g(G.drop(x, round(66 + 84 * u, 1), 0.6), cx=x, cy=78 + 84 * u, s=k)
    cl = g(G.cloud, ty=3 * wave(t))
    blink = 0.6 <= t < 0.68
    return (cl + G.cat_sit(G.head(256, 210, 'closed' if blink else 'tired', 'frown', ears='flat', bl=0)) + rain
            + G.text(256, 512, 'Montag', 92, '#5BB8E8'))


A = {
    'tail_anim': (tail_anim, 16, 70, 'Katze schwingt den Schwanz (animiert)'),
    'purr_anim': (purr_anim, 16, 80, 'Katze schnurrt mit Herzen (animiert)'),
    'cup_anim': (cup_anim, 20, 70, 'Katze schubst die Tasse vom Tisch (animiert)'),
    'keyboard_anim': (keyboard_anim, 18, 80, 'Katze schläft auf der Tastatur (animiert)'),
    'loaf_anim': (loaf_anim, 16, 80, 'Katze in Brotlaib-Position atmet (animiert)'),
    'weihnachten_anim': (weihnachten_anim, 12, 90, 'Katze: Frohe Weihnachten (animiert)'),
    'weihnachtsbaum_anim': (weihnachtsbaum_anim, 12, 90, 'Katze klettert in den Weihnachtsbaum (animiert)'),
    'neujahr_anim': (neujahr_anim, 12, 80, 'Katze: Frohes neues Jahr! (animiert)'),
    'osterkorb_anim': (osterkorb_anim, 18, 80, 'Katze versteckt sich im Osterkorb (animiert)'),
    'geburtstag_anim': (geburtstag_anim, 12, 90, 'Katze: Alles Gute! (animiert)'),
    'halloween_anim': (halloween_anim, 12, 90, 'Katze mit Kürbis: Buh! (animiert)'),
    'box_anim': (box_anim, 20, 80, 'Katze sitzt im Karton (animiert)'),
    'montag_anim': (montag_anim, 16, 80, 'Katze: Montag (animiert)'),
}

if __name__ == '__main__':
    main(A, G.svg, os.path.join(HERE, '..', '..', 'cats'), sys.argv[1:])
