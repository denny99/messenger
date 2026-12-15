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


# ---------------------------------------------------------------- seasonal and more (second batch)
def rp(x, y, a, cx, cy):
    r = math.radians(a)
    dx, dy = x - cx, y - cy
    return cx + dx * math.cos(r) - dy * math.sin(r), cy + dx * math.sin(r) + dy * math.cos(r)


def op(inner, o):
    return f'<g opacity="{o:.3f}">{inner}</g>' if o < 0.999 else inner


def fburst(t, x, y, r, col, ph, n=10, rot=0):
    """G.burst that bursts open, hangs and fades once per loop."""
    u = (t + ph) % 1
    if u < 0.5:
        return G.burst(x, y, r * (0.3 + 0.7 * ease(u / 0.5) ** 0.7), col, n, rot)
    if u < 0.85:
        return op(G.burst(x, y, r, col, n, rot), 1 - (u - 0.5) / 0.35)
    v = (u - 0.85) / 0.15
    return f'<circle cx="{x}" cy="{y + 60 * (1 - v):.1f}" r="7" fill="{col}" stroke="{INK}" stroke-width="4"/>'


def flap(x, y, sc, rot, t, ph=0.0):
    f = wave(t, 2, ph)
    return g(G.bat(x, y, sc, rot), ty=5 * f, cx=x, cy=y, sx=1 - 0.12 * (f + 1) / 2, sy=0.72 + 0.28 * f)


# Frohe Weihnachten: snow falls, the gift wiggles, the free arm waves
def weihnachten_anim(t):
    s, cx, cy = 1.3, 244, 200
    snow = ''
    for x, y0, r, ph in ((40, 30, 26, 0.0), (474, 40, 18, 0.5), (150, 0, 15, 0.25), (20, 60, 16, 0.75), (490, 0, 14, 0.15)):
        u = (t + ph) % 1
        k = life(u, 0.18)
        if k > 0:
            xx, yy = x + 10 * wave(u, 1, ph), y0 + 300 * u
            snow += g(G.snowflake(round(xx, 1), round(yy, 1), r), rot=60 * u, cx=xx, cy=yy, s=k)
    a = 7 * wave(t, 4) * math.sin(math.pi * min(1.0, t / 0.5)) if t < 0.5 else 0
    hop = -8 * abs(math.sin(math.pi * min(1.0, t / 0.5) * 4)) if t < 0.5 else 0
    hx, hy = rp(126, 300, a, 96, 372)
    sx_, sy_ = P(cx, cy, s, 352, 116)
    arm = g(limb([(sx_, sy_), (440, 250), (466, 206)]), rot=10 * wave(t, 2), cx=sx_, cy=sy_)
    return (snow + limb([P(cx, cy, s, 140, 124), (hx - 6, hy + hop)], hand=False) + g(G.gift, rot=a, cx=96, cy=372, ty=hop)
            + G.hand(hx, hy + hop) + arm
            + sig(cx, cy, s, f=face(s, 'happy', 'grin')) + G.santa
            + twinkle(t, 470, 120, 16, 0)
            + text(256, 446, 'Frohe', 70, GR) + text(256, 524, 'Weihnachten!', 76, GR))


# Glühwein-Runde: the steam curls up from both mugs, the mugs rock
def gmug(x, y, rot, t, flip=False, k=1.18, ph=0.0):
    sc = f' scale({-k},{k})' if flip else f' scale({k})'
    steam = ''
    for x0, q in ((-14, 0.0), (18, 0.0)):
        pts = []
        for i in range(11):
            v = i / 10
            yy = -60 - 76 * v
            xx = x0 + (3 + 6 * v) * math.sin(2 * math.pi * (1.3 * v - t - q - ph))
            pts.append(f'{xx:.1f},{yy:.1f}')
        steam += 'M' + ' L'.join(pts) + ' '
    m = G.gmug(0, 0, 0, False, k).split('>', 1)[1]          # the mug's content without its group
    m = m[m.index('<path d="M36,-12'):]
    return (f'<g transform="translate({x},{y}) rotate({rot:.2f}){sc}">'
            f'<path d="{steam}" fill="none" stroke="{INK}" stroke-width="20" stroke-linecap="round" stroke-linejoin="round"/>'
            f'<path d="{steam}" fill="none" stroke="#fff" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/>' + m)


