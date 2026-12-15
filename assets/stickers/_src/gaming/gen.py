#!/usr/bin/env python3
"""Generates the SVG sources of the `gaming` sticker pack (own original character: a golden retriever, "Hound",
inspired by the Houndsridge Studios logo).

Same family as the `cats` and `claude` packs: thick dark outline, flat colours with one shade, round shapes.
Run:  python3 gen.py   -> writes <key>.svg next to this file (base.svg is the reference pose).
The white sticker border and the shadow are added when rendering (see ../render.py).
"""
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))

FUR = '#D9A441'     # golden
FURD = '#B07A2A'    # shade
FURL = '#F0CF86'    # light (chest fluff)
EAR = '#C08530'     # floppy ears
CR = '#FBEAC2'      # muzzle
PAD = '#6B4532'     # paw pads
BLUSH = '#EE8E72'
INK = '#2A211D'     # outline (same as cats / claude)
MOUTH = '#7A2E22'
TONGUE = '#F08A8A'
RED = '#E5484D'
GOLD = '#F7C548'
BLUE = '#5BB8E8'
GREEN = '#6FBF5E'
PINK = '#E8789B'
PURPLE = '#7E5BD6'
PURPLED = '#5A3CA6'
PURPLEL = '#A98EF0'
STEEL = '#B9C3CF'
STEELD = '#8592A3'
WOOD = '#B9783F'
WOODD = '#8A5428'
PADGREY = '#4A4F5C'
SW = 11
FONT = "font-family=\"Avenir Next, Arial Rounded MT Bold, Arial, sans-serif\" font-weight=\"800\""

HEAD = 'M0,-84 C66,-84 110,-50 110,6 C110,60 66,88 0,88 C-66,88 -110,60 -110,6 C-110,-50 -66,-84 0,-84 Z'
MUZZLE = 'M0,12 C34,12 52,30 52,50 C52,72 30,82 0,82 C-30,82 -52,72 -52,50 C-52,30 -34,12 0,12 Z'


def ln(d, col=INK, w=8, cap='round', extra=''):
    return f'<path d="{d}" fill="none" stroke="{col}" stroke-width="{w}" stroke-linecap="{cap}" stroke-linejoin="round"{extra}/>'


def shape(d, fill, w=SW, extra=''):
    return f'<path d="{d}" fill="{fill}" stroke="{INK}" stroke-width="{w}" stroke-linejoin="round"{extra}/>'


def thick(d, w=34, col=FUR):
    """A limb or tail: dark outline, fur fill."""
    return ln(d, INK, w + 2 * SW) + ln(d, col, w)


def tail(d, w=36):
    """Feathery retriever tail: fur stroke with a light fringe and a few hair flicks."""
    return thick(d, w) + ln(d, FURL, w * 0.34, extra=' opacity="0.9"')


def paw(x, y, r=22, rot=0, beans=False, col=FUR):
    s = f'<ellipse cx="{x}" cy="{y}" rx="{r + 4}" ry="{r}" fill="{col}" stroke="{INK}" stroke-width="{SW}" transform="rotate({rot} {x} {y})"/>'
    if beans:
        s += (f'<g transform="rotate({rot} {x} {y})"><ellipse cx="{x}" cy="{y + 5}" rx="10" ry="8" fill="{PAD}"/>'
              + ''.join(f'<circle cx="{x + dx}" cy="{y - 9}" r="5" fill="{PAD}"/>' for dx in (-11, 0, 11)) + '</g>')
    return s


def toes(x, y):
    return ln(f'M{x - 9},{y - 4} L{x - 9},{y + 9} M{x + 9},{y - 4} L{x + 9},{y + 9}', INK, 6)


# ------------------------------------------------------------------ head (drawn around 0,0)
def ear(side, mode='down'):
    ang = {'down': 0, 'up': 24, 'back': -16, 'flat': 70}[mode]
    rot = side * ang
    d = ('M{a},-78 C{b},-90 {c},-60 {d},-8 C{e},40 {f},74 {g},76 C{h},78 {i},52 {j},22 C{k},-8 {l},-44 {a},-78 Z'
         .format(a=-50 * side, b=-96 * side, c=-136 * side, d=-140 * side, e=-144 * side, f=-130 * side, g=-106 * side,
                 h=-86 * side, i=-80 * side, j=-84 * side, k=-86 * side, l=-76 * side))
    return (f'<g transform="rotate({rot} {-74 * side} -70)">' + shape(d, EAR)
            + ln(f'M{-108 * side},-30 Q{-118 * side},16 {-110 * side},52', FURD, 7) + '</g>')


def eyes(kind='big', dx=0, dy=0):
    out = ''
    for i, x0 in enumerate((-46, 46)):
        x, y = x0 + dx, -10 + dy
        k = kind
        if kind == 'wink':
            k = 'big' if i == 0 else 'closed'
        if k == 'big':
            out += (f'<ellipse cx="{x}" cy="{y}" rx="21" ry="26" fill="{INK}"/>'
                    f'<circle cx="{x + 7}" cy="{y - 9}" r="8" fill="#fff"/><circle cx="{x - 7}" cy="{y + 11}" r="4" fill="#fff"/>')
        elif k in ('huge', 'puppy'):
            out += (f'<ellipse cx="{x}" cy="{y}" rx="30" ry="35" fill="{INK}"/>'
                    f'<circle cx="{x + 10}" cy="{y - 12}" r="12" fill="#fff"/><circle cx="{x - 11}" cy="{y + 14}" r="6" fill="#fff"/>')
            if k == 'puppy':
                out += (f'<circle cx="{x - 10}" cy="{y - 14}" r="5" fill="#fff"/>'
                        + ln(f'M{x - 22 if i == 0 else x + 22},{y - 40} L{x + 14 if i == 0 else x - 14},{y - 54}', INK, 9))
        elif k == 'happy':
            out += ln(f'M{x - 19},{y + 8} Q{x},{y - 18} {x + 19},{y + 8}', INK, 9)
        elif k == 'closed':
            out += ln(f'M{x - 19},{y} Q{x},{y + 17} {x + 19},{y}', INK, 9)
        elif k in ('half', 'smug', 'tired'):
            t = (-6 if i == 0 else 6) if k == 'smug' else 0
            out += (f'<g transform="rotate({t} {x} {y})"><path d="M{x - 21},{y - 2} A21,24 0 0,0 {x + 21},{y - 2} Z" fill="{INK}"/>'
                    f'<circle cx="{x + 8 + (6 if k == "smug" else 0)}" cy="{y + 8}" r="5" fill="#fff"/>'
                    + ln(f'M{x - 25},{y - 3} L{x + 25},{y - 3}', INK, 9) + '</g>')
            if k == 'tired':
                out += ln(f'M{x - 14},{y + 32} Q{x},{y + 40} {x + 14},{y + 32}', FURD, 6)
        elif k == 'angry':
            out += (f'<ellipse cx="{x}" cy="{y + 4}" rx="18" ry="20" fill="{INK}"/><circle cx="{x + 5}" cy="{y - 2}" r="5" fill="#fff"/>'
                    + ln(f'M{x - 26 if i == 0 else x + 26},{y - 30} L{x + 16 if i == 0 else x - 16},{y - 14}', INK, 10))
        elif k == 'x':
            out += ln(f'M{x - 15},{y - 15} L{x + 15},{y + 15} M{x + 15},{y - 15} L{x - 15},{y + 15}', INK, 9)
        elif k == 'worried':
            out += (f'<ellipse cx="{x}" cy="{y + 2}" rx="18" ry="22" fill="{INK}"/><circle cx="{x + 6}" cy="{y - 6}" r="6" fill="#fff"/>'
                    + ln(f'M{x - 22 if i == 0 else x + 22},{y - 28} L{x + 14 if i == 0 else x - 14},{y - 40}', INK, 9))
        else:
            raise ValueError(kind)
    return out


