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


A = {
    'hello_anim': (hello_anim, 16, 70, 'deltastone winkt (animiert)'),
    'release_day_anim': (release_day_anim, 12, 90, 'Release Day (animiert)'),
    'meeting_anim': (meeting_anim, 16, 80, 'Meeting? Erst Kaffee (animiert)'),
    'laeuft_anim': (laeuft_anim, 16, 70, 'Läuft bei mir (animiert)'),
    'deploy_anim': (deploy_anim, 20, 80, 'Deploy läuft… (animiert)'),
}

if __name__ == '__main__':
    main(A, lambda inner: G.svg(inner, VB), os.path.join(HERE, '..', '..', 'deltastone'), sys.argv[1:])
