#!/usr/bin/env python3
"""Animated stickers of the `poolmeier` pack (keys ending in _anim), drawn with the helpers of gen.py.

Run:  python3 anim.py [key ...]   -> writes ../../poolmeier/<key>.webp (see ../animate.py)
Brand rule as in gen.py: the ∞ signet is only translated, scaled uniformly or rotated; its colours stay exact.
"""
import math, os, random, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]
import gen as G  # noqa: E402
from animate import wave, ease, life, g, main  # noqa: E402

GR, BL, PE, INK, GOLD, BEER, RED, PINK, SW = G.GR, G.BL, G.PE, G.INK, G.GOLD, G.BEER, G.RED, G.PINK, G.SW
P, sig, face, limb, text, sparkle, drop, mug = G.P, G.sig, G.face, G.limb, G.text, G.sparkle, G.drop, G.mug


def twinkle(t, x, y, r, ph, col=GOLD):
    return g(sparkle(x, y, r, col), cx=x, cy=y, s=0.45 + 0.55 * abs(wave(t, 1, ph)))


# Servus!: the raised arm waves about the shoulder
def servus_anim(t):
    s, cx, cy = 1.5, 256, 225
    lx, ly = P(cx, cy, s, 352, 70)
    arm = g(limb([(lx, ly), (462, 118), (468, 82)])
            + f'<path d="M492,40 Q516,62 512,96 M520,14 Q556,50 548,104" fill="none" stroke="{INK}" stroke-width="9" stroke-linecap="round"/>',
            rot=14 * wave(t), cx=lx, cy=ly)
    return (limb([P(cx, cy, s, 140, 130), (52, 318)]) + arm + sig(cx, cy, s, f=face(s, 'happy', 'grin'))
            + text(256, 460, 'Servus!', 92, PE))


# hüpft: the ∞ hops off the ground and lands again
def huepfen_anim(t):
    s = 1.75
    if t < 0.2:
        h, rot = 0, -8
    else:
        u = (t - 0.2) / 0.8
        h, rot = 120 * 4 * u * (1 - u), -8 + 14 * math.sin(math.pi * u)
    out = f'<path d="M150,446 Q256,470 362,446" fill="none" stroke="{INK}" stroke-width="11" stroke-linecap="round"/>'
    if h < 30:      # impact marks only near the ground
        out += ''.join(f'<path d="M{x1},{y1} L{x2},{y2}" stroke="{INK}" stroke-width="10" stroke-linecap="round"/>'
                       for x1, y1, x2, y2 in ((140, 410, 112, 392), (196, 390, 184, 366), (372, 410, 400, 392), (316, 390, 328, 366)))
    return (out + sig(256, 210 - h, s, rot, face(s, 'happy', 'grin'))
            + twinkle(t, 46, 96, 26, 0) + twinkle(t, 470, 70, 20, 0.3) + twinkle(t, 490, 300, 14, 0.6) + twinkle(t, 20, 300, 14, 0.8, BL))


# Prost!: the mugs swing apart and clink, beer splashes up
def prost_anim(t):
    s, cx, cy = 1.25, 256, 306
    c = (1 + math.cos(2 * math.pi * t)) / 2          # 1 = apart (t=0), 0 = clink (t=0.5)
    d, r = 30 * c, 8 * c
    ml, mr = (196 - d, 128 + 8 * c), (316 + d, 128 + 8 * c)
    hl, hr = (ml[0] - 18, ml[1] + 40), (mr[0] + 18, mr[1] + 40)
    out = (limb([P(cx, cy, s, 150, 80), (hl[0] - 6, hl[1] + 2)], hand=False) + limb([P(cx, cy, s, 340, 80), (hr[0] + 6, hr[1] + 2)], hand=False)
           + mug(*ml, 22 - r) + mug(*mr, -22 + r).replace(f'rotate({-22 + r})', f'rotate({-22 + r}) scale(-1,1)')
           + f'<circle cx="{hl[0]:.1f}" cy="{hl[1]:.1f}" r="17" fill="{PE}" stroke="{INK}" stroke-width="{SW}"/>'
           + f'<circle cx="{hr[0]:.1f}" cy="{hr[1]:.1f}" r="17" fill="{PE}" stroke="{INK}" stroke-width="{SW}"/>')
    if 0.42 <= t < 0.9:
        u = (t - 0.42) / 0.48
        k = life(u, 0.2)
        for x, y, rr, dx in ((256, 18, 11, 0), (222, 34, 8, -1), (290, 34, 8, 1)):
            out += g(drop(x + dx * 30 * u, y - 30 * u + 8, rr, BEER), cx=x, cy=y, s=k)
        if t < 0.62:
            out += sparkle(256, 60, 18)
    return out + sig(cx, cy, s, f=face(s, 'happy', 'grin')) + text(256, 492, 'Prost!', 92, PE)


# Poolparty!: confetti falls into the pool, the ring bobs on the water
random.seed(5)
CONF = [(x, random.random(), [GR, BL, GOLD, PE, PINK][i % 5], random.randint(-60, 60), i % 3 == 0)
        for i, x in enumerate((-4, 40, 100, 160, 230, 300, 360, 420, 486, 500, 70, 450))]


