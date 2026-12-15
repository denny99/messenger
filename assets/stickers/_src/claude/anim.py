#!/usr/bin/env python3
"""Animated stickers of the `claude` pack (keys ending in _anim), drawn with the helpers of gen.py.

Run:  python3 anim.py [key ...]   -> writes ../../claude/<key>.webp (see ../animate.py)
gen.py stays untouched; its static SVGs are not affected.
"""
import math, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]
import gen as G  # noqa: E402
from animate import wave, ease, pop, g, main  # noqa: E402

INK, OR, SW = G.INK, G.OR, G.SW


# winkt: the raised arm swings about the shoulder
def wave_anim(t):
    a = 16 * wave(t)
    arm = g(G.limb([(366, 286), (418, 212), (426, 168)])
            + f'<path d="M448,128 Q470,150 468,182" fill="none" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>'
              f'<path d="M470,110 Q500,142 494,190" fill="none" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>',
            rot=a, cx=366, cy=286)
    return G.char(G.eyes('happy') + G.mouth('grin') + G.cheeks(), back=G.limb([(146, 292), (110, 342)]) + arm)


# hüpft vor Freude: squash on the ground, then a jump with both arms up
def huepfen_anim(t):
    if t < 0.25:                         # squash and stretch on the ground
        u = t / 0.25
        h, sy = 0, 1 - 0.12 * math.sin(math.pi * u)
    else:
        u = (t - 0.25) / 0.75
        h, sy = 96 * 4 * u * (1 - u), 1 + 0.05 * math.sin(math.pi * u)
    arm_a = 14 * (h / 96)
    arms = (g(G.limb([(150, 280), (96, 196), (92, 150)]), rot=-arm_a, cx=150, cy=280)
            + g(G.limb([(362, 280), (416, 196), (420, 150)]), rot=arm_a, cx=362, cy=280))
    char = arms + G.feet() + G.antenna() + G.body() + G.eyes('happy') + G.mouth('grin') + G.cheeks()
    char = g(g(char, cx=256, cy=422, sx=1 / sy ** 0.5, sy=sy), ty=-h)
    tw = lambda x, y, r, ph: g(G.sparkle(x, y, r), cx=x, cy=y, s=0.55 + 0.45 * abs(wave(t, 1, ph)))
    return char + tw(66, 120, 26, 0) + tw(450, 90, 22, 0.33) + tw(470, 300, 16, 0.66) + tw(44, 330, 14, 0.15)


# Tests grün: the three checks pop in one after another
def tests_green_anim(t):
    board = (f'<rect x="150" y="262" width="212" height="182" rx="18" fill="#C98B55" stroke="{INK}" stroke-width="{SW}"/>'
             f'<rect x="168" y="284" width="176" height="146" rx="8" fill="#fff" stroke="{INK}" stroke-width="6"/>'
             f'<rect x="222" y="248" width="68" height="30" rx="10" fill="#8E9AAB" stroke="{INK}" stroke-width="8"/>'
             + ''.join(f'<path d="M232,{y} L322,{y}" stroke="#B9AFA4" stroke-width="10" stroke-linecap="round"/>' for y in (318, 358, 398)))
    for i, y in enumerate((318, 358, 398)):
        k = pop(t, 0.08 + 0.18 * i, 0.14)
        if k > 0:
            board += g(G.check(196, y, 0.9, 11), cx=197, cy=y, s=k)
    done = pop(t, 0.62, 0.14)
    happy = t >= 0.62
    out = G.char(G.eyes('happy' if happy else 'dot') + G.mouth('grin' if happy else 'focus') + G.cheeks(), belly=False,
                 front=board + G.hand(152, 330) + G.hand(360, 330) + G.text(256, 512, 'Tests grün', 70, G.GREEN))
    if done:
        out += g(G.sparkle(452, 214, 26), cx=452, cy=214, s=done) + g(G.sparkle(76, 236, 18), cx=76, cy=236, s=done)
    return out


# tippt am Laptop: the hands take turns on the keys, a blink near the end
def laptop_anim(t):
    l = max(0.0, wave(t, 3))
    r = max(0.0, wave(t, 3, 0.5))
    ly, ry = 398 - 22 * l, 398 - 22 * r
    marks = ''
    if l > 0.3:
        marks += f'<path d="M130,372 L104,360 M126,392 L98,394" stroke="{INK}" stroke-width="7" stroke-linecap="round"/>'
    if r > 0.3:
        marks += f'<path d="M382,372 L408,360 M386,392 L414,394" stroke="{INK}" stroke-width="7" stroke-linecap="round"/>'
    blink = 0.80 <= t < 0.88
    face = ((G.eyes('closed', 0, 10).replace('236', '246') if blink else G.eyes('dot', 0, 10)) + G.mouth('focus') + G.cheeks(0.6)
            + f'<path d="M196,206 L228,214 M316,206 L284,214" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>')
    return G.char(face, back=G.limb([(146, 292), (128, 340)]) + G.limb([(366, 292), (384, 340)]),
                  front=G.laptop + G.limb([(150, 330), (182, ly)]) + G.limb([(362, 330), (330, ry)]) + marks)