def mouth(kind='w'):
    nose = (f'<path d="M-19,28 C-19,16 19,16 19,28 C19,38 8,44 0,44 C-8,44 -19,38 -19,28 Z" fill="{INK}"/>'
            f'<ellipse cx="-6" cy="23" rx="7" ry="4" fill="#fff" opacity="0.55"/>')
    w = 'M0,44 L0,52 M-24,52 Q-12,64 0,52 Q12,64 24,52'
    if kind == 'w':
        m = ln(w, INK, 6)
    elif kind == 'tongue':
        m = (f'<path d="M-12,56 L12,56 L12,72 Q12,84 0,84 Q-12,84 -12,72 Z" fill="{TONGUE}" stroke="{INK}" stroke-width="5"/>'
             + ln('M0,60 L0,74', '#C9575F', 4) + ln(w, INK, 6))
    elif kind == 'open':
        m = (f'<path d="M-26,52 Q0,58 26,52 Q22,86 0,86 Q-22,86 -26,52 Z" fill="{MOUTH}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>'
             f'<path d="M-13,76 Q0,66 13,76 Q8,84 0,84 Q-8,84 -13,76 Z" fill="{TONGUE}"/>' + ln('M0,44 L0,53', INK, 6))
    elif kind == 'o':
        m = f'<ellipse cx="0" cy="66" rx="13" ry="16" fill="{MOUTH}" stroke="{INK}" stroke-width="6"/>' + ln('M0,44 L0,50', INK, 6)
    elif kind == 'snarl':
        m = (f'<path d="M-34,52 Q0,46 34,52 Q30,86 0,86 Q-30,86 -34,52 Z" fill="{MOUTH}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>'
             f'<path d="M-26,53 L-20,68 L-14,51 Z M26,53 L20,68 L14,51 Z" fill="#fff" stroke="{INK}" stroke-width="3" stroke-linejoin="round"/>')
    elif kind == 'flat':
        m = ln('M0,44 L0,52 M-18,58 L18,58', INK, 6)
    elif kind == 'frown':
        m = ln('M0,44 L0,52 M-20,66 Q0,52 20,66', INK, 6)
    elif kind == 'smirk':
        m = ln('M0,44 L0,52 M-22,58 Q6,64 26,46', INK, 6)
    elif kind == 'grin':
        m = (f'<path d="M-34,52 Q0,62 36,44 Q30,80 0,80 Q-26,80 -34,52 Z" fill="#fff" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>'
             + ln('M-22,56 L-20,76 M-8,58 L-8,80 M6,58 L6,80 M20,52 L20,76 M-32,60 Q0,70 34,52', INK, 3) + ln('M0,44 L0,56', INK, 6))
    else:
        raise ValueError(kind)
    return f'<path d="{MUZZLE}" fill="{CR}"/>' + nose + m


def blush(op=0.6):
    return (f'<ellipse cx="-80" cy="30" rx="17" ry="10" fill="{BLUSH}" opacity="{op}"/>'
            f'<ellipse cx="80" cy="30" rx="17" ry="10" fill="{BLUSH}" opacity="{op}"/>')


TUFT = 'M-26,-78 Q-24,-106 -4,-98 Q2,-120 20,-104 Q36,-100 28,-78 Z'


def head(x, y, eye='big', mo='w', rot=0, s=1.0, ears='down', bl=0.6, edx=0, edy=0, extra='', over='', under='', cid='hc'):
    return (f'<g transform="translate({x},{y}) rotate({rot}) scale({s})">' + under
            + shape(TUFT, FUR, 9)
            + f'<clipPath id="{cid}"><path d="{HEAD}"/></clipPath><path d="{HEAD}" fill="{FUR}"/>'
            + f'<g clip-path="url(#{cid})"><ellipse cx="0" cy="120" rx="150" ry="50" fill="{FURD}"/>'
              f'<ellipse cx="-50" cy="-56" rx="40" ry="18" fill="{FURL}" opacity="0.8" transform="rotate(-20 -50 -56)"/></g>'
            + f'<path d="{HEAD}" fill="none" stroke="{INK}" stroke-width="{SW}"/>'
            + ear(1, ears) + ear(-1, ears)
            + blush(bl) + eyes(eye, edx, edy) + mouth(mo) + extra + over + '</g>')


# ------------------------------------------------------------------ bodies
SIT = 'M256,234 C330,234 362,300 364,364 C366,416 328,436 256,436 C184,436 146,416 148,364 C150,300 182,234 256,234 Z'
BIB = ('M196,250 C226,276 286,276 316,250 L326,316 Q312,334 300,316 Q292,344 278,322 Q266,352 256,326 '
       'Q246,352 234,322 Q220,344 212,316 Q200,334 186,316 Z')
