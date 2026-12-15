#!/usr/bin/env python3
"""Generates the SVG sources of the `cats` sticker pack (own original character: a grey tabby cat, "Mauz").

Same family as the `claude` pack: thick dark outline, flat colours with one shade, round shapes.
Run:  python3 gen.py   -> writes <key>.svg next to this file (base.svg is the reference pose).
The white sticker border and the shadow are added when rendering (see ../render.py).
"""
import os

HERE = os.path.dirname(os.path.abspath(__file__))

FUR = '#A5AEBA'     # grey tabby
FURD = '#808A98'    # shade
FURL = '#C9D0D9'    # highlight
STRIPE = '#646E7C'  # tabby stripes
CR = '#F6EFE6'      # cream muzzle / belly
PINK = '#F4A6AE'    # inner ears, blush
NOSE = '#E9707F'
INK = '#2A211D'     # outline (same as claude)
MOUTH = '#7A2E22'
RED = '#E5484D'
SW = 11
FONT = "font-family=\"Avenir Next, Arial Rounded MT Bold, Arial, sans-serif\" font-weight=\"800\""

HEAD = 'M0,-88 C72,-88 122,-58 126,2 C130,62 78,92 0,92 C-78,92 -130,62 -126,2 C-122,-58 -72,-88 0,-88 Z'


def ln(d, col=INK, w=8, cap='round', extra=''):
    return f'<path d="{d}" fill="none" stroke="{col}" stroke-width="{w}" stroke-linecap="{cap}" stroke-linejoin="round"{extra}/>'


def thick(d, w=30, col=FUR, stripes=False):
    """A limb or tail: dark outline, fur fill, optional tabby rings."""
    s = ln(d, INK, w + 2 * SW) + ln(d, col, w)
    if stripes:
        s += ln(d, STRIPE, w, 'butt', ' stroke-dasharray="11 26" stroke-dashoffset="6"')
    return s


def paw(x, y, r=22, rot=0, beans=False):
    s = f'<ellipse cx="{x}" cy="{y}" rx="{r + 3}" ry="{r}" fill="{FUR}" stroke="{INK}" stroke-width="{SW}" transform="rotate({rot} {x} {y})"/>'
    if beans:
        s += f'<ellipse cx="{x}" cy="{y + 4}" rx="9" ry="7" fill="{PINK}"/>' + ''.join(
            f'<circle cx="{x + dx}" cy="{y - 9}" r="4.5" fill="{PINK}"/>' for dx in (-10, 0, 10))
    return s


def toes(x, y):
    return ln(f'M{x - 9},{y - 4} L{x - 9},{y + 10} M{x + 9},{y - 4} L{x + 9},{y + 10}', INK, 6)


# ------------------------------------------------------------------ head (drawn around 0,0)
def ear(side, mode='up'):
    rot = {'up': 0, 'flat': 34, 'back': 52}[mode] * side
    return (f'<g transform="rotate({rot} {-76 * side} -60)">'
            f'<path d="M{-114 * side},-22 L{-106 * side},-130 Q{-102 * side},-142 {-90 * side},-136 L{-22 * side},-84 Z" fill="{FUR}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
            f'<path d="M{-94 * side},-52 L{-94 * side},-112 L{-46 * side},-80 Z" fill="{PINK}"/></g>')


def eyes(kind='big', dx=0, dy=0):
    out = ''
    for i, x0 in enumerate((-46, 46)):
        x, y = x0 + dx, 4 + dy
        if kind == 'big':
            out += (f'<ellipse cx="{x}" cy="{y}" rx="21" ry="26" fill="{INK}"/>'
                    f'<circle cx="{x + 7}" cy="{y - 9}" r="8" fill="#fff"/><circle cx="{x - 7}" cy="{y + 11}" r="4" fill="#fff"/>')
        elif kind == 'huge':
            out += (f'<ellipse cx="{x}" cy="{y}" rx="31" ry="37" fill="{INK}"/>'
                    f'<circle cx="{x + 10}" cy="{y - 13}" r="12" fill="#fff"/><circle cx="{x - 11}" cy="{y + 15}" r="6" fill="#fff"/>')
        elif kind == 'happy':
            out += ln(f'M{x - 19},{y + 8} Q{x},{y - 18} {x + 19},{y + 8}', INK, 9)
        elif kind == 'closed':
            out += ln(f'M{x - 19},{y} Q{x},{y + 17} {x + 19},{y}', INK, 9)
        elif kind in ('half', 'smug', 'tired'):
            t = (-5 if i == 0 else 5) if kind == 'smug' else 0
            out += (f'<g transform="rotate({t} {x} {y})"><path d="M{x - 21},{y - 2} A21,24 0 0,0 {x + 21},{y - 2} Z" fill="{INK}"/>'
                    f'<circle cx="{x + 8 + (8 if kind == "smug" else 0)}" cy="{y + 8}" r="5" fill="#fff"/>'
                    + ln(f'M{x - 25},{y - 3} L{x + 25},{y - 3}', INK, 9) + '</g>')
            if kind == 'tired':
                out += ln(f'M{x - 14},{y + 34} Q{x},{y + 42} {x + 14},{y + 34}', FURD, 6)
        elif kind == 'angry':
            out += (f'<ellipse cx="{x}" cy="{y + 4}" rx="18" ry="20" fill="{INK}"/><circle cx="{x + 5}" cy="{y - 2}" r="5" fill="#fff"/>'
                    + ln(f'M{x - 26 if i == 0 else x + 26},{y - 30} L{x + 16 if i == 0 else x - 16},{y - 14}', INK, 10))
        else:
            raise ValueError(kind)
    return out