def poolparty_anim(t):
    s, cx, cy = 1.25, 256, 218
    conf = ''
    for x, ph, c, r0, dot in CONF:
        u = (t + ph) % 1
        k = life(u, 0.12)
        if k <= 0:
            continue
        y = -50 + 360 * u
        xx = x + 14 * wave(u, 1.5, ph)
        conf += (g(f'<circle cx="{xx:.1f}" cy="{y:.1f}" r="13" fill="{c}" stroke="{INK}" stroke-width="6"/>', cx=xx, cy=y, s=k) if dot else
                 g(f'<rect x="{xx - 9:.1f}" y="{y - 20:.1f}" width="18" height="40" rx="6" fill="{c}" stroke="{INK}" stroke-width="6"/>',
                   rot=r0 + 300 * u, cx=xx, cy=y, s=k))
    hx, hy = P(cx, cy, s, 301, 42)
    phat = (f'<g transform="translate({hx},{hy}) rotate({16 + 6 * wave(t, 1, 0.2):.1f})">'
            f'<path d="M-44,10 L0,-104 L44,10 Q0,26 -44,10 Z" fill="{BL}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
            f'<path d="M-30,-26 L30,-26 M-18,-60 L18,-60" stroke="{GOLD}" stroke-width="12" stroke-linecap="round"/>'
            f'<circle cx="0" cy="-108" r="16" fill="{GOLD}" stroke="{INK}" stroke-width="{SW}"/></g>')
    dy = 8 * wave(t)
    back = g(G.ring(G.ring_d_back), ty=dy)
    float_ = g(limb([P(cx, cy, s, 140, 80), (34, 120 - 8 * wave(t, 2))]) + limb([P(cx, cy, s, 350, 80), (478, 120 + 8 * wave(t, 2))])
               + sig(cx, cy, s, f=face(s, 'happy', 'grin')) + phat + G.ring(G.ring_d_front), ty=dy)
    return conf + G.water + back + float_ + text(256, 486, 'Poolparty!', 84, GR)


# Poolpegel sinkt…: the level drains, the eyes follow it down
def pegel_anim(t):
    s, cx, cy = 1.0, 186, 236
    u = ease(t / 0.8) if t < 0.8 else 1.0
    L = 96 + (334 - 96) * u
    a = 10 * wave(t, 2)
    tube = (f'<rect x="372" y="40" width="104" height="330" rx="52" fill="#EAF6F8" stroke="{INK}" stroke-width="{SW}"/>'
            f'<clipPath id="tc"><rect x="372" y="40" width="104" height="330" rx="52"/></clipPath>'
            f'<g clip-path="url(#tc)"><path d="M360,{L:.1f} Q386,{L - a:.1f} 412,{L:.1f} Q438,{L + a:.1f} 464,{L:.1f} Q478,{L - a / 2:.1f} 490,{L:.1f} '
            f'L490,380 L360,380 Z" fill="{BL}"/></g>'
            f'<rect x="372" y="40" width="104" height="330" rx="52" fill="none" stroke="{INK}" stroke-width="{SW}"/>'
            + ''.join(f'<path d="M372,{y} L{400 if i % 2 else 412},{y}" stroke="{INK}" stroke-width="6" stroke-linecap="round"/>'
                      for i, y in enumerate(range(100, 330, 38)))
            + f'<path d="M454,92 L454,300" stroke="#fff" stroke-width="10" stroke-linecap="round" opacity="0.9"/>'
            + f'<path d="M352,318 L496,318" stroke="{RED}" stroke-width="8" stroke-linecap="round" stroke-dasharray="14 12"/>')
    worried = u > 0.5
    drops = ''
    for x, y, r, ph in ((64, 112, 14, 0.0), (300, 96, 11, 0.5)):
        v = (t + ph) % 1
        k = life(v, 0.2)
        if k > 0:
            drops += g(drop(x, y + 50 * v, r), cx=x, cy=y + 50 * v, s=k)
    return (tube + limb([P(cx, cy, s, 350, 110), (380, 300)]) + limb([P(cx, cy, s, 140, 120), (40, 310)])
            + sig(cx, cy, s, f=face(s, 'dot', 'wavy' if worried else 'smile', dx=8, dy=round(-8 + 15 * u),
                                    brows='worried' if worried else None, blush=not worried))
            + drops + text(256, 452, 'Poolpegel', 76, PE) + text(256, 520, 'sinkt…', 62, PE))


A = {
    'servus_anim': (servus_anim, 16, 70, 'Servus! (animiert)'),
    'huepfen_anim': (huepfen_anim, 16, 70, 'Poolmeier hüpft vor Freude (animiert)'),
    'prost_anim': (prost_anim, 18, 70, 'Prost! (animiert)'),
    'poolparty_anim': (poolparty_anim, 12, 90, 'Poolparty! (animiert)'),
    'pegel_anim': (pegel_anim, 20, 80, 'Poolpegel sinkt… (animiert)'),
}

if __name__ == '__main__':
    main(A, G.svg, os.path.join(HERE, '..', '..', 'poolmeier'), sys.argv[1:])