PLUME = ('M330,392 C376,396 414,380 436,344 C446,326 452,306 462,288 C470,304 470,320 466,334 C478,326 488,314 494,300 '
         'C500,330 490,356 474,372 C484,374 494,370 502,362 C494,394 466,418 430,426 C396,434 360,430 326,422 Z')
TAIL_R = shape(PLUME, FUR) + ln('M352,414 C400,414 440,396 468,362', FURL, 9)
TAIL_L = f'<g transform="translate(512,0) scale(-1,1)">{TAIL_R}</g>'
TAIL_LIE = (shape('M124,366 C90,370 50,388 14,414 C2,422 -10,432 -18,446 C-2,444 10,440 20,434 C12,444 6,454 4,464 '
                  'C24,454 44,442 60,430 C80,416 104,406 128,402 Z', FUR) + ln('M110,384 C80,392 50,408 24,428', FURL, 8))


def body(d, cid, bib=BIB, extra=''):
    s = (f'<clipPath id="{cid}"><path d="{d}"/></clipPath><path d="{d}" fill="{FUR}"/>'
         f'<g clip-path="url(#{cid})"><ellipse cx="256" cy="476" rx="200" ry="80" fill="{FURD}"/>')
    if bib:
        s += shape(bib, FURL, 0) + ln('M222,300 Q232,312 240,302 M272,302 Q280,312 290,300', FURD, 5)
    return s + extra + f'</g><path d="{d}" fill="none" stroke="{INK}" stroke-width="{SW}"/>'


def dog_sit(hd, front='', back='', tl=TAIL_R, paws=True):
    s = back + (tl or '')
    s += paw(170, 430, 20, 0, False, FURD) + paw(342, 430, 20, 0, False, FURD)
    s += body(SIT, 'bc')
    if paws:
        s += ln('M256,350 L256,420', INK, 6) + paw(222, 428, 24) + paw(290, 428, 24) + toes(222, 432) + toes(290, 432)
    return s + hd + front


def arm(x0, y0, x1, y1, r=26, beans=True, rot=0, w=34):
    return thick(f'M{x0},{y0} L{x1},{y1}', w) + paw(x1, y1, r, rot, beans)


# lying (side body, facing right, head front-on)
LIE = 'M96,342 C92,284 176,256 280,262 C352,266 394,294 400,336 C406,386 362,406 300,406 L150,406 C110,406 98,378 96,342 Z'


def dog_lie(hd, tl=TAIL_LIE, front_paws=True, back=''):
    s = back + tl
    s += body(LIE, 'lc', None, f'<ellipse cx="262" cy="248" rx="120" ry="34" fill="{FURL}" opacity="0.5"/>')
    s += (f'<ellipse cx="170" cy="358" rx="66" ry="48" fill="{FUR}" stroke="{INK}" stroke-width="{SW}"/>'
          + ln('M128,336 Q150,318 184,320', FURL, 9) + paw(226, 404, 20, -5))
    if front_paws:
        s += thick('M300,388 L414,404', 34, FURD) + paw(420, 404, 22, 0, False, FURD)
        s += thick('M332,374 L452,390', 36) + paw(462, 390, 24) + toes(462, 394)
    # chest fluff under the head
    s += shape('M300,300 Q306,352 340,368 Q356,380 372,366 Q390,378 404,358 Q420,360 420,330 L410,290 Z', FURL, 0)
    return s + hd


def fir(x, base, h, col='#4E9A5B', dark='#357A45'):
    w = h * 0.36
    s = f'<rect x="{x - 8}" y="{base - 26}" width="16" height="30" rx="4" fill="{WOODD}" stroke="{INK}" stroke-width="8"/>'
    for i, (t, b, ww) in enumerate(((base - h, base - h * 0.45, w * 0.62), (base - h * 0.72, base - h * 0.22, w * 0.82), (base - h * 0.46, base - 20, w))):
        s += shape(f'M{x},{t:.0f} L{x + ww:.0f},{b:.0f} Q{x},{b + 10:.0f} {x - ww:.0f},{b:.0f} Z', col if i != 1 else col, 8)
        s += ln(f'M{x + ww * 0.15:.0f},{b - 4:.0f} L{x + ww * 0.7:.0f},{b - 4:.0f}', dark, 6)
    return s


# ------------------------------------------------------------------ props
def text(x, y, s, size, fill, stroke=INK, sw=10, anchor='middle', rot=0, extra=''):
    tr = f' transform="rotate({rot} {x} {y})"' if rot else ''
    return (f'<text x="{x}" y="{y}" font-size="{size}" {FONT} text-anchor="{anchor}" fill="{fill}" stroke="{stroke}" '
            f'stroke-width="{sw}" stroke-linejoin="round" paint-order="stroke"{tr}{extra}>{s}</text>')


def sparkle(x, y, r, col=GOLD):
    k = r * 0.28
    d = (f'M{x},{y - r} Q{x + k},{y - k} {x + r},{y} Q{x + k},{y + k} {x},{y + r} '
         f'Q{x - k},{y + k} {x - r},{y} Q{x - k},{y - k} {x},{y - r} Z')
    return f'<path d="{d}" fill="{col}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>'


def star(x, y, r, col=GOLD, rot=0, w=6, pts=5, inner=0.45):
    p = []
    for i in range(pts * 2):
        a = math.radians(-90 + rot + i * 180 / pts)
        rr = r if i % 2 == 0 else r * inner
        p.append(f'{x + rr * math.cos(a):.1f},{y + rr * math.sin(a):.1f}')
    return f'<polygon points="{" ".join(p)}" fill="{col}" stroke="{INK}" stroke-width="{w}" stroke-linejoin="round"/>'


def burst(x, y, r1, r2, n, col, w=SW):
    p = []
    for i in range(n * 2):
        a = math.radians(-90 + i * 180 / n)
        rr = r1 if i % 2 == 0 else r2
        p.append(f'{x + rr * math.cos(a):.1f},{y + rr * math.sin(a):.1f}')
    return f'<polygon points="{" ".join(p)}" fill="{col}" stroke="{INK}" stroke-width="{w}" stroke-linejoin="round"/>'