def mouth(kind='w'):
    nose = f'<path d="M-12,20 L12,20 Q13,23 0,34 Q-13,23 -12,20 Z" fill="{NOSE}" stroke="{INK}" stroke-width="5" stroke-linejoin="round"/>'
    muzzle = (f'<ellipse cx="-19" cy="42" rx="25" ry="18" fill="{CR}"/><ellipse cx="19" cy="42" rx="25" ry="18" fill="{CR}"/>')
    if kind == 'w':
        m = ln('M0,33 L0,42 M-19,42 Q-9,54 0,42 Q9,54 19,42', INK, 6)
    elif kind == 'blep':
        m = (f'<path d="M-8,44 L8,44 L8,56 Q8,64 0,64 Q-8,64 -8,56 Z" fill="{NOSE}" stroke="{INK}" stroke-width="5"/>'
             + ln('M0,33 L0,42 M-19,42 Q-9,54 0,42 Q9,54 19,42', INK, 6))
    elif kind == 'open':
        m = (f'<path d="M-18,42 Q0,36 18,42 Q16,74 0,74 Q-16,74 -18,42 Z" fill="{MOUTH}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>'
             f'<path d="M-10,64 Q0,56 10,64 Q6,72 0,72 Q-6,72 -10,64 Z" fill="#E8776B"/>')
    elif kind == 'hiss':
        m = (f'<path d="M-36,40 Q0,32 36,40 Q32,88 0,88 Q-32,88 -36,40 Z" fill="{MOUTH}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>'
             f'<path d="M-26,41 L-19,60 L-13,39 Z M26,41 L19,60 L13,39 Z" fill="#fff" stroke="{INK}" stroke-width="3" stroke-linejoin="round"/>'
             f'<path d="M-14,78 Q0,68 14,78 Q8,86 0,86 Q-8,86 -14,78 Z" fill="#E8776B"/>')
    elif kind == 'flat':
        m = ln('M0,33 L0,40 M-16,46 L16,46', INK, 6)
    elif kind == 'frown':
        m = ln('M0,33 L0,40 M-18,52 Q0,38 18,52', INK, 6)
    elif kind == 'smirk':
        m = ln('M0,33 L0,40 M-18,46 Q4,50 20,38', INK, 6)
    else:
        raise ValueError(kind)
    return muzzle + nose + m


def whiskers(op=1):
    return (f'<g opacity="{op}">' + ln('M-80,34 L-150,22 M-80,46 L-150,54 M80,34 L150,22 M80,46 L150,54', INK, 5) + '</g>')


def blush(op=0.8):
    return (f'<ellipse cx="-84" cy="32" rx="17" ry="10" fill="{PINK}" opacity="{op}"/>'
            f'<ellipse cx="84" cy="32" rx="17" ry="10" fill="{PINK}" opacity="{op}"/>')


def head(x, y, eye='big', mo='w', rot=0, s=1.0, ears='up', bl=0.8, edx=0, edy=0, extra='', back=False, cid='hc'):
    stripes = (ln('M-24,-86 L-17,-56 M0,-90 L0,-52 M24,-86 L17,-56', STRIPE, 10)
               + ln('M-128,-8 L-100,-4 M-128,14 L-104,16 M128,-8 L100,-4 M128,14 L104,16', STRIPE, 9))
    if back:
        stripes = (ln('M-30,-86 L-22,-40 M0,-90 L0,-30 M30,-86 L22,-40', STRIPE, 11)
                   + ln('M-128,-8 L-96,-2 M-128,18 L-100,20 M128,-8 L96,-2 M128,18 L100,20', STRIPE, 10))
    face = '' if back else whiskers() + blush(bl) + eyes(eye, edx, edy) + mouth(mo) + extra
    return (f'<g transform="translate({x},{y}) rotate({rot}) scale({s})">'
            + ear(1, ears) + ear(-1, ears)
            + f'<clipPath id="{cid}"><path d="{HEAD}"/></clipPath><path d="{HEAD}" fill="{FUR}"/>'
            + f'<g clip-path="url(#{cid})"><ellipse cx="0" cy="118" rx="150" ry="54" fill="{FURD}"/>'
              f'<ellipse cx="-58" cy="-56" rx="40" ry="20" fill="{FURL}" transform="rotate(-20 -58 -56)"/>{stripes}</g>'
            + f'<path d="{HEAD}" fill="none" stroke="{INK}" stroke-width="{SW}"/>' + face + '</g>')


# ------------------------------------------------------------------ bodies
SIT = 'M256,236 C328,236 364,300 364,360 C364,412 326,430 256,430 C186,430 148,412 148,360 C148,300 184,236 256,236 Z'


def body(d, cid, belly=None, stripes=''):
    s = (f'<clipPath id="{cid}"><path d="{d}"/></clipPath><path d="{d}" fill="{FUR}"/>'
         f'<g clip-path="url(#{cid})"><ellipse cx="256" cy="470" rx="200" ry="80" fill="{FURD}"/>{stripes}')
    if belly:
        s += f'<ellipse cx="{belly[0]}" cy="{belly[1]}" rx="{belly[2]}" ry="{belly[3]}" fill="{CR}"/>'
    return s + f'</g><path d="{d}" fill="none" stroke="{INK}" stroke-width="{SW}"/>'


SIT_STRIPES = ln('M140,318 Q170,322 184,306 M136,350 Q166,356 182,340 M372,318 Q342,322 328,306 M376,350 Q346,356 330,340', STRIPE, 11)
TAIL_SIT = 'M330,414 C410,428 446,370 428,326 C416,296 436,268 462,282'


def cat_sit(hd, front='', back='', tail=TAIL_SIT, paws=True, hx=256, hy=200):
    s = back + (thick(tail, 34, stripes=True) if tail else '') + body(SIT, 'bc', (256, 360, 56, 72), SIT_STRIPES)
    if paws:
        s += paw(218, 424, 24) + paw(294, 424, 24) + toes(218, 428) + toes(294, 428)
    return s + hd + front


def text(x, y, s, size, fill, stroke=INK, sw=10, anchor='middle', rot=0):
    tr = f' transform="rotate({rot} {x} {y})"' if rot else ''
    return (f'<text x="{x}" y="{y}" font-size="{size}" {FONT} text-anchor="{anchor}" fill="{fill}" stroke="{stroke}" '
            f'stroke-width="{sw}" stroke-linejoin="round" paint-order="stroke"{tr}>{s}</text>')


def sparkle(x, y, r, col='#F7C548'):
    k = r * 0.28
    d = (f'M{x},{y - r} Q{x + k},{y - k} {x + r},{y} Q{x + k},{y + k} {x},{y + r} '
         f'Q{x - k},{y + k} {x - r},{y} Q{x - k},{y - k} {x},{y - r} Z')
    return f'<path d="{d}" fill="{col}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>'


def heart(x, y, s=1.0, rot=0, col=RED):
    return (f'<g transform="translate({x},{y}) rotate({rot}) scale({s})">'
            '<path d="M0,40 C-26,22 -48,4 -48,-16 C-48,-32 -36,-42 -24,-42 C-12,-42 -4,-34 0,-24 C4,-34 12,-42 24,-42 C36,-42 48,-32 48,-16 C48,4 26,22 0,40 Z" '
            f'fill="{col}" stroke="{INK}" stroke-width="{SW * 0.8:.0f}" stroke-linejoin="round"/>'
            '<ellipse cx="-24" cy="-20" rx="9" ry="5" fill="#fff" opacity="0.7" transform="rotate(-40 -24 -20)"/></g>')


def svg(inner, vb='-40 -40 592 592'):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{vb}" width="512" height="512">{inner}</svg>\n'