def gluehwein_anim(t):
    s, cx, cy = 1.25, 256, 236
    a = 4 * wave(t, 2)
    m1 = g(gmug(60, 136, -12, t), rot=a, cx=86, cy=182)
    m2 = g(gmug(452, 136, 12, t, flip=True, ph=0.3), rot=-a, cx=426, cy=182)
    return (limb([P(cx, cy, s, 145, 85), (70, 172)], hand=False) + limb([P(cx, cy, s, 345, 85), (442, 172)], hand=False)
            + m1 + m2 + G.hand(86, 182) + G.hand(426, 182)
            + sig(cx, cy, s, f=face(s, 'happy', 'grin'))
            + g(G.snowflake(256, 70, 22), rot=60 * t, cx=256, cy=70) + twinkle(t, 196, 112, 12, 0) + twinkle(t, 316, 112, 12, 0.5)
            + text(256, 462, 'Glühwein-Runde', 66, BL))


# Guten Rutsch!: the fireworks burst one after another, the horn tooting
def silvester_anim(t):
    s, cx, cy = 1.25, 256, 262
    hx, hy = P(cx, cy, s, 301, 42)
    mx, my = P(cx, cy, s, 245, 116)
    a = 6 * wave(t, 2)
    s1, s2 = P(cx, cy, s, 142, 84), P(cx, cy, s, 350, 84)
    toot = ''
    if (t * 2) % 1 < 0.5:
        ex, ey = rp(mx + 132, my, 24, mx, my)
        toot = ''.join(f'<path d="M{ex + 16 * c:.1f},{ey + 16 * d:.1f} L{ex + 34 * c:.1f},{ey + 34 * d:.1f}" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>'
                       for c, d in ((0.94, -0.34), (0.98, 0.2), (0.6, 0.8)))
    return (fburst(t, 96, 70, 64, GOLD, 0.0) + fburst(t, 436, 54, 52, PINK, 0.5, 9, 10) + fburst(t, 250, 10, 36, GR, 0.25, 8, 20)
            + g(limb([s1, (56, 196)]), rot=-a, cx=s1[0], cy=s1[1]) + g(limb([s2, (460, 210)]), rot=a, cx=s2[0], cy=s2[1])
            + sig(cx, cy, s, f=face(s, 'happy', 'o')) + G.party_hat(hx, hy, 16 + 4 * wave(t, 2, 0.25))
            + g(G.horn, cx=mx, cy=my, s=1 + 0.06 * max(0.0, wave(t, 4))) + toot
            + twinkle(t, 30, 290, 14, 0) + twinkle(t, 484, 300, 16, 0.5, BL)
            + text(256, 478, 'Guten Rutsch!', 74, GR))


# Osterhase: the ears twitch, the carrot bobs
def osterhase_anim(t):
    s, cx, cy = 1.35, 256, 262
    e1, e2 = P(cx, cy, s, 196, 50), P(cx, cy, s, 294, 50)

    def pulse(t0, d=0.12):
        u = (t - t0) / d
        return math.sin(math.pi * u) if 0 <= u <= 1 else 0.0
    r1 = -16 - 14 * pulse(0.58, 0.14)
    r2 = 16 + 16 * (pulse(0.10) + pulse(0.24))
    return (G.ear(*e1, round(r1, 2)) + G.ear(*e2, round(r2, 2))
            + limb([P(cx, cy, s, 140, 124), (52, 300)])
            + limb([P(cx, cy, s, 350, 120), (430, 318)], hand=False) + G.carrot + G.hand(428, 316)
            + sig(cx, cy, s, f=G.bunny)
            + sparkle(60, 120, 18, PINK) + sparkle(470, 110, 14)
            + text(256, 474, 'Osterhase', 86, PE))


