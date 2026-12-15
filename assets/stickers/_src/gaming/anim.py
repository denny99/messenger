#!/usr/bin/env python3
"""Animated stickers of the `gaming` pack (keys ending in _anim), drawn with the helpers of gen.py.

Run:  python3 anim.py [key ...]   -> writes ../../gaming/<key>.webp (see ../animate.py)
gen.py stays untouched; its static SVGs are not affected.
"""
import math, os, random, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]
import gen as G  # noqa: E402
from animate import wave, ease, pop, life, g, main  # noqa: E402

INK, SW, ln, shape, text = G.INK, G.SW, G.ln, G.shape, G.text
GOLD, RED, BLUE, GREEN, PINK = G.GOLD, G.RED, G.BLUE, G.GREEN, G.PINK


def svg(v):
    """gen.svg, also for frames that bring their own defs as (defs, inner)."""
    return G.svg(v[1], defs=v[0]) if isinstance(v, tuple) else G.svg(v)


def lerp(a, b, u):
    return a + (b - a) * u


# ---------------------------------------------------------------- the d20 tumbles in from the top right and lands
NUMS = ['7', '13', '4', '16', '9', '2', '11', '18', '5', '14', '8', '3']


def tumble(t, land, x1, y1, R, num, rot1):
    """Die for loop time t: tumbles in from the right below the dog's head, bounces once, lies still from t = land
    on, showing num."""
    if t >= land:
        return G.d20(x1, y1, R, num, rot1)
    u = t / land
    x = lerp(x1 + 30, x1, u)
    if u < 0.55:
        v = u / 0.55
        y = y1 - 125 * (1 - v * v)
    else:
        v = (u - 0.55) / 0.45
        y = y1 - 64 * 4 * v * (1 - v)
    return G.d20(x, y, R * 0.92, NUMS[int(u * 11) % len(NUMS)], rot1 + 640 * (1 - u))


def thud(t, land, x, y):
    """Dust lines on either side of the die for a moment after it lands."""
    u = (t - land) / 0.14
    if not 0 <= u < 1:
        return ''
    k = 1 + 0.6 * u
    return G.motion(f'M{x - 70 * k:.0f},{y - 6:.0f} L{x - 96 * k:.0f},{y - 20 * k:.0f}', f'M{x + 70 * k:.0f},{y - 6:.0f} L{x + 96 * k:.0f},{y - 20 * k:.0f}',
                    f'M{x - 64 * k:.0f},{y + 16:.0f} L{x - 98 * k:.0f},{y + 14:.0f}', f'M{x + 64 * k:.0f},{y + 16:.0f} L{x + 98 * k:.0f},{y + 14:.0f}',
                    col='#9AA3AD')


# Nat 20: the die tumbles, lands on 20, the dog cheers
def nat20_anim(t):
    land = 0.4
    die = tumble(t, land, 470, 396, 60, '20', -8)
    if t < land:
        dog = G.dog_sit(G.head_sit(eye_='wide', mo='o', br='up', ears='up', rot=-2))
        return dog + die + text(256, 540, 'Nat 20!', 100, GOLD)
    u = t - land
    hop = math.sin(math.pi * u / 0.3) if u < 0.3 else 0
    dog = g(G.dog_sit(G.head_sit(eye_='happy', mo='open', br='up', ears='up', rot=-24, blush=0.5), raise_=(426, 226), tail='up'),
            ty=-18 * hop)
    sp = ''.join(g(G.sparkle(x, y, r), cx=x, cy=y, s=pop(t, land + d) * (0.75 + 0.25 * wave(t, 2, d)))
                 for x, y, r, d in ((520, 270, 20, 0.0), (400, 300, 14, 0.06), (250, 40, 16, 0.12), (60, 200, 14, 0.18)))
    return dog + die + thud(t, land, 470, 440) + sp + text(256, 540, 'Nat 20!', 100, GOLD)