S = {}
S['base'] = cat_sit(head(256, 200))

TAIL_L = 'M182,414 C102,428 66,370 84,326 C96,296 76,268 50,282'


def zzz(x, y):
    return text(x, y, 'Z', 70, '#fff', rot=-10) + text(x + 58, y - 52, 'z', 54, '#fff', rot=-10) + text(x + 100, y - 96, 'z', 40, '#fff', rot=-10)


def drop(x, y, s=1.0, col='#8FD3F4'):
    return (f'<path d="M{x},{y} Q{x - 16 * s},{y + 26 * s} {x},{y + 34 * s} Q{x + 16 * s},{y + 26 * s} {x},{y} Z" '
            f'fill="{col}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>')


# ---------------------------------------------------------------- poses
# schläft auf der Tastatur
keys = ''.join(f'<rect x="{30 + r * 10 + i * 40}" y="{364 + r * 27}" width="31" height="19" rx="5" fill="#D5DBE3"/>'
               for r in range(3) for i in range(11 - (r == 2) * 0))
kb = (f'<path d="M24,352 L488,352 L512,446 L0,446 Z" fill="#8E9AAB" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
      f'<clipPath id="kc"><path d="M24,352 L488,352 L512,446 L0,446 Z"/></clipPath><g clip-path="url(#kc)">{keys}</g>'
      f'<path d="M24,352 L488,352 L512,446 L0,446 Z" fill="none" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>')
LIE = 'M200,300 C260,258 404,258 444,298 C474,330 456,386 404,390 L210,390 C170,388 160,330 200,300 Z'
S['keyboard'] = (kb + body(LIE, 'bc', None, ln('M270,262 Q262,290 272,318 M318,258 Q310,290 320,320 M366,262 Q358,292 368,322 M410,276 Q404,300 412,326', STRIPE, 11))
                 + thick('M432,372 C474,384 484,424 462,452 C448,470 420,468 414,452', 32, stripes=True)
                 + head(176, 292, 'closed', 'w', rot=-12, s=0.94, bl=1.0)
                 + paw(132, 380, 22) + paw(204, 388, 22) + zzz(318, 206))

# schubst Tasse vom Tisch
mug = ('<g transform="translate(414,296) rotate(38)">'
       f'<path d="M36,-30 Q66,-30 64,0 Q62,26 34,26" fill="none" stroke="{INK}" stroke-width="{14 + 2 * SW}" stroke-linecap="round"/>'
       f'<path d="M36,-30 Q66,-30 64,0 Q62,26 34,26" fill="none" stroke="#fff" stroke-width="14" stroke-linecap="round"/>'
       f'<path d="M-42,-46 L42,-46 L36,40 Q34,52 22,52 L-22,52 Q-34,52 -36,40 Z" fill="#fff" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
       f'<path d="M-40,-20 L40,-20 L39,-4 L-39,-4 Z" fill="#5BB8E8"/>'
       f'<ellipse cx="0" cy="-46" rx="42" ry="9" fill="#6B3E26" stroke="{INK}" stroke-width="6"/></g>')
splash = drop(470, 196, 0.9, '#6B3E26') + drop(500, 250, 0.7, '#6B3E26') + drop(446, 150, 0.6, '#6B3E26')
motion = ln('M334,232 Q356,212 380,214 M330,270 Q350,256 368,258', INK, 7)
S['cup'] = (f'<rect x="-34" y="404" width="370" height="38" rx="10" fill="#C98B55" stroke="{INK}" stroke-width="{SW}"/>'
            + '<g transform="translate(-74,-22)">' + cat_sit(head(256, 200, 'smug', 'smirk', edx=8), tail=TAIL_L) + '</g>'
            + thick('M268,318 L338,300') + paw(346, 298, 22, -20) + motion + mug + splash)

# sitzt im Karton
box_back = f'<path d="M138,302 L162,246 L350,246 L374,302 Z" fill="#B07A4A" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
box_front = (f'<path d="M112,300 L46,262 L80,232 L150,300 Z" fill="#C9935C" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
             f'<path d="M400,300 L466,262 L432,232 L362,300 Z" fill="#C9935C" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
             f'<rect x="108" y="298" width="296" height="150" rx="10" fill="#D9A66B" stroke="{INK}" stroke-width="{SW}"/>'
             f'<rect x="234" y="303" width="44" height="64" fill="#EDCFA0"/>'
             f'<path d="M108,330 L404,330" stroke="#B9844E" stroke-width="6" opacity="0.5"/>'
             + ln('M150,396 L190,396 M150,416 L176,416', '#B07A4A', 8))
S['box'] = box_back + head(256, 210) + box_front + paw(200, 306, 23) + paw(312, 306, 23) + toes(200, 310) + toes(312, 310) + sparkle(452, 150, 22) + sparkle(64, 170, 16)

# "Nein."
S['nein'] = cat_sit(head(256, 200, 'half', 'flat', bl=0.5), tail=TAIL_L,
                    front=thick('M342,318 L398,252') + paw(402, 244, 27, beans=True)) + text(256, 506, 'Nein.', 100, '#fff')

# schnurrt mit Herz
vib = ln('M118,318 Q104,342 118,366 M96,306 Q78,342 96,378 M394,318 Q408,342 394,366 M416,306 Q434,342 416,378', INK, 7)
S['purr'] = (vib + cat_sit(head(256, 200, 'happy', 'w', bl=1.0), tail=None)
             + heart(408, 92, 1.1, 15) + heart(96, 112, 0.8, -15) + heart(462, 196, 0.6, 20) + heart(48, 220, 0.5, -10))

# beleidigt (turned away)
BACK_STRIPES = ln('M150,292 Q256,316 362,292 M146,332 Q256,358 366,332 M148,374 Q256,400 364,374', STRIPE, 11) + ln('M256,236 L256,300', STRIPE, 12)
anger = ('<g transform="translate(446,178) scale(1.7)">'
         + ln('M-22,-6 Q-6,-6 -6,-22 M6,-22 Q6,-6 22,-6 M22,6 Q6,6 6,22 M-6,22 Q-6,6 -22,6', RED, 8) + '</g>')
S['offended'] = (thick(TAIL_L, 34, stripes=True) + body(SIT, 'bc', None, BACK_STRIPES) + head(256, 200, back=True, ears='flat')
                 + anger + text(256, 506, 'Hmpf!', 96, '#fff'))

