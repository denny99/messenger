#!/usr/bin/env python3
"""Animated stickers of the `deltastone` pack (keys ending in _anim), drawn with the helpers of gen.py.

Run:  python3 anim.py [key ...]   -> writes ../../deltastone/<key>.webp (see ../animate.py)
Brand rule as in gen.py: the signet is only translated, scaled uniformly or rotated; its colours stay exact.
Props (confetti, steam) are drawn behind it, faces on top as in the static stickers.
"""
import math, os, random, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]
import gen as G  # noqa: E402
from animate import wave, ease, life, g, main  # noqa: E402

D, L, GR, INK, RED = G.D, G.L, G.G, G.INK, G.RED
VB = '-420 -420 1860 1920'   # the viewBox gen.py uses for the sticker poses


# winkt: the arm swings about the shoulder
def hello_anim(t):
    a = 16 * wave(t)
    arm = g(G.arm([(930, 560), (1130, 380), (1170, 230)], w=80)
            + f'<path d="M1210,110 Q1270,170 1262,250 M1270,50 Q1350,140 1336,260" fill="none" stroke="{GR}" stroke-width="30" stroke-linecap="round"/>',
            rot=a, cx=930, cy=560)
    eyes = G.eyes('closed') if 0.6 <= t < 0.68 else G.eyes('dot')
    return arm + G.signet() + eyes + G.mouth('open')


# Release Day: confetti falls behind the signet, arms pump, the hat wobbles
random.seed(21)
CONF = [(x, random.random(), random.choice(['#F7C548', '#5BB8E8', RED, '#7BC67B', '#B48BE0', L]), random.randint(-60, 60), i % 3 == 0)
        for i, x in enumerate((-230, -120, -10, 100, 220, 340, 460, 580, 700, 820, 940, 1060, 1170, 1240, -60, 1120))]


def release_day_anim(t):
    conf = ''
    for x, ph, c, r0, dot in CONF:
        u = (t + ph) % 1
        k = life(u, 0.1)
        if k <= 0:
            continue
        y = -340 + 1500 * u
        xx = x + 40 * wave(u, 1.5, ph)
        rot = r0 + 360 * u
        conf += (f'<circle cx="{xx:.0f}" cy="{y:.0f}" r="{34 * k:.1f}"  fill="{c}"/>' if dot else
                 g(f'<rect x="{xx - 24:.0f}" y="{y - 50:.0f}" width="48" height="100" rx="12" fill="{c}"/>', rot=rot, cx=xx, cy=y, s=k))
    a = 10 * wave(t, 2)
    arms = (g(G.arm([(70, 560), (-130, 380), (-170, 220)], w=80), rot=a, cx=70, cy=560)
            + g(G.arm([(930, 560), (1130, 380), (1170, 220)], w=80), rot=-a, cx=930, cy=560))
    return (conf + arms + G.signet() + G.eyes('happy') + G.mouth('open')
            + g(G.phat, rot=6 * wave(t, 2, 0.1), cx=690, cy=80) + G.text(500, 1230, 'Release Day', 200))


# Meeting? Erst Kaffee: the steam curls up
def steam(x0, t, ph):
    pts = []
    for i in range(13):
        y = 520 - 230 * i / 12
        k = i / 12
        x = x0 + (18 + 22 * k) * math.sin(2 * math.pi * (1.6 * k - t - ph))
        pts.append(f'{x:.1f},{y:.1f}')
    return f'<path d="M{" L".join(pts)}" fill="none" stroke="#B9B9B8" stroke-width="22" stroke-linecap="round" stroke-linejoin="round"/>'


def meeting_anim(t):
    cup = G.cup[:G.cup.index('<path d="M850,520')]   # the mug without its static steam
    eyes = G.eyes('closed', 30, 10) if 0.5 <= t < 0.58 else G.eyes('dot', 30, 10)
    return (G.signet(0, 0, 0.85) + f'<g transform="scale(0.85)">{eyes}{G.mouth("flat")}</g>'
            + steam(850, t, 0) + steam(940, t, 0.45) + cup + G.text(500, 1150, 'Meeting?', 230))