# Nat 1: the die tumbles, lands on 1, the paw goes to the face
def nat1_anim(t):
    land = 0.36
    die = tumble(t, land, 452, 396, 60, '1', 12)
    if t < land:
        return G.dog_sit(G.head_sit(eye_='open', mo='smile', br='up', ears='up', rot=-6)) + die + text(256, 540, 'Nat 1…', 100, '#fff')
    v = ease((t - land - 0.08) / 0.2)               # a short stare, then the facepalm
    hd = G.head_sit(eye_='wide' if v == 0 else 'closed', mo='o' if v == 0 else 'frown', br='up' if v == 0 else 'sad',
                    ears='up' if v < 0.5 else 'back', rot=lerp(-6, 18, v), y=lerp(138, 160, v))
    paw = (lerp(356, 394, v), lerp(444, 140, v)) if v > 0 else None
    dog = G.dog_sit(hd, raise_=paw, paw_over_head=v > 0.6)
    sigh = ''
    if t > 0.7:
        k = ease((t - 0.7) / 0.15)
        sigh = g(G.motion('M232,70 Q212,94 232,118', 'M204,84 Q190,98 204,112', col='#9AA3AD'), tx=12 * (1 - k), cx=220, cy=94, s=k)
    return dog + die + thud(t, land, 452, 440) + sigh + text(256, 540, 'Nat 1…', 100, '#fff')