def d20(x, y, R, num='20', rot=0, col=PURPLE, dark=PURPLED, light=PURPLEL, numcol='#fff'):
    """Icosahedron outline: hexagon with the centre face and the nine facets around it."""
    V = [(R * math.cos(math.radians(a)), R * math.sin(math.radians(a))) for a in (-90, -30, 30, 90, 150, 210)]
    T = [(0, -0.5 * R), (0.5 * R, 0.36 * R), (-0.5 * R, 0.36 * R)]
    faces = [((V[0], V[1], T[0]), light), ((V[5], V[0], T[0]), light), ((V[1], T[1], T[0]), col), ((V[5], T[0], T[2]), col),
             ((V[1], V[2], T[1]), dark), ((V[4], V[5], T[2]), col), ((V[2], V[3], T[1]), dark), ((V[3], V[4], T[2]), dark),
             ((V[3], T[2], T[1]), dark), ((T[0], T[1], T[2]), col)]
    P = lambda pts: ' '.join(f'{a:.1f},{b:.1f}' for a, b in pts)
    s = f'<g transform="translate({x},{y}) rotate({rot})">'
    s += ''.join(f'<polygon points="{P(f)}" fill="{c}"/>' for f, c in faces)
    s += ''.join(f'<polygon points="{P(f)}" fill="none" stroke="{INK}" stroke-width="{max(3, R * 0.05):.0f}" stroke-linejoin="round"/>' for f, _ in faces)
    s += f'<polygon points="{P(V)}" fill="none" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
    fs = R * (0.44 if len(num) > 1 else 0.52)
    s += text(0, 0.07 * R + fs * 0.36, num, round(fs), numcol, INK, max(4, R * 0.08))
    return s + '</g>'


def controller(x, y, s=1.0, rot=0, col=PADGREY):
    return (f'<g transform="translate({x},{y}) rotate({rot}) scale({s})">'
            + shape('M-70,-28 C-40,-40 40,-40 70,-28 C94,-18 104,28 90,44 C78,58 60,50 46,30 L-46,30 C-60,50 -78,58 -90,44 C-104,28 -94,-18 -70,-28 Z', col)
            + '<path d="M-60,-6 L-36,-6 M-48,-18 L-48,6" stroke="#E8EAF0" stroke-width="9" stroke-linecap="round"/>'
            + f'<circle cx="42" cy="-14" r="7" fill="{RED}"/><circle cx="56" cy="0" r="7" fill="{BLUE}"/>'
              f'<circle cx="28" cy="0" r="7" fill="{GOLD}"/><circle cx="42" cy="12" r="7" fill="{GREEN}"/>'
              '<circle cx="-14" cy="12" r="8" fill="#2E323C"/><circle cx="14" cy="12" r="8" fill="#2E323C"/></g>')


def headset(mic=True, col='#3B3F4A', accent=BLUE):
    """In head coordinates: band over the head, cups over the ears."""
    s = ln('M-116,-6 C-120,-120 120,-120 116,-6', INK, 22 + 2 * SW) + ln('M-116,-6 C-120,-120 120,-120 116,-6', col, 22)
    for side in (-1, 1):
        s += f'<rect x="{side * 118 - 22}" y="-30" width="44" height="72" rx="18" fill="{col}" stroke="{INK}" stroke-width="{SW}"/>'
        s += f'<rect x="{side * 118 - 8}" y="-14" width="16" height="40" rx="8" fill="{accent}"/>'
    if mic:
        s += ln('M-120,30 Q-110,82 -46,76', INK, 8 + 2 * 6) + ln('M-120,30 Q-110,82 -46,76', col, 8)
        s += f'<ellipse cx="-40" cy="75" rx="14" ry="11" fill="{col}" stroke="{INK}" stroke-width="6"/>'
    return s


def chest(x, y, s=1.0, open_=False, coins=True):
    o = f'<g transform="translate({x},{y}) scale({s})">'
    if open_:
        o += shape('M-92,-30 L-80,-112 Q0,-140 80,-112 L92,-30 Z', WOODD)
        o += shape('M-70,-44 L-62,-100 Q0,-120 62,-100 L70,-44 Z', '#5E3A1E', 0)
    if coins:
        o += f'<path d="M-84,-24 Q-60,-74 -10,-70 Q40,-86 84,-24 Z" fill="{GOLD}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
        o += ''.join(f'<ellipse cx="{cx}" cy="{cy}" rx="14" ry="9" fill="#FFE08A" stroke="{INK}" stroke-width="4"/>'
                     for cx, cy in ((-46, -44), (-14, -58), (22, -54), (52, -38), (4, -36)))
        o += sparkle(-30, -84, 12, '#fff') + sparkle(40, -76, 9, '#fff')
    o += shape('M-96,-30 L96,-30 L90,60 Q88,72 76,72 L-76,72 Q-88,72 -90,60 Z', WOOD)
    o += f'<rect x="-96" y="-30" width="192" height="22" fill="{WOODD}" stroke="{INK}" stroke-width="8"/>'
    o += shape('M-58,-30 L-54,72 L-38,72 L-42,-30 Z', STEEL, 6) + shape('M58,-30 L54,72 L38,72 L42,-30 Z', STEEL, 6)
    o += shape('M-16,-12 L16,-12 L16,22 Q0,32 -16,22 Z', GOLD, 7) + f'<circle cx="0" cy="6" r="4" fill="{INK}"/>'
    if not open_:
        o = (f'<g transform="translate({x},{y}) scale({s})">'
             + shape('M-96,-30 L-96,-60 Q0,-110 96,-60 L96,-30 Z', WOOD) + o[o.index('>') + 1:])
    return o + '</g>'


def coin(x, y, r=18, rot=0):
    return (f'<g transform="rotate({rot} {x} {y})"><ellipse cx="{x}" cy="{y}" rx="{r}" ry="{r * 0.8:.0f}" fill="{GOLD}" stroke="{INK}" stroke-width="6"/>'
            f'<ellipse cx="{x}" cy="{y}" rx="{r * 0.55:.0f}" ry="{r * 0.42:.0f}" fill="none" stroke="#C99A1E" stroke-width="4"/></g>')


def zzz(x, y):
    return text(x, y, 'Z', 70, '#fff', rot=-10) + text(x + 58, y - 52, 'z', 54, '#fff', rot=-10) + text(x + 100, y - 96, 'z', 40, '#fff', rot=-10)