# Ich prüf das: the antenna blinks, the magnifier scans left and right
def inspect_anim(t):
    on = (t * 2) % 1 < 0.5
    dx, dy = 12 * wave(t), 4 * wave(t, 2)
    glow = ''
    if on:
        glow = (f'<circle cx="256" cy="102" r="34" fill="#F7C548" opacity="0.45"/>'
                + ''.join(f'<path d="M{x1},{y1} L{x2},{y2}" stroke="#F7C548" stroke-width="8" stroke-linecap="round"/>'
                          for x1, y1, x2, y2 in ((216, 84, 196, 74), (296, 84, 316, 74), (212, 112, 192, 120), (300, 112, 320, 120), (256, 60, 256, 42))))
    face = (f'<path d="M196,238 L232,238" stroke="{INK}" stroke-width="9" stroke-linecap="round"/>'
            f'<path d="M192,212 L232,222" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>' + G.mouth('hmm') + G.cheeks(0.6))
    return G.char(face, extra_back=glow, bulb='#F7C548' if on else G.CR,
                  back=G.limb([(146, 292), (112, 342)]),
                  front=g(G.lens, tx=dx, ty=dy) + G.limb([(366, 300), (404 + dx, 350 + dy)]) + G.hand(406 + dx, 352 + dy)
                  + G.text(256, 500, 'Ich prüf das', 68, '#5BB8E8'))


# ---------------------------------------------------------------- seasonal and more (second batch)
from animate import life  # noqa: E402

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


# Frohe Weihnachten: snow falls, the gift wiggles in the hands
def weihnachten_anim(t):
    flakes = ((60, 20, 32, 0.0), (470, 10, 28, 0.5), (34, 40, 22, 0.33), (486, 40, 22, 0.83), (90, 30, 18, 0.66), (440, 20, 18, 0.16))
    a = 6 * wave(t, 4) * math.sin(math.pi * min(1.0, t / 0.5)) if t < 0.5 else 0
    hop = -10 * abs(math.sin(math.pi * min(1.0, t / 0.5) * 4)) if t < 0.5 else 0
    cx, cy = 256, 424
    gift = g(G.gift(184, 340, 144, 84, G.SANTA), rot=a, cx=cx, cy=cy, ty=hop)
    (hlx, hly), (hrx, hry) = rp(184, 376, a, cx, cy), rp(328, 376, a, cx, cy)
    return (snow(t, flakes, 300)
            + G.feet() + G.body(False) + G.eyes('happy', 0, 8) + G.mouth('grin') + G.cheeks() + G.santa_hat()
            + G.limb([(150, 300), (hlx, hly + hop)]) + G.limb([(362, 300), (hrx, hry + hop)])
            + gift + G.hand(round(hlx, 1), round(hly + hop, 1)) + G.hand(round(hrx, 1), round(hry + hop, 1))
            + G.text(256, 506, 'Frohe Weihnachten', 56, G.SANTA))


# Guten Rutsch: the fireworks burst one after another, the arms cheer
def guten_rutsch_anim(t):
    a = 7 * wave(t, 2)
    fw = (burst(t, 72, 66, 58, GOLD, 0.0) + burst(t, 444, 60, 62, '#5BB8E8', 0.5) + burst(t, 496, 222, 34, '#E8789B', 0.25)
          + burst(t, 26, 222, 32, '#7BC67B', 0.75))
    arms = (g(G.limb([(150, 280), (96, 196), (92, 150)]), rot=-a, cx=150, cy=280)
            + g(G.limb([(362, 280), (416, 196), (420, 150)]), rot=a, cx=362, cy=280))
    return (fw + arms + G.feet() + G.body() + G.hat + G.eyes('happy') + G.mouth('grin') + G.cheeks()
            + G.text(256, 504, 'Guten Rutsch!', 66, GOLD))