# Alles Gute!: the candles flicker, the party hat wobbles
def geburtstag_anim(t):
    s, cx, cy = 1.05, 160, 196
    cake = G.cake
    for i, x in enumerate((-40, 0, 40)):
        fl = drop(x, -88, 10, GOLD).replace('</path>', '')
        sy = 1 + 0.18 * wave(t, 3, i * 0.31) + 0.06 * wave(t, 5, i * 0.17)
        cake = cake.replace(fl, g(fl, rot=8 * wave(t, 2, i * 0.4), cx=x, cy=-78, sx=1 - 0.5 * (sy - 1), sy=sy), 1)
    return (limb([P(cx, cy, s, 140, 110), (40, 120)]) + limb([P(cx, cy, s, 320, 130), (222, 290), (240, 338)], hand=False)
            + sig(cx, cy, s, -6, face(s, 'happy', 'grin')) + G.party_hat(*P(cx, cy, s, 296, 44), 14 + 6 * wave(t, 2), GR)
            + cake + G.hand(240, 338, r=18)
            + twinkle(t, 470, 90, 20, 0) + twinkle(t, 290, 60, 14, 0.33) + sparkle(30, 300, 14, BL)
            + text(256, 448, 'Alles Gute!', 86, GR) + text(256, 512, 'Du gibst einen aus!', 46, BL, sw=8))


# Buh!: the bats flap, the jack-o'-lantern flickers, the arms spook
def halloween_anim(t):
    s, cx, cy = 1.2, 256, 158
    k = 0.5 + 0.5 * abs(wave(t, 2)) * (0.8 + 0.2 * wave(t, 7))
    lit = '#FFE27A' if k > 0.55 else GOLD
    pk = G.pumpkin.replace(f'fill="{GOLD}" stroke="{INK}" stroke-width="7"', f'fill="{lit}" stroke="{INK}" stroke-width="7"')
    halo = f'<ellipse cx="256" cy="320" rx="200" ry="120" fill="#FFD24A" opacity="{0.12 + 0.2 * k:.2f}"/>'
    a = 6 * wave(t, 2)
    s1, s2 = P(cx, cy, s, 140, 96), P(cx, cy, s, 350, 96)
    return (halo + flap(70, 10, 1.3, -12, t) + flap(448, 40, 1.0, 14, t, 0.3) + flap(400, -18, 0.7, -6, t, 0.6)
            + g(limb([s1, (66, 118), (50, 60)]), rot=-a, cx=s1[0], cy=s1[1]) + g(limb([s2, (446, 118), (462, 60)]), rot=a, cx=s2[0], cy=s2[1])
            + sig(cx, cy, s, f=face(s, 'dot', 'grin', dy=2, brows='angry')) + pk
            + text(256, 494, 'Buh!', 104, PE))


# Noch eins?: puppy eyes, a pleading head tilt and a slow blink, the empty mug held out
def noch_eins_anim(t):
    s, cx, cy = 1.3, 210, 200
    rot = 4 * wave(t)
    blink = 0.46 <= t < 0.54
    f = face(s, 'closed' if blink else 'puppy', 'pout', dy=-3, brows='worried')
    hx, hy = P(cx, cy, s, 350, 120)
    m = 4 * wave(t, 2)
    tear = g(drop(96, 300, 12), ty=10 * ((t * 2) % 1), cx=96, cy=300, s=life((t * 2) % 1, 0.2))
    return (limb([(hx, hy), (392, 316)], hand=False)
            + sig(cx, cy, s, round(rot, 2), f)
            + g(mug(440, 318, 8, 1.1, full=False), rot=m, cx=400, cy=320)
            + f'<circle cx="396" cy="320" r="18" fill="{PE}" stroke="{INK}" stroke-width="{SW}"/>'
            + tear + text(244, 466, 'Noch eins?', 86, BL))