# Lag: RGB split and glitch slices flicker
def lag_anim(t):
    i = round(t * 14)
    r = random.Random(7 * i + 3)
    heavy = i % 3 != 1
    sp = r.choice((10, 16, 22, 28)) if heavy else r.choice((3, 6))
    jump = r.choice((-10, 0, 0, 8)) if heavy else 0
    bands = []
    for _ in range(3 if heavy else 1):
        y = r.randrange(90, 450)
        bands.append((y, r.randrange(12, 40), r.choice((-34, -24, -14, 16, 26, 36))))
    defs = ('<defs><g id="dog">' + G.dog + '</g>'
            '<filter id="fc"><feFlood flood-color="#26D9E8"/><feComposite in2="SourceAlpha" operator="in"/></filter>'
            '<filter id="fm"><feFlood flood-color="#F2479B"/><feComposite in2="SourceAlpha" operator="in"/></filter>'
            + ''.join(f'<clipPath id="g{k}"><rect x="-60" y="{y}" width="640" height="{h}"/></clipPath>' for k, (y, h, _) in enumerate(bands))
            + '</defs>')
    use = '<use href="#dog" xlink:href="#dog"/>'
    out = (f'<g transform="translate({jump - sp},0)" filter="url(#fc)" opacity="0.9">{use}</g>'
           f'<g transform="translate({jump + sp},0)" filter="url(#fm)" opacity="0.9">{use}</g>'
           f'<g transform="translate({jump},0)">{use}</g>'
           + ''.join(f'<g clip-path="url(#g{k})"><g transform="translate({jump + dx},0)">{use}</g></g>' for k, (_, _, dx) in enumerate(bands)))
    px = ((40, 90, 26, '#26D9E8'), (70, 60, 16, '#F2479B'), (480, 220, 30, '#F2479B'), (500, 180, 16, '#26D9E8'),
          (30, 300, 18, '#9AA3AD'), (470, 330, 22, '#26D9E8'), (200, 40, 14, '#9AA3AD'), (440, 90, 18, '#F2479B'), (90, 380, 14, '#26D9E8'))
    out += ''.join(f'<rect x="{x + r.choice((-8, 0, 8))}" y="{y}" width="{w}" height="{w}" fill="{c}" stroke="{INK}" stroke-width="4"/>'
                   for x, y, w, c in px if r.random() < 0.6)
    ts = sp * 0.6 + 2
    out += (text(256 - ts, 540, 'Lag!', 116, '#26D9E8', '#26D9E8', 0) + text(256 + ts, 540, 'Lag!', 116, '#F2479B', '#F2479B', 0)
            + text(256 + (jump // 2 if heavy else 0), 540, 'Lag!', 116, '#fff'))
    return defs, out


# Loading: the bar fills (with a stall) and starts over
def loading_anim(t):
    p = ease(min(1.0, t / 0.4)) * 0.55 if t < 0.5 else 0.55 + 0.45 * ease(min(1.0, (t - 0.5) / 0.32))
    w = 44 + (308 - 44) * p
    off = (t * 34 * 6) % 34
    full = t >= 0.82
    bar = (f'<rect x="96" y="-30" width="320" height="56" rx="28" fill="#fff" stroke="{INK}" stroke-width="{SW}"/>'
           f'<clipPath id="pb"><rect x="102" y="-24" width="{w:.1f}" height="44" rx="22"/></clipPath>'
           f'<rect x="102" y="-24" width="{w:.1f}" height="44" rx="22" fill="{GREEN if full else BLUE}"/>'
           f'<g clip-path="url(#pb)">' + ''.join(ln(f'M{x + off:.1f},30 L{x + off + 30:.1f},-34', '#B5E6A8' if full else '#8FD3F4', 12)
                                                 for x in range(56, 420, 34)) + '</g>')
    hd = G.head_sit(eye_='open' if full else 'tired', mo='smile' if full else 'flat', br='up' if full else 'none',
                    ears='up' if full else 'down', rot=-6 if full else 0, y=150 if full else 156)
    sp = g(G.sparkle(440, -10, 16), cx=440, cy=-10, s=pop(t, 0.82)) if full else ''
    return bar + G.dog_sit(hd) + sp + text(256, 540, 'Loading…', 92, '#fff')


# Rasten?: the campfire flickers, sparks rise
REST_DOG = '<g transform="translate(-76,60)">' + G.dog_lie(dict(G.LIE_HEAD, rot=-8, eye_='happy', mo='pant', blush=0.5)) + '</g>'
REST_SKY = G.moon + G.star(150, 40, 10, '#fff', 0, 4) + G.star(30, 160, 8, '#fff', 0, 4)


def fire(t):
    outer = shape('M0,-150 C30,-110 70,-80 56,-30 C50,-6 24,4 0,4 C-24,4 -50,-6 -56,-30 C-66,-70 -30,-90 -18,-120 C-12,-100 -4,-96 0,-150 Z', '#F28A2E')
    inner = shape('M0,-86 C18,-64 34,-46 28,-22 C24,-8 12,-2 0,-2 C-12,-2 -26,-8 -28,-22 C-32,-46 -10,-58 0,-86 Z', GOLD, 4.5)
    return ('<g transform="translate(486,312) scale(0.8)">'
            + shape('M-80,20 L60,-14 L72,8 L-70,42 Z', G.WOOD, 5) + shape('M80,20 L-60,-14 L-72,8 L70,42 Z', G.WOODD, 5)
            + g(outer, rot=4 * wave(t, 2), cx=0, cy=4, sx=1 + 0.05 * wave(t, 3, 0.3), sy=1 + 0.11 * wave(t, 2, 0.1))
            + g(inner, rot=-5 * wave(t, 2, 0.25), cx=0, cy=0, sx=1 + 0.06 * wave(t, 2, 0.6), sy=1 + 0.16 * wave(t, 3, 0.5))
            + '</g>')


def rest_anim(t):
    sparks = ''
    for x0, ph, dx, r in ((486, 0.0, -20, 6), (500, 0.25, 24, 5), (476, 0.5, 8, 7), (494, 0.75, -30, 5)):
        u = (t + ph) % 1
        k = life(u, 0.2)
        if k > 0:
            x, y = x0 + dx * u + 8 * wave(u, 1.5), 196 - 170 * u
            sparks += g(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r}" fill="{GOLD}" stroke="{INK}" stroke-width="3"/>', cx=x, cy=y, s=k)
    glow = f'<ellipse cx="486" cy="300" rx="{70 + 6 * wave(t, 2):.1f}" ry="22" fill="#F7C548" opacity="{0.22 + 0.08 * wave(t, 3):.2f}"/>'
    return REST_SKY + REST_DOG + G.stick + glow + fire(t) + sparks + text(256, 440, 'Rasten?', 96, '#fff')


# AFK: breathing, Zzz rising
AFK_DOG = G.dog_lie(dict(x=750, y=282, rot=8, s=1.45, eye_='closed', mo='smile', br='none', ears='flop'), down=True, front_logo=G.HS_AFK)


def afk_anim(t):
    b = wave(t)
    zz = ''
    for i in range(3):
        u = (t + i / 3) % 1
        k = life(u, 0.25)
        if k > 0:
            x, y = 396 + 110 * u, 176 - 150 * u
            zz += g(text(x, y, 'Z' if u < 0.5 else 'z', 50 + 26 * u, '#fff', rot=-10), cx=x, cy=y - 20, s=k)
    return g(AFK_DOG, cx=256, cy=262, sx=1 + 0.006 * b, sy=1 + 0.035 * b) + zz + text(256, 400, 'AFK', 120, BLUE)


# Level Up!: arrows rise, the dog bounces
LVL_DOG = ('<g transform="translate(-10,-40) rotate(-8 256 300)">'
           + G.dog_sit(G.head_sit(eye_='happy', mo='open', br='up', ears='up', blush=0.5, rot=-24), raise_=(432, 214), raise_far=(412, 236), tail='up')
           + '</g>')


def levelup_anim(t):
    h = math.sin(math.pi * t)
    squash = 1 - 0.07 * max(0.0, 1 - h * 4)
    dog = g(g(LVL_DOG, cx=256, cy=420, sx=2 - squash, sy=squash), ty=-44 * h)
    arrows = ''
    for x, s, ph in ((60, 1.0, 0.0), (500, 1.1, 0.5), (16, 0.65, 0.3), (522, 0.7, 0.8)):
        u = (t + ph) % 1
        k = life(u, 0.2)
        if k > 0:
            arrows += G.arrow(x, 360 - 280 * u, s * k)
    lines = G.motion('M180,470 L170,500', 'M250,474 L250,506', 'M320,470 L330,500') if h > 0.45 else ''
    tw = lambda x, y, r, ph: g(G.sparkle(x, y, r), cx=x, cy=y, s=0.45 + 0.55 * abs(wave(t, 1, ph)))
    return (arrows + lines + dog + tw(256, 0, 18, 0) + tw(470, 90, 14, 0.33) + tw(40, 320, 12, 0.66)
            + text(256, 570, 'Level Up!', 92, GREEN))


# Rage Quit: the controller flies off spinning, then the next one
RQ_BITS = ((0, -1), (0.9, -0.4), (0.6, 0.8), (-0.8, 0.6), (-0.9, -0.5))


def ragequit_anim(t):
    jit = 3 * wave(t, 6)
    hd = g(G.head_sit(eye_='angry', mo='snarl', br='angry', ears='back', rot=-6), tx=jit)
    back = front = extra = ''
    if t < 0.14 or t >= 0.82:                        # held low in the raised paw (a fresh one pops in), shaking
        s = 0.72 * (pop(t, 0.82, 0.12) if t >= 0.82 else 1)
        front = G.controller(466, 262, s, -18 + 6 * wave(t, 6))
    elif t < 0.6:                                     # thrown straight up past the snout (behind the head), spinning
        u = (t - 0.14) / 0.46
        e = 1 - (1 - u) ** 2
        x, y = lerp(466, 500, e), lerp(262, 16, e)
        if u > 0.15:
            back += G.motion(f'M{x - 40:.0f},{y + 70:.0f} L{x - 46:.0f},{y + 120:.0f}', f'M{x + 34:.0f},{y + 70:.0f} L{x + 38:.0f},{y + 116:.0f}')
        back += G.controller(x, y, 0.72 - 0.17 * u, -18 + 720 * e)
    else:                                             # it breaks apart up in the corner
        u = (t - 0.6) / 0.22
        if u < 0.55:
            extra += G.burst(500, 16, 56 * (0.6 + 0.5 * u), 30 * (0.6 + 0.5 * u), 9, GOLD)
        extra += ''.join(shape(f'M{500 + 54 * u * dx:.0f},{16 + 50 * u * dy:.0f} l14,-6 l4,14 l-12,6 Z', G.PADGREY, 4) for dx, dy in RQ_BITS)
    out = G.dog_sit(hd, raise_=(432, 222), back=back, front=front) + extra
    out += g(G.anger(120, 110), cx=120, cy=110, s=1 + 0.18 * abs(wave(t, 3)))
    return out + text(256, 540, 'Rage Quit!', 90, RED)


# Sieg!: the crown sparkles, confetti falls
VIC_DOG = G.dog_sit(G.head_sit(eye_='happy', mo='smile', br='norm', rot=-24, over=G.crown, blush=0.4), tail='up')
CONF = ((50, RED, 0.0, 1.0), (120, BLUE, 0.35, -1), (80, PINK, 0.7, 1), (470, GREEN, 0.15, -1), (510, GOLD, 0.5, 1),
        (440, BLUE, 0.85, 1), (180, GOLD, 0.6, -1), (536, PINK, 0.25, 1), (24, GREEN, 0.45, -1))


def victory_anim(t):
    conf = ''
    for x0, c, ph, d in CONF:
        u = (t + ph) % 1
        k = life(u, 0.12)
        if k > 0:
            x, y = x0 + 14 * wave(u, 1.5, ph), -30 + 330 * u
            r = d * 360 * u + 40 * ph
            conf += (f'<g transform="translate({x:.1f},{y:.1f}) rotate({r:.0f}) scale({k:.3f},{k * (0.6 + 0.4 * abs(wave(u, 2))):.3f})">'
                     f'<rect x="-7" y="-12" width="14" height="24" rx="3" fill="{c}" stroke="{INK}" stroke-width="3.5"/></g>')
    glint = ''.join(g(G.sparkle(x, y, r, '#fff'), cx=x, cy=y, s=max(0.0, wave(t, 1, ph)) ** 0.7)
                    for x, y, r, ph in ((236, 0, 16, 0.0), (360, 30, 13, 0.33), (300, -34, 11, 0.66)))
    return conf + VIC_DOG + glint + text(256, 540, 'Sieg!', 120, GOLD)


A = {
    'nat20_anim': (nat20_anim, 16, 80, 'W20 kullert, landet auf 20 und der Hund jubelt (animiert)'),
    'nat1_anim': (nat1_anim, 20, 70, 'W20 kullert, landet auf 1 und der Hund macht Facepalm (animiert)'),
    'lag_anim': (lag_anim, 14, 80, 'Hund flackert mit Glitch und Farbversatz: Lag! (animiert)'),
    'loading_anim': (loading_anim, 20, 80, 'Ladebalken füllt sich, der Hund wartet: Loading… (animiert)'),
    'rest_anim': (rest_anim, 16, 80, 'Lagerfeuer flackert, Funken steigen: Rasten? (animiert)'),
    'afk_anim': (afk_anim, 18, 80, 'Hund schläft auf dem Headset, Zzz steigen auf: AFK (animiert)'),
    'levelup_anim': (levelup_anim, 14, 80, 'Hund hüpft, Pfeile steigen: Level Up! (animiert)'),
    'ragequit_anim': (ragequit_anim, 18, 70, 'Hund schleudert den Controller weg: Rage Quit! (animiert)'),
    'victory_anim': (victory_anim, 12, 90, 'Hund mit funkelnder Krone und Konfetti: Sieg! (animiert)'),
}

if __name__ == '__main__':
    main(A, svg, os.path.join(HERE, '..', '..', 'gaming'), sys.argv[1:])