# jagt einen Bug
bug = ('<g transform="translate(46,128) rotate(-30) scale(1.25)">'
       + ''.join(ln(f'M{a},{b} L{c},{d}', INK, 7) for a, b, c, d in
                 [(-24, -20, -52, -34), (-26, 0, -56, -2), (-22, 20, -48, 38), (24, -20, 52, -34), (26, 0, 56, -2), (22, 20, 48, 38), (-10, -62, -24, -88), (10, -62, 24, -88)])
       + f'<ellipse cx="0" cy="0" rx="34" ry="44" fill="#6FBF5E" stroke="{INK}" stroke-width="8"/>'
       f'<path d="M0,-36 L0,42" stroke="{INK}" stroke-width="6"/>'
       f'<circle cx="-14" cy="-8" r="6" fill="{INK}"/><circle cx="14" cy="16" r="6" fill="{INK}"/><circle cx="-14" cy="24" r="5" fill="{INK}"/>'
       f'<circle cx="0" cy="-48" r="18" fill="#3F7F37" stroke="{INK}" stroke-width="8"/>'
       f'<circle cx="-7" cy="-52" r="4" fill="#fff"/><circle cx="7" cy="-52" r="4" fill="#fff"/></g>')
CROUCH = 'M170,330 C210,268 340,244 410,276 C452,296 452,372 410,392 L200,402 C160,402 148,368 170,330 Z'
S['bug'] = (thick('M420,300 C474,272 444,216 474,178 C492,152 476,118 452,116', 34, stripes=True)
            + ln('M492,92 Q506,108 500,128 M510,170 Q524,180 520,198', INK, 7)
            + body(CROUCH, 'bc', None, ln('M290,252 Q282,280 292,306 M338,250 Q330,280 340,308 M384,262 Q376,290 386,316', STRIPE, 11))
            + f'<ellipse cx="392" cy="374" rx="52" ry="42" fill="{FUR}" stroke="{INK}" stroke-width="{SW}"/>'
            + paw(410, 420, 22) + head(196, 292, 'huge', 'w', edx=-10, edy=-8) + paw(140, 418, 23) + paw(212, 424, 23)
            + bug + ln('M112,84 L136,100 M110,140 L136,140', INK, 7))

# faucht
import math
pts = []
for i in range(36):
    a = math.pi * 2 * i / 36
    r = 1.0 if i % 2 else 1.2
    pts.append(f'{256 + 128 * r * math.cos(a):.0f},{340 + 104 * r * math.sin(a):.0f}')
spikes = f'<polygon points="{" ".join(pts)}" fill="{FURD}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
S['hiss'] = (spikes + cat_sit(head(256, 196, 'angry', 'hiss', ears='flat', bl=0), tail='M330,414 C410,428 452,370 430,316 C418,286 436,250 460,250')
             .replace(f'stroke-width="{34 + 2 * SW}"', f'stroke-width="{58 + 2 * SW}"', 1).replace('stroke-width="34"', 'stroke-width="58"', 2)
             + ln('M96,180 L60,160 M92,214 L52,214 M416,180 L452,160', INK, 8) + text(256, 512, 'Fauch!', 92, RED))

# "Feed me" (empty bowl)
bowl = (f'<path d="M146,390 L366,390 Q360,456 322,460 L190,460 Q152,456 146,390 Z" fill="{RED}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
        f'<ellipse cx="256" cy="390" rx="110" ry="20" fill="#A8323A" stroke="{INK}" stroke-width="{SW}"/>'
        + ln('M186,424 L326,424', '#fff', 8, extra=' opacity="0.5"'))
S['feed'] = cat_sit(head(256, 196, 'huge', 'open', bl=1.0), paws=False, front=bowl) + text(256, 528, 'Feed me', 84, '#F7C548')

# Brotlaib-Position
LOAF = 'M256,258 C366,258 410,308 410,366 C410,418 362,434 256,434 C150,434 102,418 102,366 C102,308 146,258 256,258 Z'
S['loaf'] = (body(LOAF, 'bc', None, ln('M112,318 Q144,326 160,308 M104,354 Q138,362 156,344 M400,318 Q368,326 352,308 M408,354 Q374,362 356,344', STRIPE, 11))
             + paw(210, 430, 17) + paw(278, 432, 17)
             + thick('M398,392 C410,440 356,450 318,442', 30, stripes=True)
             + head(256, 236, 'half', 'w', bl=0.9) + sparkle(448, 150, 20) + sparkle(70, 190, 15))

# streckt sich
STRETCH = 'M152,316 A138,56 0 1,0 428,316 A138,56 0 1,0 152,316 Z'
S['stretch'] = (thick('M368,300 L360,420', 32, FURD) + thick('M404,286 L414,420', 32) + paw(360, 424, 21) + paw(418, 424, 21)
                + thick('M418,266 C452,220 428,160 460,112 C472,94 494,94 498,110', 32, stripes=True)
                + f'<g transform="rotate(-20 290 316)">' + body(STRETCH, 'bc', None, ln('M260,262 Q252,290 262,316 M310,262 Q302,290 312,318 M358,266 Q350,292 360,320', STRIPE, 11)) + '</g>'
                + thick('M196,364 L84,414') + thick('M186,372 L130,420', 30)
                + head(172, 318, 'closed', 'open', rot=8, s=0.88, bl=1.0)
                + paw(72, 418, 22) + paw(124, 424, 22) + ln('M30,330 Q14,370 30,410 M480,330 Q500,370 486,404', INK, 7))

# "Montag"
cloud = (f'<path d="M176,64 C140,64 140,20 176,18 C182,-16 232,-22 248,4 C266,-24 320,-16 320,18 C360,16 362,64 326,64 Z" '
         f'fill="#9AA3AD" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>')
S['montag'] = (cloud + drop(196, 80, 0.7) + drop(300, 76, 0.7)
               + cat_sit(head(256, 210, 'tired', 'frown', ears='flat', bl=0)) + text(256, 512, 'Montag', 92, '#5BB8E8'))

# "Hallo" (waving paw)
S['hallo'] = cat_sit(head(256, 200, 'big', 'open', bl=1.0), tail=TAIL_L,
                     front=thick('M342,318 L398,250') + paw(402, 242, 27, beans=True)
                     + ln('M446,196 Q470,218 468,250 M468,170 Q500,204 494,252', INK, 8)) + text(256, 508, 'Hallo!', 92, '#F7C548')

# Starren "…"
bubble = (f'<ellipse cx="438" cy="46" rx="74" ry="50" fill="#fff" stroke="{INK}" stroke-width="{SW}"/>'
          f'<circle cx="388" cy="118" r="13" fill="#fff" stroke="{INK}" stroke-width="8"/>'
          + ''.join(f'<circle cx="{x}" cy="48" r="10" fill="{INK}"/>' for x in (406, 438, 470)))
S['stare'] = cat_sit(head(256, 200, 'huge', 'w', bl=0.5)) + bubble