# Beleg hochladen: the camera flashes, the ∞ blinks, the badge pops
def beleg_anim(t):
    s, cx, cy = 0.9, 236, 128
    blink = 0.34 <= t < 0.46
    f = face(s, 'closed' if blink else 'dot', 'smile', dy=9, blush=False)
    fl = 0.0
    if 0.28 <= t < 0.56:
        fl = math.sin(math.pi * (t - 0.28) / 0.28)
    flash = ''
    if fl > 0:
        rays = ''.join(f'M{426 + 78 * math.cos(a):.1f},{380 + 78 * math.sin(a):.1f} L{426 + (78 + 44 * fl) * math.cos(a):.1f},{380 + (78 + 44 * fl) * math.sin(a):.1f} '
                       for a in (math.radians(d) for d in range(0, 360, 36)))
        flash = (f'<circle cx="426" cy="380" r="{66 + 46 * fl:.1f}" fill="#FFF3B0" opacity="{0.75 * fl:.2f}"/>'
                 f'<path d="{rays}" stroke="{INK}" stroke-width="20" stroke-linecap="round"/>'
                 f'<path d="{rays}" stroke="#FFF3B0" stroke-width="9" stroke-linecap="round"/>')
    bump = 1 + 0.12 * math.sin(math.pi * (t - 0.3) / 0.25) if 0.3 <= t < 0.55 else 1.0
    lens = f'<circle cx="426" cy="380" r="{7 + 6 * fl:.1f}" fill="#FFF3B0"/>' if fl > 0 else ''
    return (sig(cx, cy, s, f=f) + g(G.receipt, rot=2.5 * wave(t), cx=240, cy=430)
            + f'<circle cx="150" cy="166" r="17" fill="{PE}" stroke="{INK}" stroke-width="{SW}"/><circle cx="330" cy="150" r="17" fill="{PE}" stroke="{INK}" stroke-width="{SW}"/>'
            + g(flash + g(G.badge(426, 374, 66, GR, G.cam) + lens, cx=426, cy=374, s=bump), ty=round(5 * wave(t), 2))
            + text(256, 506, 'Beleg hochladen', 60, GR))


A = {
    'servus_anim': (servus_anim, 16, 70, 'Servus! (animiert)'),
    'huepfen_anim': (huepfen_anim, 16, 70, 'Poolmeier hüpft vor Freude (animiert)'),
    'prost_anim': (prost_anim, 18, 70, 'Prost! (animiert)'),
    'poolparty_anim': (poolparty_anim, 12, 90, 'Poolparty! (animiert)'),
    'pegel_anim': (pegel_anim, 20, 80, 'Poolpegel sinkt… (animiert)'),
    'weihnachten_anim': (weihnachten_anim, 12, 90, 'Frohe Weihnachten (animiert)'),
    'gluehwein_anim': (gluehwein_anim, 12, 90, 'Glühwein-Runde (animiert)'),
    'silvester_anim': (silvester_anim, 12, 90, 'Guten Rutsch! (animiert)'),
    'osterhase_anim': (osterhase_anim, 18, 70, 'Osterhase (animiert)'),
    'geburtstag_anim': (geburtstag_anim, 12, 90, 'Alles Gute! (animiert)'),
    'halloween_anim': (halloween_anim, 16, 80, 'Buh! (animiert)'),
    'noch_eins_anim': (noch_eins_anim, 16, 80, 'Noch eins? (animiert)'),
    'beleg_anim': (beleg_anim, 16, 80, 'Beleg hochladen (animiert)'),
}

if __name__ == '__main__':
    main(A, G.svg, os.path.join(HERE, '..', '..', 'poolmeier'), sys.argv[1:])