# Frohes neues Jahr: the sparkler fizzles and sprays sparks, the arm waves it
def neujahr_anim(t):
    a = 6 * wave(t, 2)
    fi = int(round(t * 12))
    arm = g(sparkler(t, 420, 214, 472, 108, 48, fi) + G.limb([(366, 286), (414, 220)]) + G.hand(418, 214), rot=a, cx=366, cy=286)
    return (G.char(G.eyes('happy') + G.mouth('grin') + G.cheeks(), back=G.limb([(146, 292), (110, 342)]), front=arm)
            + G.text(128, 98, '2027', 76, GOLD, rot=-8) + twinkle(t, 52, 176, 18, 0) + twinkle(t, 222, 36, 14, 0.5, '#fff')
            + G.text(256, 504, 'Frohes neues Jahr!', 54, '#5BB8E8'))


# Hasenohren: the ears twitch, the egg rocks
def osterhase_anim(t):
    def pulse(t0, d=0.12):
        u = (t - t0) / d
        return math.sin(math.pi * u) if 0 <= u <= 1 else 0.0
    right = -24 - 16 * (pulse(0.10) + pulse(0.24))
    left = -8 + 14 * pulse(0.60, 0.14)
    ear = G._ear
    egg = g(G.egg(440, 414, 0.62, '#E8789B', '#8FD3F4', GOLD, 16, 'e3'), rot=12 * wave(t, 2), cx=440, cy=452)
    return (f'<g transform="rotate({left:.2f} 220 180)">{ear}</g><g transform="translate(512,0) scale(-1,1) rotate({right:.2f} 220 180)">{ear}</g>'
            + G.feet() + G.body(False)
            + f'<path d="M166,210 Q256,146 346,210" fill="none" stroke="{INK}" stroke-width="30" stroke-linecap="round"/>'
            f'<path d="M166,210 Q256,146 346,210" fill="none" stroke="#E8789B" stroke-width="10" stroke-linecap="round"/>'
            + G.eyes('happy') + G.mouth('grin') + G.cheeks(1.0)
            + G.limb([(150, 312), (206, 322)]) + G.limb([(362, 312), (306, 322)]) + G.hand(210, 322, 20) + G.hand(302, 322, 20)
            + egg + twinkle(t, 80, 120, 22, 0, '#FF8FA3') + twinkle(t, 440, 110, 18, 0.5))


# Alles Gute: the candles flicker, confetti flutters down
def geburtstag_anim(t):
    return (confetti(t) + '<g transform="translate(0,-50)">' + G.feet() + G.body(False) + G.hat + G.eyes('happy') + G.mouth('grin')
            + G.cheeks() + '</g>'
            + G.limb([(150, 262), (148, 340)]) + G.limb([(362, 262), (364, 340)])
            + cake(136, 334, 240, 96, (196, 256, 316), t)
            + G.hand(146, 346) + G.hand(366, 346)
            + G.text(256, 510, 'Alles Gute!', 76, '#E8789B'))


# Buh!: the ghost sways, the bats flap, the pumpkin glows
def halloween_anim(t):
    GH = G.GHOST
    ghost = (f'<clipPath id="gc"><path d="{GH}"/></clipPath><path d="{GH}" fill="#fff"/>'
             f'<g clip-path="url(#gc)"><ellipse cx="400" cy="330" rx="70" ry="200" fill="#E3E8EF"/></g>'
             f'<path d="{GH}" fill="none" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
             + ''.join(f'<ellipse cx="{x}" cy="224" rx="25" ry="31" fill="{OR}" stroke="{INK}" stroke-width="8"/>'
                       f'<ellipse cx="{x + 2}" cy="228" rx="12" ry="15" fill="{INK}"/><circle cx="{x + 6}" cy="222" r="4.5" fill="#fff"/>' for x in (212, 300))
             + f'<ellipse cx="256" cy="300" rx="24" ry="30" fill="#3A2E2A" stroke="{INK}" stroke-width="7"/>'
             + G.antenna().replace('M256,152 L256,112', 'M256,96 L256,66').replace('cy="102"', 'cy="56"'))
    return (flap(92, 96, 1.1, t) + flap(432, 70, 1.3, t, 0.3)
            + f'<ellipse cx="208" cy="438" rx="34" ry="20" fill="{G.ORD}" stroke="{INK}" stroke-width="{SW}"/>'
            f'<ellipse cx="304" cy="438" rx="34" ry="20" fill="{G.ORD}" stroke="{INK}" stroke-width="{SW}"/>'
            + g(ghost, rot=4 * wave(t), cx=256, cy=430, ty=-6 * abs(wave(t)))
            + glow_pumpkin(462, 434, 0.4, t)
            + G.text(256, 534, 'Buh!', 96, '#B48BE0'))