def drop(x, y, s=1.0, col='#8FD3F4'):
    return (f'<path d="M{x},{y} Q{x - 16 * s},{y + 26 * s} {x},{y + 34 * s} Q{x + 16 * s},{y + 26 * s} {x},{y} Z" '
            f'fill="{col}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>')


def anger(x, y, s=1.6):
    return (f'<g transform="translate({x},{y}) scale({s})">'
            + ln('M-22,-6 Q-6,-6 -6,-22 M6,-22 Q6,-6 22,-6 M22,6 Q6,6 6,22 M-6,22 Q-6,6 -22,6', RED, 8) + '</g>')


def svg(inner, vb='-50 -50 612 712', defs=''):
    return f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="{vb}" width="512" height="512">{defs}{inner}</svg>\n'


S = {}
S['base'] = dog_sit(head(256, 196))

# ---------------------------------------------------------------- poses
# Avatar: lying like the Houndsridge logo, three firs behind
S['lying'] = dog_lie(head(372, 226, 'big', 'tongue', s=0.92, bl=0.7),
                     back=fir(84, 312, 104) + fir(152, 292, 146) + fir(220, 300, 108))

# Nat 20!
S['nat20'] = (dog_sit(head(236, 200, 'happy', 'open', ears='up', bl=0.9), tl=TAIL_L,
                      front=arm(170, 320, 108, 246) + arm(318, 316, 352, 214))
              + d20(386, 112, 96, '20', rot=-8) + sparkle(492, 36, 22) + sparkle(266, 40, 16) + sparkle(498, 220, 14)
              + text(256, 512, 'Nat 20!', 100, GOLD))

# Nat 1…
S['nat1'] = (dog_sit(head(236, 200, 'closed', 'frown', ears='back', bl=0.2, rot=-6), tl=TAIL_L,
                     front=arm(300, 320, 270, 190, 30, False, -20))
             + d20(420, 360, 74, '1', rot=12)
             + ln('M150,96 Q130,120 150,144 M120,110 Q106,124 120,138', '#9AA3AD', 6)
             + text(256, 512, 'Nat 1…', 100, '#fff'))

# Würfelt Initiative!
S['initiative'] = (dog_sit(head(236, 200, 'big', 'open', ears='up', bl=0.8), tl=TAIL_L,
                           front=arm(318, 316, 372, 236, 26, True, -30))
                   + ln('M380,188 Q392,150 404,138 M412,206 Q436,180 446,172 M354,180 Q356,150 366,132', INK, 7)
                   + d20(436, 82, 74, '17', rot=24) + sparkle(330, 60, 16) + sparkle(110, 120, 14)
                   + text(256, 500, 'Würfelt', 62, '#fff') + text(256, 574, 'Initiative!', 86, GOLD))

# Zauberer
HAT, HATD = '#4A63C9', '#36489A'
hat = (shape('M-74,-76 C-52,-140 -12,-196 40,-232 C28,-186 48,-128 78,-76 Z', HAT)
       + shape('M-72,-82 Q0,-102 76,-82 L72,-104 Q0,-120 -66,-104 Z', GOLD, 8)
       + f'<ellipse cx="2" cy="-74" rx="130" ry="24" fill="{HATD}" stroke="{INK}" stroke-width="{SW}"/>'
       + star(-8, -150, 15, GOLD, 10, 5) + star(28, -186, 10, GOLD, -8, 5) + sparkle(-30, -122, 8, '#fff'))
staff = (thick('M392,470 L404,150', 18, WOOD) + f'<circle cx="406" cy="118" r="34" fill="#9FE3FF" stroke="{INK}" stroke-width="{SW}"/>'
         + f'<circle cx="396" cy="106" r="10" fill="#fff"/>' + ln('M372,96 Q406,70 440,96', INK, 9))
S['wizard'] = (staff + dog_sit(head(240, 206, 'big', 'smirk', over=hat, bl=0.7), tl=TAIL_L,
                               front=paw(394, 300, 24, 0) + thick('M318,318 L380,300', 32) + paw(394, 300, 24, -10)
                               + arm(176, 320, 110, 262, 24, True))
               + sparkle(470, 40, 22, '#9FE3FF') + sparkle(64, 200, 16, '#9FE3FF') + sparkle(470, 200, 14, '#9FE3FF')
               + sparkle(40, 130, 12, GOLD))

# Ritter
helmet = (shape('M-108,-22 C-112,-124 112,-124 108,-22 Q0,-44 -108,-22 Z', STEEL)
          + ln('M-104,-30 Q0,-52 104,-30', STEELD, 10) + ln('M-60,-96 Q-80,-70 -84,-46', '#fff', 8, extra=' opacity="0.7"')
          + shape('M0,-104 C-8,-160 34,-200 96,-188 C60,-170 44,-140 34,-102 Z', RED) + ln('M16,-110 C24,-150 50,-170 80,-180', '#B8323A', 6))
shield = ('<g transform="translate(196,372)">'
          + shape('M-78,-86 L78,-86 L78,0 C78,54 34,86 0,104 C-34,86 -78,54 -78,0 Z', '#3E78C9')
          + ln('M-60,-68 L60,-68 L60,0 C60,42 28,68 0,82 C-28,68 -60,42 -60,0 Z', GOLD, 8)
          + paw(0, 4, 18, 0, True, GOLD).replace(f'fill="{PAD}"', f'fill="{GOLD}"').replace(f'fill="{GOLD}" stroke', f'fill="#3E78C9" stroke', 1)
          + '</g>')
sword = (shape('M362,296 L436,92 L452,82 L450,100 L378,302 Z', STEEL) + ln('M404,180 L440,94', '#fff', 5)
         + shape('M340,282 L398,306 L392,320 L334,296 Z', GOLD, 8) + thick('M362,312 L352,340', 14, WOODD))
S['knight'] = (dog_sit(head(256, 200, 'big', 'w', over=helmet, bl=0.7), tl=TAIL_R,
                       front=thick('M318,326 L352,316', 32) + sword + paw(356, 312, 24, -10) + shield)
               + sparkle(470, 160, 16) + sparkle(60, 120, 14))

