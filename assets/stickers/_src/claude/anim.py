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


A = {
    'wave_anim': (wave_anim, 16, 70, 'Claude winkt (animiert)'),
    'huepfen_anim': (huepfen_anim, 16, 70, 'Claude hüpft vor Freude (animiert)'),
    'tests_green_anim': (tests_green_anim, 20, 80, 'Claude: Tests grün (animiert)'),
    'laptop_anim': (laptop_anim, 18, 70, 'Claude tippt am Laptop (animiert)'),
    'inspect_anim': (inspect_anim, 16, 80, 'Claude: Ich prüf das (animiert)'),
}

if __name__ == '__main__':
    main(A, G.svg, os.path.join(HERE, '..', '..', 'claude'), sys.argv[1:])