# sitzt auf dem Laptop
code = ''.join(ln(f'M{x},{y} L{x + w},{y}', c, 10) for x, y, w, c in
               ((96, 100, 60, '#F7C548'), (110, 128, 40, '#5BB8E8'), (110, 156, 56, '#7BC67B'), (96, 184, 30, '#E8789B'), (110, 212, 50, '#5BB8E8'),
                (360, 100, 50, '#7BC67B'), (374, 128, 46, '#F7C548'), (360, 156, 30, '#E8789B'), (374, 184, 50, '#5BB8E8'), (360, 212, 40, '#F7C548')))
screen = (f'<rect x="70" y="64" width="372" height="270" rx="18" fill="#6E7A8C" stroke="{INK}" stroke-width="{SW}"/>'
          f'<rect x="86" y="80" width="340" height="238" rx="8" fill="#2B3440"/>' + code)
base = f'<path d="M50,392 L462,392 L492,446 L20,446 Z" fill="#8E9AAB" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
S['laptop'] = (screen + base + '<g transform="translate(0,-16)">'
               + body(LOAF, 'bc', None, ln('M112,318 Q144,326 160,308 M104,354 Q138,362 156,344 M400,318 Q368,326 352,308 M408,354 Q374,362 356,344', STRIPE, 11))
               + thick('M398,392 C410,440 356,450 318,442', 30, stripes=True)
               + head(256, 236, 'smug', 'smirk', edx=6) + '</g>')

# "Feierabend" (yarn)
yarn = (ln('M300,392 C380,420 372,456 430,446 C478,438 474,392 446,394', '#E8789B', 7)
        + f'<circle cx="256" cy="372" r="62" fill="#E8789B" stroke="{INK}" stroke-width="{SW}"/>'
        + ln('M206,340 Q250,360 296,322 M198,374 Q256,396 312,346 M214,412 Q262,414 316,382 M240,318 Q216,370 236,428', '#B9476E', 7))
S['feierabend'] = (cat_sit(head(256, 196, 'happy', 'open', bl=1.0), tail=TAIL_L, paws=False,
                           front=yarn + paw(202, 330, 23, -30) + paw(310, 330, 23, 30) + paw(222, 432, 22) + paw(296, 432, 22))
                   + text(256, 510, 'Feierabend', 78, '#E8789B'))


# ---------------------------------------------------------------- seasonal: Weihnachten, Silvester, Ostern, Geburtstag, Halloween
# (same props as in the claude pack)

SANTA = '#D93A3A'
GOLD = '#F7C548'
PINE = '#3FA34D'
PUMPKIN, PUMPKIND = '#F28C28', '#D0701A'


def star5(x, y, r, col=GOLD, sw=7):
    pts = ' '.join(f'{x + (r if i % 2 == 0 else r * 0.45) * math.sin(i * math.pi / 5):.1f},'
                   f'{y - (r if i % 2 == 0 else r * 0.45) * math.cos(i * math.pi / 5):.1f}' for i in range(10))
    return f'<polygon points="{pts}" fill="{col}" stroke="{INK}" stroke-width="{sw}" stroke-linejoin="round"/>'


def snowflake(x, y, r):
    d = ''
    for i in range(6):
        a = math.pi / 3 * i + math.pi / 6
        c, s = math.cos(a), math.sin(a)
        d += f'M{x},{y} L{x + r * c:.1f},{y + r * s:.1f} '
        px, py = x + r * 0.58 * c, y + r * 0.58 * s
        for b in (a + 0.8, a - 0.8):
            d += f'M{px:.1f},{py:.1f} L{px + r * 0.32 * math.cos(b):.1f},{py + r * 0.32 * math.sin(b):.1f} '
    return (f'<path d="{d}" fill="none" stroke="{INK}" stroke-width="14" stroke-linecap="round"/>'
            f'<path d="{d}" fill="none" stroke="#fff" stroke-width="5" stroke-linecap="round"/>')


def gift(x, y, w, h, col=PINE, rib=GOLD):
    cx = x + w / 2
    return (f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="10" fill="{col}" stroke="{INK}" stroke-width="{SW}"/>'
            f'<rect x="{cx - 12}" y="{y}" width="24" height="{h}" fill="{rib}" stroke="{INK}" stroke-width="6"/>'
            f'<rect x="{x - 10}" y="{y - 8}" width="{w + 20}" height="36" rx="8" fill="{col}" stroke="{INK}" stroke-width="{SW}"/>'
            f'<rect x="{cx - 12}" y="{y - 8}" width="24" height="36" fill="{rib}" stroke="{INK}" stroke-width="6"/>'
            f'<path d="M{cx},{y - 10} C{cx - 46},{y - 64} {cx - 72},{y - 10} {cx},{y - 10} Z M{cx},{y - 10} C{cx + 46},{y - 64} {cx + 72},{y - 10} {cx},{y - 10} Z" '
            f'fill="{rib}" stroke="{INK}" stroke-width="7" stroke-linejoin="round"/>'
            f'<circle cx="{cx}" cy="{y - 10}" r="11" fill="{rib}" stroke="{INK}" stroke-width="6"/>')


def bauble(x, y, r, col):
    hx, hy = x - r * 0.38, y - r * 0.38
    return (f'<rect x="{x - r * 0.35:.1f}" y="{y - r - 8:.1f}" width="{r * 0.7:.1f}" height="12" rx="3" fill="#C8B26A" stroke="{INK}" stroke-width="5"/>'
            f'<circle cx="{x}" cy="{y}" r="{r}" fill="{col}" stroke="{INK}" stroke-width="7"/>'
            f'<ellipse cx="{hx:.1f}" cy="{hy:.1f}" rx="{r * 0.3:.1f}" ry="{r * 0.18:.1f}" fill="#fff" opacity="0.75" transform="rotate(-40 {hx:.1f} {hy:.1f})"/>')


TREE = ('M0,150 L140,370 Q0,400 -140,370 Z', 'M0,70 L108,250 Q0,276 -108,250 Z', 'M0,0 L78,140 Q0,160 -78,140 Z')


def tree(x, y, s=1.0, balls=(), star=True):
    w = SW / s
    out = (f'<g transform="translate({x},{y}) scale({s})">'
           f'<rect x="-24" y="360" width="48" height="60" rx="6" fill="#8C5E34" stroke="{INK}" stroke-width="{w:.1f}"/>')
    out += ''.join(f'<path d="{d}" fill="{PINE}" stroke="{INK}" stroke-width="{w:.1f}" stroke-linejoin="round"/>' for d in TREE)
    out += ''.join(bauble(bx, by, 14, c) for bx, by, c in balls)
    return out + (star5(0, -6, 36) if star else '') + '</g>'