# Mimic beißt in den Schwanz
mim_in = shape('M318,376 L334,280 Q414,244 494,280 L504,376 Z', '#5A1E1E')
mim_box = (shape('M318,372 L504,372 L496,458 Q494,468 482,468 L340,468 Q328,468 326,458 Z', WOOD)
           + f'<rect x="318" y="372" width="186" height="20" fill="{WOODD}" stroke="{INK}" stroke-width="8"/>'
           + shape('M352,372 L356,468 L372,468 L368,372 Z', STEEL, 6) + shape('M470,372 L466,468 L450,468 L454,372 Z', STEEL, 6)
           + ''.join(shape(f'M{x},374 L{x + 10},346 L{x + 20},374 Z', '#fff', 5) for x in range(332, 492, 26)))
mim_lid = (shape('M326,308 L336,250 Q414,214 492,250 L500,308 Q414,290 326,308 Z', WOOD)
           + ''.join(shape(f'M{x},{304 - (x - 334) * 0.0},L{x + 10},334 L{x + 20},302 Z'.replace(',L', ' L'), '#fff', 5) for x in range(338, 488, 26))
           + f'<ellipse cx="414" cy="262" rx="26" ry="18" fill="#FFE08A" stroke="{INK}" stroke-width="7"/>'
           + f'<ellipse cx="414" cy="262" rx="6" ry="15" fill="{INK}"/>' + ln('M384,238 L444,246', INK, 8))
S['mimic'] = (mim_in + '<g transform="translate(-60,0)">'
              + dog_sit(head(256, 196, 'huge', 'o', ears='up', bl=0.4, rot=8, edx=14),
                        tl=thick('M330,410 C380,410 410,380 440,346', 34) + ln('M346,404 C384,400 404,384 426,360', FURL, 10))
              + drop(110, 110, 1.0) + '</g>' + mim_lid + mim_box
              + ln('M300,240 L330,200 M318,270 L364,250', INK, 8) + text(110, 80, '!', 110, RED, rot=-10)
              + text(256, 540, 'Mimic!', 92, RED))

# Ich will das looten
S['loot'] = (dog_sit(head(256, 176, 'huge', 'tongue', bl=1.0), tl=TAIL_R, paws=False)
             + chest(256, 404, 1.25, True) + paw(170, 352, 24, -20, False) + paw(342, 352, 24, 20, False)
             + coin(70, 250, 20, -20) + coin(450, 220, 18, 25) + coin(90, 380, 16, 10) + coin(440, 330, 17, -15)
             + sparkle(436, 90, 22) + sparkle(84, 110, 18) + sparkle(470, 420, 14)
             + text(256, 560, 'Ich will', 64, '#fff') + text(256, 628, 'das looten!', 76, GOLD))

# Der Spielleiter lächelt…
GMS, GMSD = '#A94A4A', '#7E3434'
screen = (shape('M156,292 L60,312 L60,452 L156,462 Z', GMSD) + shape('M356,292 L452,312 L452,452 L356,462 Z', GMSD)
          + shape('M150,288 L362,288 L362,466 L150,466 Z', GMS)
          + ln('M170,308 L342,308 L342,446 L170,446 Z', GOLD, 6) + ln('M78,330 L140,318 M78,356 L140,348 M78,382 L140,378 M372,318 L434,330 M372,348 L434,356 M372,378 L434,382', '#E8C9C9', 6)
          + d20(256, 378, 48, '?', col='#D4A23A', dark='#A87A22', light='#F2CF74'))
S['gm'] = (head(256, 216, 'smug', 'grin', bl=0.5, edx=-4) + screen + paw(196, 290, 24, 0) + paw(316, 290, 24, 0)
           + toes(196, 294) + toes(316, 294) + sparkle(452, 140, 16, '#fff') + sparkle(66, 170, 12, '#fff')
           + text(256, 540, 'Der Spielleiter', 58, '#fff') + text(256, 606, 'lächelt…', 70, GOLD))

# Kritischer Treffer
S['crit'] = (burst(418, 112, 118, 70, 12, GOLD) + text(418, 132, 'KRIT!', 56, RED, INK, 9, rot=-12)
             + dog_sit(head(220, 208, 'angry', 'grin', ears='back', bl=0.4), tl=TAIL_L,
                       front=shape('M310,300 L360,186 L378,176 L378,196 L328,306 Z', STEEL) + ln('M338,252 L362,198', '#fff', 5)
                       + thick('M316,306 L304,334', 14, WOODD) + shape('M284,284 L348,312 L342,326 L278,298 Z', GOLD, 8)
                       + thick('M330,334 L312,318', 32) + paw(310, 316, 24, -20))
             + ln('M318,150 Q326,110 350,86 M286,170 Q290,120 316,90', INK, 7)
             + text(256, 540, 'Kritischer', 72, '#fff') + text(256, 612, 'Treffer!', 84, GOLD))

# Rasten?
fire = ('<g transform="translate(410,420)">'
        + shape('M-80,20 L60,-14 L72,8 L-70,42 Z', WOOD, 9) + shape('M80,20 L-60,-14 L-72,8 L70,42 Z', WOODD, 9)
        + shape('M0,-150 C30,-110 70,-80 56,-30 C50,-6 24,4 0,4 C-24,4 -50,-6 -56,-30 C-66,-70 -30,-90 -18,-120 C-12,-100 -4,-96 0,-150 Z', '#F28A2E')
        + shape('M0,-86 C18,-64 34,-46 28,-22 C24,-8 12,-2 0,-2 C-12,-2 -26,-8 -28,-22 C-32,-46 -10,-58 0,-86 Z', GOLD, 7) + '</g>')
moon = shape('M90,20 C50,30 40,90 80,110 C40,120 0,80 14,40 C24,10 60,0 90,20 Z', '#FFE9A8', 8)
S['rest'] = (moon + star(150, 40, 10, '#fff', 0, 5) + star(30, 150, 8, '#fff', 0, 5)
             + '<g transform="translate(-60,0)">'
             + dog_sit(head(256, 196, 'happy', 'tongue', bl=1.0), tl=TAIL_L,
                       front=ln('M350,316 L430,226', WOODD, 9) + f'<rect x="420" y="196" width="34" height="30" rx="9" fill="#fff" stroke="{INK}" stroke-width="7" transform="rotate(-40 437 211)"/>'
                       + thick('M318,320 L350,316', 32) + paw(356, 314, 24, -20))
             + '</g>' + fire + text(256, 540, 'Rasten?', 96, '#fff'))