# Läuft bei mir: the signet hops, the stars twinkle, the caption stays put
def laeuft_anim(t):
    if t < 0.2:
        h, rot = 0, 0
    else:
        u = (t - 0.2) / 0.8
        h, rot = 220 * 4 * u * (1 - u), -5 * math.sin(math.pi * u)
    who = g(G.signet() + G.shades + G.mouth('open') + G.thumbup, ty=-h, rot=rot, cx=500, cy=930)
    tw = lambda x, y, r, ph: g(G.star(x, y, r), cx=x, cy=y, s=0.45 + 0.55 * abs(wave(t, 1, ph)))
    return who + tw(1250, 120, 90, 0) + tw(-180, 60, 60, 0.5) + G.text(500, 1230, 'Läuft bei mir', 190)


# Deploy läuft…: the progress bar fills, the eyes follow it, the sweat drop runs down
def deploy_anim(t):
    u = ease(t / 0.9) if t < 0.9 else 1.0
    w = 60 + 980 * u
    off = (t * 6 % 1) * 120
    bar = (f'<rect x="-60" y="1080" width="1120" height="130" rx="65" fill="#fff" stroke="{GR}" stroke-width="34"/>'
           f'<clipPath id="pb"><rect x="-20" y="1118" width="{w:.0f}" height="54" rx="27"/></clipPath>'
           f'<rect x="-20" y="1118" width="{w:.0f}" height="54" rx="27" fill="{D}"/>'
           f'<g clip-path="url(#pb)"><path d="' + ' '.join(f'M{x + off:.0f},1118 L{x + off - 40:.0f},1172' for x in range(-40, 1100, 120))
           + f'" stroke="{L}" stroke-width="22"/></g>')
    dy = 120 * (t % 0.5) / 0.5
    k = life((t % 0.5) / 0.5, 0.2)
    sweat = g('<path d="M940,60 Q900,140 940,170 Q980,140 940,60 Z" fill="#8FD3F4"/>', ty=dy, cx=940, cy=130, s=k) if k else ''
    return (G.signet() + G.eyes('dot', round(-40 + 80 * u), -30) + G.mouth('flat') + sweat + bar
            + G.text(500, 1420, 'Deploy läuft…', 170))


# ---------------------------------------------------------------- seasonal and more (second batch)
GOLD = G.GOLD


def rp(x, y, a, cx, cy):
    r = math.radians(a)
    dx, dy = x - cx, y - cy
    return cx + dx * math.cos(r) - dy * math.sin(r), cy + dx * math.sin(r) + dy * math.cos(r)


def op(inner, o):
    return f'<g opacity="{o:.3f}">{inner}</g>' if o < 0.999 else inner


def twinkle(t, x, y, r, ph):
    return g(G.star(x, y, r), cx=x, cy=y, s=0.45 + 0.55 * abs(wave(t, 1, ph)))


def burst(t, x, y, r, col, ph):
    """A flat firework (firework_d) that bursts open, hangs and fades once per loop."""
    u = (t + ph) % 1
    if u < 0.5:
        return G.firework_d(x, y, r * (0.3 + 0.7 * ease(u / 0.5) ** 0.7), col)
    if u < 0.85:
        return op(G.firework_d(x, y, r, col), 1 - (u - 0.5) / 0.35)
    v = (u - 0.85) / 0.15
    return f'<circle cx="{x}" cy="{y + r * (1 - v):.0f}" r="{r * 0.09:.0f}" fill="{col}"/>'