def firework(x, y, r, col, n=12):
    d = ''.join(f'M{x + r * 0.4 * math.cos(2 * math.pi * i / n):.1f},{y + r * 0.4 * math.sin(2 * math.pi * i / n):.1f} '
                f'L{x + r * math.cos(2 * math.pi * i / n):.1f},{y + r * math.sin(2 * math.pi * i / n):.1f} ' for i in range(n))
    w = max(5, r * 0.12)
    dots = ''.join(f'<circle cx="{x + r * 1.17 * math.cos(2 * math.pi * (i + .5) / n):.1f}" cy="{y + r * 1.17 * math.sin(2 * math.pi * (i + .5) / n):.1f}" '
                   f'r="{w * 0.8:.1f}" fill="{col}" stroke="{INK}" stroke-width="4"/>' for i in range(0, n, 2))
    return (f'<path d="{d}" fill="none" stroke="{INK}" stroke-width="{w + 10:.1f}" stroke-linecap="round"/>'
            f'<path d="{d}" fill="none" stroke="{col}" stroke-width="{w:.1f}" stroke-linecap="round"/>' + dots)


def sparkler(x0, y0, x1, y1, r=50):
    rays = ''.join(f'M{x1 + 10 * math.cos(2 * math.pi * i / 16):.1f},{y1 + 10 * math.sin(2 * math.pi * i / 16):.1f} '
                   f'L{x1 + (r if i % 2 == 0 else r * 0.62) * math.cos(2 * math.pi * i / 16):.1f},'
                   f'{y1 + (r if i % 2 == 0 else r * 0.62) * math.sin(2 * math.pi * i / 16):.1f} ' for i in range(16))
    return (f'<path d="M{x0},{y0} L{x1},{y1}" stroke="{INK}" stroke-width="16" stroke-linecap="round"/>'
            f'<path d="M{x0},{y0} L{x1},{y1}" stroke="#9AA3AD" stroke-width="6" stroke-linecap="round"/>'
            f'<path d="{rays}" stroke="{INK}" stroke-width="13" stroke-linecap="round"/>'
            f'<path d="{rays}" stroke="{GOLD}" stroke-width="6" stroke-linecap="round"/>'
            + sparkle(x1, y1, r * 0.45, '#fff')
            + ''.join(f'<circle cx="{x1 + r * 1.25 * math.cos(a):.1f}" cy="{y1 + r * 1.25 * math.sin(a):.1f}" r="5" fill="{GOLD}" stroke="{INK}" stroke-width="3"/>'
                      for a in (0.4, 1.9, 3.3, 4.6, 5.6)))


EGG = 'M0,-60 C34,-60 50,-12 50,16 C50,46 28,62 0,62 C-28,62 -50,46 -50,16 C-50,-12 -34,-60 0,-60 Z'


def egg(x, y, s=1.0, base='#8FD3F4', band=GOLD, dots='#E8789B', rot=0, cid='ec'):
    return (f'<g transform="translate({x},{y}) rotate({rot}) scale({s})">'
            f'<clipPath id="{cid}"><path d="{EGG}"/></clipPath><path d="{EGG}" fill="{base}"/>'
            f'<g clip-path="url(#{cid})">'
            f'<path d="M-60,0 L-40,-14 L-20,0 L0,-14 L20,0 L40,-14 L60,0 L60,14 L40,0 L20,14 L0,0 L-20,14 L-40,0 L-60,14 Z" fill="{band}"/>'
            f'<path d="M-60,36 L60,36" stroke="{dots}" stroke-width="9"/>'
            + ''.join(f'<circle cx="{a}" cy="{b}" r="6" fill="{dots}"/>' for a, b in ((-18, -30), (14, -40), (24, -22), (-4, -46)))
            + f'<ellipse cx="-26" cy="-8" rx="7" ry="16" fill="#fff" opacity="0.6" transform="rotate(20 -26 -8)"/></g>'
            f'<path d="{EGG}" fill="none" stroke="{INK}" stroke-width="{SW / s:.1f}"/></g>')


def cake(x, y, w, h, candles, ch=36, col='#F4A6AE'):
    cx, n = x + w / 2, 6
    seg = w / n
    out = f'<ellipse cx="{cx}" cy="{y + h}" rx="{w / 2 + 34}" ry="20" fill="#fff" stroke="{INK}" stroke-width="{SW}"/>'
    for i, c in enumerate(candles):
        t = y - ch
        out += (f'<rect x="{c - 10}" y="{t}" width="20" height="{ch + 10}" rx="5" fill="{("#8FD3F4", "#B48BE0", "#7BC67B")[i % 3]}" stroke="{INK}" stroke-width="6"/>'
                f'<path d="M{c - 10},{t + 14} L{c + 10},{t + 6} M{c - 10},{t + 30} L{c + 10},{t + 22}" stroke="#fff" stroke-width="5"/>'
                f'<path d="M{c},{t} L{c},{t - 8}" stroke="{INK}" stroke-width="4"/>'
                f'<path d="M{c},{t - 48} Q{c + 18},{t - 22} {c},{t - 8} Q{c - 18},{t - 22} {c},{t - 48} Z" fill="{GOLD}" stroke="{INK}" stroke-width="5" stroke-linejoin="round"/>'
                f'<path d="M{c},{t - 30} Q{c + 7},{t - 18} {c},{t - 12} Q{c - 7},{t - 18} {c},{t - 30} Z" fill="{PUMPKIN}"/>')
    out += f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="16" fill="{col}" stroke="{INK}" stroke-width="{SW}"/>'
    d = f'M{x},{y + 16} Q{x},{y} {x + 16},{y} L{x + w - 16},{y} Q{x + w},{y} {x + w},{y + 16} '
    for i in range(n):
        x1 = x + w - i * seg
        d += f'Q{x1 - seg / 2:.1f},{y + 16 + (68 if i % 2 == 0 else 40)} {x1 - seg:.1f},{y + 16} '
    out += f'<path d="{d}Z" fill="#FFF6E8" stroke="{INK}" stroke-width="7" stroke-linejoin="round"/>'
    out += ''.join(f'<rect x="{x + w * fx - 4:.1f}" y="{y + h * 0.72 - 9:.1f}" width="8" height="18" rx="4" fill="{c}" '
                   f'transform="rotate({r} {x + w * fx:.1f} {y + h * 0.72:.1f})"/>'
                   for fx, c, r in ((0.12, GOLD, 30), (0.3, '#5BB8E8', -40), (0.5, '#fff', 60), (0.68, GOLD, -20), (0.86, '#5BB8E8', 45)))
    return out