# GG
S['gg'] = (dog_sit(head(256, 196, 'happy', 'tongue', bl=1.0), tl=TAIL_R, paws=True,
                   front=controller(256, 350, 1.25) + paw(176, 352, 24, -20) + paw(336, 352, 24, 20))
           + sparkle(450, 90, 22) + sparkle(64, 120, 18) + text(256, 540, 'GG', 140, GOLD))

# AFK (schläft auf dem Headset)
hs_band = ln('M250,420 C240,150 520,150 510,420', INK, 22 + 2 * SW) + ln('M250,420 C240,150 520,150 510,420', '#3B3F4A', 22)
hs_cups = ''.join(f'<rect x="{x - 32}" y="404" width="64" height="58" rx="20" fill="#3B3F4A" stroke="{INK}" stroke-width="{SW}"/>'
                  f'<rect x="{x - 20}" y="418" width="40" height="16" rx="8" fill="{BLUE}"/>' for x in (248, 512))
S['afk'] = (dog_lie(hs_band + head(380, 340, 'closed', 'w', rot=-8, s=0.9, bl=0.9) + hs_cups + paw(318, 440, 22, 0) + paw(444, 446, 22, 0), front_paws=False)
            + zzz(400, 170) + text(256, 560, 'AFK', 120, BLUE))

# Lag!
dog = dog_sit(head(256, 196, 'big', 'o', bl=0.5))
glitch_defs = ('<defs><g id="dog">' + dog + '</g>'
               '<filter id="fc"><feFlood flood-color="#26D9E8"/><feComposite in2="SourceAlpha" operator="in"/></filter>'
               '<filter id="fm"><feFlood flood-color="#F2479B"/><feComposite in2="SourceAlpha" operator="in"/></filter>'
               '<clipPath id="g1"><rect x="-60" y="150" width="640" height="34"/></clipPath>'
               '<clipPath id="g2"><rect x="-60" y="300" width="640" height="26"/></clipPath>'
               '<clipPath id="g3"><rect x="-60" y="380" width="640" height="18"/></clipPath></defs>')
LAG = ('<g transform="translate(-16,0)" filter="url(#fc)" opacity="0.9"><use href="#dog" xlink:href="#dog"/></g>'
       '<g transform="translate(16,0)" filter="url(#fm)" opacity="0.9"><use href="#dog" xlink:href="#dog"/></g>'
       '<use href="#dog" xlink:href="#dog"/>'
       '<g clip-path="url(#g1)"><g transform="translate(26,0)"><use href="#dog" xlink:href="#dog"/></g></g>'
       '<g clip-path="url(#g2)"><g transform="translate(-30,0)"><use href="#dog" xlink:href="#dog"/></g></g>'
       '<g clip-path="url(#g3)"><g transform="translate(20,0)"><use href="#dog" xlink:href="#dog"/></g></g>'
       + ''.join(f'<rect x="{x}" y="{y}" width="{w}" height="{w}" fill="{c}" stroke="{INK}" stroke-width="5"/>'
                 for x, y, w, c in ((40, 90, 26, '#26D9E8'), (70, 60, 16, '#F2479B'), (440, 120, 30, '#F2479B'), (470, 86, 16, '#26D9E8'),
                                    (30, 300, 18, '#9AA3AD'), (460, 330, 22, '#26D9E8'), (420, 40, 14, '#9AA3AD')))
       + text(244, 540, 'Lag!', 116, '#26D9E8', '#26D9E8', 0) + text(268, 540, 'Lag!', 116, '#F2479B', '#F2479B', 0)
       + text(256, 540, 'Lag!', 116, '#fff'))
S['lag'] = (glitch_defs, LAG)

# Noch eine Runde?
S['one_more'] = (dog_sit(head(256, 196, 'puppy', 'w', ears='back', bl=1.0), tl=TAIL_R,
                         front=controller(256, 344, 1.1, -8) + paw(184, 352, 24, -20) + paw(330, 340, 24, 20))
                 + sparkle(450, 100, 16) + sparkle(70, 120, 14)
                 + text(256, 540, 'Noch eine', 70, '#fff') + text(256, 612, 'Runde?', 86, GOLD))

# Respawn…
GHOST = ('M256,234 C330,234 362,300 364,364 L366,446 Q346,422 328,448 Q310,422 292,448 Q274,422 256,448 '
         'Q238,422 220,448 Q202,422 184,448 Q166,422 146,446 L148,364 C150,300 182,234 256,234 Z')
g = body(GHOST, 'bc') + head(256, 196, 'closed', 'w', bl=0.6)
for a, b in ((FURD, '#B4C6DA'), (FURL, '#F6FAFE'), (FUR, '#DCE8F4'), (EAR, '#C6D6E8'), (CR, '#FFFFFF')):
    g = g.replace(a, b)
S['respawn'] = (f'<ellipse cx="256" cy="74" rx="78" ry="20" fill="none" stroke="{INK}" stroke-width="{16 + 2 * SW}"/>'
                f'<ellipse cx="256" cy="74" rx="78" ry="20" fill="none" stroke="{GOLD}" stroke-width="16"/>'
                + f'<g opacity="0.92">{g}</g>' + ln('M100,300 Q80,340 100,380 M412,300 Q432,340 412,380', '#9AB3CC', 7)
                + sparkle(450, 140, 16, '#DCE8F4') + sparkle(64, 170, 14, '#DCE8F4')
                + text(256, 540, 'Respawn…', 92, '#DCE8F4'))

# Mic stumm?
micicon = ('<g transform="translate(424,92)">' + f'<ellipse cx="0" cy="0" rx="74" ry="66" fill="#fff" stroke="{INK}" stroke-width="{SW}"/>'
           + f'<path d="M-44,46 L-62,86 L-12,62 Z" fill="#fff" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
           + f'<ellipse cx="-48" cy="56" rx="20" ry="12" fill="#fff"/>'
           + f'<rect x="-14" y="-40" width="28" height="48" rx="14" fill="#3B3F4A" stroke="{INK}" stroke-width="6"/>'
           + ln('M-26,-4 Q-26,24 0,24 Q26,24 26,-4 M0,24 L0,38 M-14,38 L14,38', INK, 6)
           + ln('M-40,-40 L40,40', RED, 12) + '</g>')