def sparkler(t, x0, y0, x1, y1, r, fi):
    """sparkler_d with flickering rays and sparks flying off."""
    rot = math.radians(11.25 * (fi % 2) + 7 * wave(t, 3))
    rays = ''.join(f'M{x1 + r * 0.12 * math.cos(rot + 2 * math.pi * i / 16):.0f},{y1 + r * 0.12 * math.sin(rot + 2 * math.pi * i / 16):.0f} '
                   f'L{x1 + (r if (i + fi) % 2 == 0 else r * 0.6) * math.cos(rot + 2 * math.pi * i / 16):.0f},'
                   f'{y1 + (r if (i + fi) % 2 == 0 else r * 0.6) * math.sin(rot + 2 * math.pi * i / 16):.0f} ' for i in range(16))
    out = (f'<path d="M{x0},{y0} L{x1},{y1}" stroke="#9AA3AD" stroke-width="26" stroke-linecap="round"/>'
           f'<path d="{rays}" stroke="{GOLD}" stroke-width="{r * 0.09:.0f}" stroke-linecap="round"/>'
           + g(G.star(x1, y1, r * 0.42).replace(f'fill="{L}"', 'fill="#FFE08A"'), rot=20 * wave(t, 2), cx=x1, cy=y1, s=0.85 + 0.2 * abs(wave(t, 4))))
    for j, a in enumerate((0.4, 1.2, 1.9, 2.6, 3.3, 4.0, 4.6, 5.6)):
        u = (2 * t + j * 0.37) % 1
        d = r * (0.7 + 0.6 * u)
        out += (f'<circle cx="{x1 + d * math.cos(a):.0f}" cy="{y1 + d * math.sin(a) + 0.35 * r * u * u:.0f}" r="{r * (0.075 * (1 - u) + 0.015):.1f}" '
                f'fill="{GOLD if j % 2 else "#FFE08A"}"/>')
    return out


def flap(x, y, s, t, ph=0.0):
    f = wave(t, 2, ph)
    return g(G.bat_d(x, y, s), ty=6 * s * f, cx=x, cy=y, sx=1 - 0.12 * (f + 1) / 2, sy=0.72 + 0.28 * f)


def conf_fall(t, top=-340, fall=1500):
    """The release_day confetti falling behind the signet."""
    out = ''
    for x, ph, c, r0, dot in CONF:
        u = (t + ph) % 1
        k = life(u, 0.1)
        if k <= 0:
            continue
        y, xx = top + fall * u, x + 40 * wave(u, 1.5, ph)
        out += (f'<circle cx="{xx:.0f}" cy="{y:.0f}" r="{34 * k:.1f}"  fill="{c}"/>' if dot else
                g(f'<rect x="{xx - 24:.0f}" y="{y - 50:.0f}" width="48" height="100" rx="12" fill="{c}"/>', rot=r0 + 360 * u, cx=xx, cy=y, s=k))
    return out


# Frohe Weihnachten: snow falls, the gift wiggles
def weihnachten_anim(t):
    snow = ''
    for x, y0, r, ph in ((-180, -260, 130, 0.0), (-260, -200, 80, 0.5), (1300, -300, 90, 0.25), (1330, -240, 70, 0.75), (-120, -300, 60, 0.35), (1250, -300, 60, 0.85)):
        u = (t + ph) % 1
        k = life(u, 0.18)
        if k > 0:
            xx, yy = x + 30 * wave(u, 1, ph), y0 + 760 * u
            snow += g(G.snow_d(round(xx), round(yy), r), rot=80 * u, cx=xx, cy=yy, s=k)
    a = 6 * wave(t, 4) * math.sin(math.pi * min(1.0, t / 0.5)) if t < 0.5 else 0
    hop = -30 * abs(math.sin(math.pi * min(1.0, t / 0.5) * 4)) if t < 0.5 else 0
    hx, hy = rp(1050, 760, a, 1135, 930)
    return (snow + g(G.gift_d(960, 650, 350, 280), rot=a, cx=1135, cy=930, ty=hop) + G.arm([(930, 600), (round(hx), round(hy + hop))], w=80)
            + G.signet() + G.eyes('happy') + G.mouth('open') + G.dhat + G.text(500, 1230, 'Frohe Weihnachten', 170))


# the signet as the star on top of the tree twinkles, its rays flicker in turn
def weihnachtsbaum_anim(t):
    rays = ''
    for k in range(-5, 0):
        a = math.pi * k / 6
        ro = 380 + 70 * max(0.0, wave(t, 1, (k + 5) / 5))
        rays += (f'<path d="M{500 + 290 * math.cos(a):.0f},{-155 + 290 * math.sin(a):.0f} L{500 + ro * math.cos(a):.0f},{-155 + ro * math.sin(a):.0f}" '
                 f'stroke="{L}" stroke-width="44" stroke-linecap="round"/>')
    star = g(G.signet(225, -430, 0.55) + G.face(225, -430, 0.55), rot=6 * wave(t), cx=500, cy=-155, s=1 + 0.05 * wave(t, 2))
    tree = G.tree_d(500, 80, (3.4, 2.8), ((-74, 336, G.SANTA), (66, 342, GR), (-40, 226, L), (36, 210, D), (-6, 112, G.SANTA), (92, 372, D), (-20, 300, GOLD)))
    return (rays + tree + star + twinkle(t, 90, 420, 60, 0.2) + twinkle(t, 930, 520, 70, 0.7), '-420 -560 1860 1900')