def pumpkin(x, y, s=1.0, face=True):
    w = SW / s
    out = (f'<g transform="translate({x},{y}) scale({s})">'
           f'<path d="M-8,-80 Q-6,-118 22,-132 L36,-114 Q14,-106 14,-78 Z" fill="#6B8E23" stroke="{INK}" stroke-width="{w * 0.8:.1f}" stroke-linejoin="round"/>'
           f'<ellipse cx="-62" cy="0" rx="72" ry="86" fill="{PUMPKIND}" stroke="{INK}" stroke-width="{w:.1f}"/>'
           f'<ellipse cx="62" cy="0" rx="72" ry="86" fill="{PUMPKIND}" stroke="{INK}" stroke-width="{w:.1f}"/>'
           f'<ellipse cx="0" cy="0" rx="74" ry="92" fill="{PUMPKIN}" stroke="{INK}" stroke-width="{w:.1f}"/>')
    if face:
        out += (f'<path d="M-66,-22 L-30,-48 L-22,-6 Z M66,-22 L30,-48 L22,-6 Z" fill="{INK}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>'
                f'<path d="M-74,18 L-48,30 L-32,16 L-16,34 L0,20 L16,34 L32,16 L48,30 L74,18 Q54,76 0,76 Q-54,76 -74,18 Z" fill="{INK}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>')
    return out + '</g>'


def bat(x, y, s=1.0):
    return (f'<g transform="translate({x},{y}) scale({s})">'
            f'<path d="M0,-14 L-8,-26 L-12,-10 Q-30,-30 -70,-22 Q-56,-8 -58,10 Q-44,0 -32,14 Q-22,2 -12,14 Q-6,6 0,10 Q6,6 12,14 Q22,2 32,14 Q44,0 58,10 '
            f'Q56,-8 70,-22 Q30,-30 12,-10 L8,-26 Z" fill="#4A3F5C" stroke="{INK}" stroke-width="{6 / s:.1f}" stroke-linejoin="round"/>'
            f'<circle cx="-5" cy="-6" r="3.5" fill="#fff"/><circle cx="5" cy="-6" r="3.5" fill="#fff"/></g>')


# hats, drawn in head coordinates (see head(): 0,0 is the head centre)
CAT_SANTA = (f'<path d="M-86,-62 Q-72,-170 8,-186 Q96,-198 142,-132 Q162,-98 158,-54 Q138,-104 110,-108 Q86,-110 80,-62 Z" '
             f'fill="{SANTA}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
             f'<path d="M-94,-56 Q0,-110 94,-56" fill="none" stroke="{INK}" stroke-width="{30 + 2 * SW}" stroke-linecap="round"/>'
             f'<path d="M-94,-56 Q0,-110 94,-56" fill="none" stroke="#fff" stroke-width="30" stroke-linecap="round"/>'
             f'<circle cx="160" cy="-48" r="25" fill="#fff" stroke="{INK}" stroke-width="{SW}"/>')
CAT_PHAT = ('<g transform="rotate(12 0 -80)">'
            f'<path d="M-50,-76 L6,-214 L54,-80 Z" fill="#5BB8E8" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
            f'<path d="M-18,-146 L28,-149 M-34,-110 L42,-113" stroke="{GOLD}" stroke-width="13"/>'
            f'<circle cx="6" cy="-218" r="16" fill="{GOLD}" stroke="{INK}" stroke-width="7"/></g>')


def on_head(x, y, hat, s=1.0, rot=0):
    return f'<g transform="translate({x},{y}) rotate({rot}) scale({s})">{hat}</g>'


def falling(x, y, r, col):
    return bauble(x, y, r, col) + ln(f'M{x - 12},{y - r - 52} L{x - 12},{y - r - 26} M{x + 12},{y - r - 60} L{x + 12},{y - r - 30}', INK, 6)


import random
random.seed(5)
CONF = ''
for i, (x, y) in enumerate([(60, 80), (130, 30), (380, 30), (450, 70), (480, 160), (36, 190), (490, 260), (30, 300), (200, 20), (330, 0)]):
    c = ['#F7C548', '#5BB8E8', RED, '#7BC67B', '#B48BE0'][i % 5]
    CONF += (f'<circle cx="{x}" cy="{y}" r="11" fill="{c}" stroke="{INK}" stroke-width="5"/>' if i % 3 == 0 else
             f'<rect x="{x - 8}" y="{y - 16}" width="16" height="32" rx="4" fill="{c}" stroke="{INK}" stroke-width="5" transform="rotate({random.randint(-60, 60)} {x} {y})"/>')

# Frohe Weihnachten: Santa hat, gift
S['weihnachten'] = (snowflake(56, 92, 32) + snowflake(476, 92, 26) + snowflake(36, 300, 22) + snowflake(486, 330, 22)
                    + cat_sit(head(256, 200, 'happy', 'open', bl=1.0),
                              front=on_head(256, 200, CAT_SANTA) + gift(190, 326, 132, 90, SANTA) + paw(194, 334, 22, -20) + paw(318, 334, 22, 20))
                    + text(256, 510, 'Frohe Weihnachten', 56, SANTA))

# klettert in den Weihnachtsbaum, Kugeln fallen
S['weihnachtsbaum'] = (thick('M296,318 C370,330 404,380 384,446', 32, stripes=True)
                       + '<g transform="rotate(-5 226 444)">'
                       + tree(226, 26, 1.0, ((-80, 340, '#5BB8E8'), (70, 350, GOLD), (-50, 230, '#B48BE0'), (-20, 110, RED)))
                       + '</g>'
                       + head(318, 200, 'huge', 'open', rot=12, s=0.72, bl=1.0)
                       + paw(236, 262, 21, -20) + paw(398, 286, 21, 20) + paw(292, 352, 20, 10)
                       + falling(72, 330, 20, RED) + falling(452, 236, 18, '#7BC67B') + falling(118, 452, 17, GOLD) + falling(470, 430, 16, '#E8789B')
                       + text(450, 130, '!', 80, '#F7C548', rot=14))

# Guten Rutsch: fireworks, party hat
S['guten_rutsch'] = (firework(66, 72, 56, GOLD) + firework(452, 62, 58, '#E8789B') + firework(36, 196, 30, '#5BB8E8') + firework(484, 336, 28, '#7BC67B')
                     + cat_sit(head(256, 200, 'happy', 'open', bl=1.0), tail=TAIL_L,
                               front=on_head(256, 200, CAT_PHAT) + thick('M342,318 L398,250') + paw(402, 242, 27, beans=True))
                     + text(256, 510, 'Guten Rutsch!', 66, GOLD))