S['mic'] = (dog_sit(head(240, 200, 'big', 'flat', rot=-10, bl=0.5, over=headset()), tl=TAIL_L)
            + micicon + text(60, 110, '?', 90, '#fff', rot=-14)
            + text(256, 540, 'Mic stumm?', 86, '#fff'))

# Rage Quit
bits = ''.join(shape(f'M{x},{y} l14,-6 l4,14 l-12,6 Z', PADGREY, 5) for x, y in ((470, 200), (500, 140), (350, 60), (488, 250)))
S['ragequit'] = (dog_sit(head(236, 204, 'angry', 'snarl', ears='back', bl=0), tl=TAIL_L,
                         front=arm(318, 316, 372, 236, 26, True, -30))
                 + controller(430, 110, 1.0, 38) + bits + ln('M370,180 Q380,150 390,140 M400,206 Q420,186 430,176', INK, 7)
                 + anger(110, 110) + text(256, 540, 'Rage Quit!', 90, RED))

# Bin dabei!
S['dabei'] = (dog_sit(head(240, 200, 'happy', 'open', ears='up', bl=1.0), tl=TAIL_L,
                      front=arm(318, 316, 378, 236, 28, True) + ln('M424,190 Q448,212 446,244 M446,164 Q478,198 472,246', INK, 8))
              + sparkle(70, 120, 16) + text(256, 540, 'Bin dabei!', 92, GREEN))

# Loading…
bar = (f'<rect x="96" y="-10" width="320" height="56" rx="28" fill="#fff" stroke="{INK}" stroke-width="{SW}"/>'
       f'<clipPath id="pb"><rect x="102" y="-4" width="190" height="44" rx="22"/></clipPath>'
       f'<rect x="102" y="-4" width="190" height="44" rx="22" fill="{BLUE}"/>'
       f'<g clip-path="url(#pb)">' + ''.join(ln(f'M{x},50 L{x + 30},-14', '#8FD3F4', 12) for x in range(90, 300, 34)) + '</g>')
S['loading'] = (bar + dog_sit(head(256, 210, 'tired', 'flat', bl=0, ears='down'), tl=TAIL_R)
                + text(256, 540, 'Loading…', 92, '#fff'))

# Headshot
target = ('<g transform="translate(410,120)">' + ''.join(f'<circle r="{r}" fill="{c}" stroke="{INK}" stroke-width="{w}"/>'
                                                       for r, c, w in ((76, '#fff', SW), (56, RED, 0), (38, '#fff', 0), (20, RED, 0)))
          + ln('M0,-104 L0,-64 M0,64 L0,104 M-104,0 L-64,0 M64,0 L104,0', INK, 9)
          + ln('M-8,8 L-50,50', '#5BB8E8', 12) + f'<circle cx="-4" cy="4" r="10" fill="{GOLD}" stroke="{INK}" stroke-width="5"/>' + '</g>')
blaster = ('<g transform="translate(330,290) rotate(-30)">' + shape('M-30,-22 L70,-22 L70,8 L10,8 L4,44 L-22,44 L-14,8 L-30,8 Z', '#F28A2E', 9)
           + f'<rect x="70" y="-18" width="26" height="20" rx="4" fill="{BLUE}" stroke="{INK}" stroke-width="8"/></g>')
S['headshot'] = (target + '<g transform="translate(-50,10)">' + dog_sit(head(256, 196, 'wink', 'smirk', bl=0.6), tl=TAIL_L,
                                                                        front=blaster + thick('M318,322 L330,306', 32) + paw(326, 300, 22, -20))
                 + '</g>' + sparkle(470, 240, 14) + text(256, 540, 'Headshot!', 90, RED))

# Level Up!
arrow = lambda x, y, s: f'<g transform="translate({x},{y}) scale({s})">' + shape('M0,-60 L44,-10 L18,-10 L18,50 L-18,50 L-18,-10 L-44,-10 Z', GREEN, 9) + '</g>'
S['levelup'] = (arrow(66, 200, 1.0) + arrow(452, 150, 1.2)
                + '<g transform="translate(0,-30)">' + dog_sit(head(256, 196, 'happy', 'open', ears='up', bl=1.0), tl=TAIL_R,
                                                                front=arm(318, 316, 380, 240, 26, True) + arm(194, 316, 132, 240, 26, True)) + '</g>'
                + ln('M200,450 L190,480 M256,452 L256,486 M312,450 L322,480', INK, 7)
                + sparkle(256, -10, 18) + sparkle(470, 300, 14) + sparkle(40, 320, 12)
                + text(256, 560, 'Level Up!', 92, GREEN))

# Sieg! (Krone)
crown = (shape('M-62,-74 L-74,-150 L-34,-112 L0,-170 L34,-112 L74,-150 L62,-74 Q0,-86 -62,-74 Z', GOLD)
         + f'<circle cx="0" cy="-104" r="9" fill="{RED}" stroke="{INK}" stroke-width="5"/>'
         + f'<circle cx="-40" cy="-92" r="7" fill="{BLUE}" stroke="{INK}" stroke-width="5"/><circle cx="40" cy="-92" r="7" fill="{GREEN}" stroke="{INK}" stroke-width="5"/>')
conf = ''.join(f'<rect x="{x}" y="{y}" width="14" height="24" rx="3" fill="{c}" stroke="{INK}" stroke-width="4" transform="rotate({r} {x} {y})"/>'
               for x, y, c, r in ((60, 60, RED, 20), (130, 20, BLUE, -30), (390, 30, GREEN, 30), (460, 90, PINK, -20), (40, 220, GOLD, 40),
                                  (476, 250, BLUE, 10), (100, 140, PINK, -10), (420, 180, RED, 60)))
S['victory'] = (conf + dog_sit(head(256, 210, 'happy', 'open', over=crown, bl=1.0), tl=TAIL_R,
                               front=arm(318, 330, 384, 256, 26, True) + arm(194, 330, 128, 256, 26, True))
                + text(256, 540, 'Sieg!', 120, GOLD))


if __name__ == '__main__':
    for k, v in S.items():
        with open(os.path.join(HERE, f'{k}.svg'), 'w') as f:
            f.write(svg(v[1], defs=v[0]) if isinstance(v, tuple) else svg(v))
    print(' '.join(S))