# Kontext voll: the papers keep bursting out of the head, the eyes spin
def context_full_anim(t):
    ox, oy = 256, 160
    papers = ''
    for i, (x, y, r, s) in enumerate(((110, 70, -28, 1), (200, 20, -10, 1.1), (316, 16, 14, 1.1), (412, 66, 30, 1),
                                      (462, 168, 50, 0.85), (52, 170, -48, 0.85))):
        u = (t + i / 6) % 1
        k = life(u, 0.1)
        if k <= 0:
            continue
        m = 0.15 + 0.85 * ease(min(1.0, u / 0.55))
        px, py = ox + (x - ox) * m, oy + (y - oy) * m
        papers += G.paper(round(px, 1), round(py, 1), round(r * m + 40 * (u - 0.5), 1), s * (0.5 + 0.5 * k) * (0.6 + 0.4 * m))
    burst_ = g(G.burst, cx=256, cy=150, s=1 + 0.07 * wave(t, 3))
    swirl = ''.join(g(f'<path d="M{x},{236} m-4,0 a4,4 0 1,1 8,0 a9,9 0 1,1 -18,0 a14,14 0 1,1 28,0" fill="none" stroke="{INK}" stroke-width="6" stroke-linecap="round"/>',
                      rot=-360 * t, cx=x - 1, cy=236) for x in (214, 298))
    sh = 3 * wave(t, 4)
    return (burst_ + papers
            + G.feet() + G.body() + swirl + G.mouth('wavy') + G.cheeks()
            + g(G.limb([(146, 292), (100, 250), (96, 214)], 30) + G.hand(96, 214), rot=sh, cx=146, cy=292)
            + g(G.limb([(366, 292), (412, 250), (416, 214)]) + G.hand(416, 214), rot=-sh, cx=366, cy=292)
            + G.text(256, 500, 'Kontext voll', 70, '#F7C548'))


# Gute Nacht: slow breathing under the nightcap, Zzz drift up, the stars twinkle
def goodnight_anim(t):
    b = wave(t)
    sleeper = (G.limb([(146, 300), (130, 352)]) + G.limb([(366, 300), (382, 352)])
               + G.feet() + G.body() + G.eyes('closed', 0, 8) + G.mouth('smile') + G.cheeks(1.0) + G.cap)
    sleeper = g(sleeper, cx=256, cy=422, sx=1 + 0.012 * b, sy=1 + 0.03 * b)
    zz = ''
    for i in range(3):
        u = (t + i / 3) % 1
        k = life(u, 0.25)
        if k > 0:
            x, y = 330 + 130 * u, 120 - 100 * u
            zz += g(G.text(round(x, 1), round(y, 1), 'Z' if u < 0.5 else 'z', round(40 + 26 * u), '#fff', rot=-10), cx=x, cy=y - 18, s=k)
    moon = (f'<path d="M96,40 A62,62 0 1,0 150,140 A48,48 0 1,1 96,40 Z" fill="#F7C548" stroke="{INK}" stroke-width="8" stroke-linejoin="round"/>'
            + twinkle(t, 176, 50, 16, 0, '#fff') + twinkle(t, 40, 190, 13, 0.5, '#fff'))
    return (moon + sleeper + zz + G.text(256, 500, 'Gute Nacht', 70, '#3E5BA9', stroke=INK))


A = {
    'wave_anim': (wave_anim, 16, 70, 'Claude winkt (animiert)'),
    'huepfen_anim': (huepfen_anim, 16, 70, 'Claude hüpft vor Freude (animiert)'),
    'tests_green_anim': (tests_green_anim, 20, 80, 'Claude: Tests grün (animiert)'),
    'laptop_anim': (laptop_anim, 18, 70, 'Claude tippt am Laptop (animiert)'),
    'inspect_anim': (inspect_anim, 16, 80, 'Claude: Ich prüf das (animiert)'),
    'weihnachten_anim': (weihnachten_anim, 14, 90, 'Claude: Frohe Weihnachten (animiert)'),
    'guten_rutsch_anim': (guten_rutsch_anim, 12, 90, 'Claude: Guten Rutsch! (animiert)'),
    'neujahr_anim': (neujahr_anim, 12, 80, 'Claude: Frohes neues Jahr! (animiert)'),
    'osterhase_anim': (osterhase_anim, 18, 70, 'Claude mit Hasenohren (animiert)'),
    'geburtstag_anim': (geburtstag_anim, 14, 90, 'Claude: Alles Gute! (animiert)'),
    'halloween_anim': (halloween_anim, 16, 80, 'Claude als Gespenst: Buh! (animiert)'),
    'context_full_anim': (context_full_anim, 14, 90, 'Claude: Kontext voll (animiert)'),
    'goodnight_anim': (goodnight_anim, 14, 90, 'Claude: Gute Nacht (animiert)'),
}

if __name__ == '__main__':
    main(A, G.svg, os.path.join(HERE, '..', '..', 'claude'), sys.argv[1:])