# Guten Rutsch: the fireworks burst one after another, the hat wobbles
def guten_rutsch_anim(t):
    fw = (burst(t, -140, -150, 200, GOLD, 0.0) + burst(t, 1150, -140, 220, '#5BB8E8', 0.5) + burst(t, 1260, 480, 120, '#E8789B', 0.25)
          + burst(t, -260, 460, 120, '#B48BE0', 0.75))
    return (fw + G.signet() + G.eyes('happy') + G.mouth('open') + g(G.phat, rot=6 * wave(t, 2), cx=690, cy=80)
            + G.text(500, 1230, 'Guten Rutsch!', 200))


# Frohes neues Jahr: the sparkler fizzles, sprays sparks and waves
def neujahr_anim(t):
    a = 5 * wave(t, 2)
    fi = int(round(t * 12))
    arm = g(sparkler(t, 1110, 410, 1220, 60, 180, fi) + G.arm([(930, 560), (1110, 410)], w=80), rot=a, cx=930, cy=560)
    return (arm + G.signet() + G.eyes('happy') + G.mouth('open') + G.text(110, -150, '2027', 250, L, rot=-8)
            + twinkle(t, -220, 420, 70, 0) + G.text(500, 1230, 'Frohes neues Jahr!', 160))


# Frohe Ostern: the eggs rock in the grass, the stars twinkle
def ostern_anim(t):
    eggs = (G.egg_d(-60, 860, 2.6, '#8FD3F4', GOLD, '#E8789B', round(-14 + 10 * wave(t, 1, 0.0), 2), 'e1')
            + G.egg_d(1080, 850, 2.8, '#B48BE0', GOLD, '#fff', round(12 + 10 * wave(t, 1, 0.33), 2), 'e2')
            + G.egg_d(520, 960, 1.9, '#E8789B', '#fff', GOLD, round(4 + 12 * wave(t, 1, 0.66), 2), 'e3'))
    eyes = G.eyes('closed') if 0.45 <= t < 0.53 else G.eyes('happy')
    return (G.signet() + eyes + G.mouth('open') + G.grass_d(840, 1040, '#57BF5F') + eggs
            + G.grass_d(930, 1060, '#7BC67B', step=40) + twinkle(t, -180, 60, 70, 0) + twinkle(t, 1200, 120, 80, 0.5)
            + G.text(500, 1280, 'Frohe Ostern', 210))


# Alles Gute: the candles flicker, confetti falls behind the signet
def geburtstag_anim(t):
    cake = G.cake_d(60, 730, 880, 300, (180, 300, 690, 810))
    tt = 730 - 150
    for i, c in enumerate((180, 300, 690, 810)):
        flame = (f'<path d="M{c},{tt - 150} Q{c + 58},{tt - 70} {c},{tt - 22} Q{c - 58},{tt - 70} {c},{tt - 150} Z" fill="#FFE08A"/>'
                 f'<path d="M{c},{tt - 96} Q{c + 24},{tt - 58} {c},{tt - 36} Q{c - 24},{tt - 58} {c},{tt - 96} Z" fill="{G.PUMPKIN}"/>')
        sy = 1 + 0.16 * wave(t, 3, i * 0.31) + 0.06 * wave(t, 5, i * 0.17)
        cake = cake.replace(flame, g(flame, rot=7 * wave(t, 2, i * 0.4), cx=c, cy=tt - 22, sx=1 - 0.5 * (sy - 1), sy=sy), 1)
    return conf_fall(t) + G.signet() + G.eyes('happy') + G.mouth('open') + cake + G.text(500, 1340, 'Alles Gute!', 230)