# Frohes neues Jahr: sparkler, 2027
S['neujahr'] = (sparkler(404, 236, 454, 118, 54)
                + cat_sit(head(256, 200, 'happy', 'open', bl=1.0), tail=TAIL_L,
                          front=thick('M342,318 L398,250') + paw(402, 242, 27, beans=True))
                + text(98, 40, '2027', 72, GOLD, rot=-10) + sparkle(470, 300, 18) + sparkle(30, 150, 16, '#fff')
                + text(256, 510, 'Frohes neues Jahr!', 54, '#5BB8E8'))

# Frohe Ostern: painted egg
S['ostern'] = (cat_sit(head(256, 200, 'happy', 'open', bl=1.0),
                       front=egg(256, 362, 1.3, '#8FD3F4', GOLD, '#E8789B', 0, 'e1') + paw(190, 358, 22, -20) + paw(322, 358, 22, 20))
               + egg(70, 412, 0.6, '#B48BE0', GOLD, '#fff', -16, 'e2') + sparkle(64, 140, 18) + sparkle(456, 110, 22, '#FF8FA3')
               + text(256, 514, 'Frohe Ostern', 72, '#7BC67B'))

# versteckt sich im Osterkorb
grass = ''.join(f'{x},{300 if i % 2 else 266}' + ' ' for i, x in enumerate(range(104, 416, 13)))
S['osterkorb'] = (ln('M118,312 C108,30 404,30 394,312', INK, 40) + ln('M118,312 C108,30 404,30 394,312', '#C98B55', 22)
                  + f'<path d="M100,300 Q256,262 412,300 L400,320 L112,320 Z" fill="#8C5E34" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
                  + head(256, 214, 'huge', 'w', bl=1.0)
                  + f'<polygon points="104,312 {grass}412,312" fill="#7BC67B" stroke="{INK}" stroke-width="7" stroke-linejoin="round"/>'
                  + egg(166, 276, 0.8, '#E8789B', GOLD, '#fff', -16, 'e1') + egg(256, 288, 0.82, '#5BB8E8', '#fff', GOLD, 0, 'e2')
                  + egg(348, 276, 0.8, '#B48BE0', '#7BC67B', GOLD, 14, 'e3')
                  + f'<clipPath id="kb"><path d="M98,306 L414,306 L386,446 Q256,462 126,446 Z"/></clipPath>'
                  f'<path d="M98,306 L414,306 L386,446 Q256,462 126,446 Z" fill="#D9A66B"/>'
                  f'<g clip-path="url(#kb)">' + ln('M90,350 L420,350 M90,392 L420,392 M90,432 L420,432', '#B07A4A', 8)
                  + ''.join(ln(f'M{x},{y} L{x},{y + 30}', '#B07A4A', 8) for r_, y in enumerate((356, 398)) for x in range(130 + r_ * 28, 400, 56)) + '</g>'
                  f'<path d="M98,306 L414,306 L386,446 Q256,462 126,446 Z" fill="none" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
                  + ln('M92,308 L420,308', INK, 40) + ln('M92,308 L420,308', '#C98B55', 20)
                  + sparkle(460, 160, 22) + sparkle(56, 190, 16, '#FF8FA3'))

# Alles Gute: cake with candles
S['geburtstag'] = (CONF + cat_sit(head(256, 190, 'happy', 'w', bl=1.0), paws=False,
                                  front=on_head(256, 190, CAT_PHAT) + cake(136, 336, 240, 94, (196, 256, 316))
                                  + paw(150, 346, 22, -20) + paw(362, 346, 22, 20))
                   + text(256, 512, 'Alles Gute!', 76, '#E8789B'))

# Buh!: arched back like a black cat, pumpkin
P = ((166, 306), (174, 150), (342, 150), (352, 306))


def bez(t):
    u = 1 - t
    x = u ** 3 * P[0][0] + 3 * u * u * t * P[1][0] + 3 * u * t * t * P[2][0] + t ** 3 * P[3][0]
    y = u ** 3 * P[0][1] + 3 * u * u * t * P[1][1] + 3 * u * t * t * P[2][1] + t ** 3 * P[3][1]
    dx = 3 * u * u * (P[1][0] - P[0][0]) + 6 * u * t * (P[2][0] - P[1][0]) + 3 * t * t * (P[3][0] - P[2][0])
    dy = 3 * u * u * (P[1][1] - P[0][1]) + 6 * u * t * (P[2][1] - P[1][1]) + 3 * t * t * (P[3][1] - P[2][1])
    n = math.hypot(dx, dy)
    return x, y, dy / n, -dx / n


spk = []
for i in range(27):
    x, y, nx, ny = bez(0.08 + 0.84 * i / 26)
    r = 52 if i % 2 == 0 else 78
    spk.append(f'{x + nx * r:.0f},{y + ny * r:.0f}')
ARCH = 'M{},{} C{},{} {},{} {},{}'.format(*P[0], *P[1], *P[2], *P[3])
moon = (f'<path d="M90,20 A62,62 0 1,0 144,120 A48,48 0 1,1 90,20 Z" fill="#F7C548" stroke="{INK}" stroke-width="8" stroke-linejoin="round"/>')
S['halloween'] = (moon + bat(290, 54, 1.1) + bat(470, 40, 0.8)
                  + thick('M346,296 C396,276 416,210 400,140 C394,110 414,86 436,92', 48, stripes=True)
                  + ''.join(thick(f'M{x0},300 L{x1},426', 30, FURD if k % 2 else FUR) for k, (x0, x1) in enumerate(((184, 176), (216, 214), (318, 322), (346, 356))))
                  + paw(176, 428, 17) + paw(214, 430, 17) + paw(322, 430, 17) + paw(356, 428, 17)
                  + f'<polygon points="{P[0][0]},{P[0][1]} {" ".join(spk)} {P[3][0]},{P[3][1]}" fill="{FURD}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
                  + thick(ARCH, 104)
                  + ''.join(ln(f'M{x + nx * 46:.0f},{y + ny * 46:.0f} L{x + nx * 14:.0f},{y + ny * 14:.0f}', STRIPE, 12)
                            for x, y, nx, ny in (bez(t) for t in (0.3, 0.42, 0.54, 0.66, 0.78)))
                  + head(156, 262, 'angry', 'hiss', ears='flat', s=0.78, bl=0)
                  + pumpkin(442, 400, 0.5)
                  + text(256, 524, 'Buh!', 100, PUMPKIN))


if __name__ == '__main__':
    for k, v in S.items():
        with open(os.path.join(HERE, f'{k}.svg'), 'w') as f:
            f.write(svg(v))
    print(' '.join(S))