# Buh!: the bats flap, the pumpkin glows, the eyes dart about
def halloween_anim(t):
    k = 0.5 + 0.5 * abs(wave(t, 2)) * (0.8 + 0.2 * wave(t, 7))
    lit = '#FFD24A' if k > 0.55 else '#F7A83A'
    halo = f'<ellipse cx="1060" cy="880" rx="330" ry="290" fill="#FFD24A" opacity="{0.15 + 0.2 * k:.2f}"/>'
    pumpkin = (G.pumpkin_d(1060, 880, 2.4).replace(f'fill="{INK}"', f'fill="{lit}"'))
    dx = round(34 * wave(t))
    return (halo + flap(-140, -160, 2.8, t) + flap(1170, -200, 2.2, t, 0.3) + flap(1260, 240, 1.4, t, 0.6)
            + G.signet() + G.eyes('dot', dx, 26) + G.mouth('o') + pumpkin + G.text(500, 1360, 'Buh!', 320))


# Urlaub: the palm sways, the sea rolls, the sun turns
def urlaub_anim(t):
    sun = g(G.sun, rot=45 * t, cx=-80, cy=-120)
    sea = ' L'.join(f'{x},{1110 - 25 * math.sin(2 * math.pi * ((x + 300) / 400 - t)):.0f}' for x in range(-300, 1301, 20))
    sand = ('<ellipse cx="520" cy="1010" rx="860" ry="110" fill="#F5D99A"/>'
            f'<path d="M{sea}" fill="none" stroke="#5BB8E8" stroke-width="40" stroke-linecap="round" stroke-linejoin="round"/>')
    a = 2.5 * wave(t)
    fronds = g(f'<g transform="translate(1080,180)">{G.fronds}</g>', rot=5 * wave(t, 1, 0.12), cx=1080, cy=180)
    palm = ('<path d="M1210,1000 Q1240,560 1080,180" fill="none" stroke="#B07A4A" stroke-width="80" stroke-linecap="round"/>'
            + ''.join(f'<path d="M{1180 + (1000 - y) * -0.12},{y} l70,-20" stroke="#8C5E34" stroke-width="16" stroke-linecap="round"/>' for y in range(880, 300, -110))
            + fronds + '<circle cx="1050" cy="230" r="44" fill="#8C5E34"/><circle cx="1120" cy="240" r="40" fill="#8C5E34"/>')
    return (sun + sand + g(palm, rot=a, cx=1210, cy=1000) + G.signet(40, 60, 0.88)
            + f'<g transform="translate(40,60) scale(0.88)">{G.eyes("happy")}{G.mouth("open")}</g>' + G.text(500, 1340, 'Urlaub', 220))


A = {
    'hello_anim': (hello_anim, 16, 70, 'deltastone winkt (animiert)'),
    'release_day_anim': (release_day_anim, 12, 90, 'Release Day (animiert)'),
    'meeting_anim': (meeting_anim, 16, 80, 'Meeting? Erst Kaffee (animiert)'),
    'laeuft_anim': (laeuft_anim, 16, 70, 'Läuft bei mir (animiert)'),
    'deploy_anim': (deploy_anim, 20, 80, 'Deploy läuft… (animiert)'),
    'weihnachten_anim': (weihnachten_anim, 14, 90, 'deltastone: Frohe Weihnachten (animiert)'),
    'weihnachtsbaum_anim': (weihnachtsbaum_anim, 16, 90, 'deltastone als Stern auf dem Weihnachtsbaum (animiert)'),
    'guten_rutsch_anim': (guten_rutsch_anim, 12, 90, 'deltastone: Guten Rutsch! (animiert)'),
    'neujahr_anim': (neujahr_anim, 12, 80, 'deltastone: Frohes neues Jahr! (animiert)'),
    'ostern_anim': (ostern_anim, 16, 90, 'deltastone: Frohe Ostern (animiert)'),
    'geburtstag_anim': (geburtstag_anim, 14, 90, 'deltastone: Alles Gute! (animiert)'),
    'halloween_anim': (halloween_anim, 16, 80, 'deltastone mit Kürbis: Buh! (animiert)'),
    'urlaub_anim': (urlaub_anim, 16, 80, 'Urlaub (animiert)'),
}

if __name__ == '__main__':
    main(A, lambda inner: G.svg(*inner) if isinstance(inner, tuple) else G.svg(inner, VB), os.path.join(HERE, '..', '..', 'deltastone'), sys.argv[1:])
