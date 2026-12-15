#!/usr/bin/env python3
"""Generates the SVG sources of the `poolmeier` sticker pack around the Poolmeier signet (the ∞ band) and logo.

Run:  python3 gen.py              -> writes <key>.svg next to this file
      python3 ../render.py . ../../poolmeier $(python3 -c "import gen; print(*gen.S)")   -> renders the WebP stickers
      (pass the keys: without them render.py would also render brand-signet.svg / brand-logo.svg)
brand-signet.svg / brand-logo.svg are the untouched originals (deltastone kumpool, frontend-flutter assets).
The signet keeps its exact geometry and colours: it is only translated, scaled uniformly or rotated; an ink outline is
laid underneath and faces / props are drawn on top. The white sticker border and the shadow come from ../render.py.
Colour rule: green = money in, blue = money out, petrol = neutral.
"""
import os, re, random

HERE = os.path.dirname(os.path.abspath(__file__))
GR, BL, PE, INK = '#1FA64F', '#1677C9', '#13998A', '#1D3A3F'   # brand green, blue, petrol, ink
GOLD, BEER, RED, PINK = '#F7C548', '#F4B23A', '#E5484D', '#F59C9C'
SW = 9            # outline width in sticker px (canvas 512)
FONT = 'font-family="Figtree, Avenir Next, Arial, sans-serif" font-weight="700"'

# ---- signet, verbatim from brand-signet.svg (centre 245,100.25; band width 39.6; loops r 37.85)
DEFS = ('<defs><linearGradient id="pmR" gradientUnits="userSpaceOnUse" x1="0" y1="82.43" x2="0" y2="118.07">'
        '<stop offset="0" stop-color="#1677c9"/><stop offset="0.5" stop-color="#13998a"/><stop offset="1" stop-color="#1fa64f"/></linearGradient>'
        '<linearGradient id="pmL" gradientUnits="userSpaceOnUse" x1="0" y1="82.43" x2="0" y2="118.07">'
        '<stop offset="0" stop-color="#1fa64f"/><stop offset="0.5" stop-color="#13998a"/><stop offset="1" stop-color="#1677c9"/></linearGradient></defs>')
P_B1 = 'M339.10,100.25 A37.85,37.85 0 0 0 275.79,72.25 L265.60,81.51'
P_B2 = 'M224.41,118.99 L214.22,128.25 A37.85,37.85 0 0 1 150.90,100.25'
P_G = 'M150.90,100.25 A37.85,37.85 0 0 1 214.22,72.25 L275.79,128.25 A37.85,37.85 0 0 0 339.10,100.25'
P_R = 'M326.15,71.74 A37.85,37.85 0 0 1 326.15,128.76'
P_L = 'M163.86,71.74 A37.85,37.85 0 0 0 163.86,128.76'
BAND = 39.6
SIGNET = (f'<path d="{P_B1}" stroke="#1677c9" stroke-width="39.60" fill="none" stroke-linejoin="round"/>'
          f'<path d="{P_B2}" stroke="#1677c9" stroke-width="39.60" fill="none" stroke-linejoin="round"/>'
          '{green_outline}'
          f'<path d="{P_G}" stroke="#1fa64f" stroke-width="39.60" fill="none" stroke-linejoin="round"/>'
          f'<path d="{P_R}" stroke="url(#pmR)" stroke-width="39.60" fill="none"/>'
          f'<path d="{P_L}" stroke="url(#pmL)" stroke-width="39.60" fill="none"/>')
CX, CY = 245, 100.25
EYES = ((188.75, 100.25), (301.25, 100.25))   # the two loop holes


def signet_raw(outline_local=0.0):
    """The signet; with outline_local > 0 an ink outline of that width (local units) is laid under it."""
    if not outline_local:
        return SIGNET.replace('{green_outline}', '')
    w = BAND + 2 * outline_local
    under = ''.join(f'<path d="{d}" stroke="{INK}" stroke-width="{w:.2f}" fill="none" stroke-linejoin="round" stroke-linecap="round"/>'
                    for d in (P_B1, P_B2, P_G))
    # the green band crosses over the blue one: give it its own outline at the crossing
    green_ol = f'<path d="M214.22,72.25 L275.79,128.25" stroke="{INK}" stroke-width="{w:.2f}" fill="none"/>'
    return under + SIGNET.replace('{green_outline}', green_ol)


def P(cx, cy, s, lx, ly):
    """Sticker px of a point given in signet-local units, for a signet placed with sig(cx, cy, s)."""
    return cx + (lx - CX) * s, cy + (ly - CY) * s


# ---- face (signet-local units; k converts px stroke widths to local units)
def face(s, eyes='dot', mouth='smile', dx=0, dy=0, brows=None, blush=True):
    k = 1 / s
    lw = 6.5 * k
    out = ''
    if blush:
        out += ''.join(f'<ellipse cx="{x}" cy="132" rx="11" ry="6.5" fill="{PINK}" opacity="0.85"/>' for x in (160, 330))
    for ex, ey in EYES:
        R = 25 if eyes == 'puppy' else 23
        out += f'<circle cx="{ex}" cy="{ey}" r="{R}" fill="#fff" stroke="{INK}" stroke-width="{lw:.2f}"/>'
        if eyes in ('dot', 'puppy', 'panic'):
            pr = {'dot': 11.5, 'puppy': 16, 'panic': 6}[eyes]
            px, py = ex + dx, ey + dy
            out += f'<circle cx="{px}" cy="{py}" r="{pr}" fill="{INK}"/>'
            if eyes != 'panic':
                out += f'<circle cx="{px + pr * 0.38}" cy="{py - pr * 0.42}" r="{pr * 0.36:.2f}" fill="#fff"/>'
            if eyes == 'puppy':
                out += f'<circle cx="{px - pr * 0.42}" cy="{py + pr * 0.4}" r="{pr * 0.18:.2f}" fill="#fff"/>'
        elif eyes == 'happy':
            out += f'<path d="M{ex - 12},{ey + 6} Q{ex},{ey - 14} {ex + 12},{ey + 6}" fill="none" stroke="{INK}" stroke-width="{lw:.2f}" stroke-linecap="round"/>'
        elif eyes == 'closed':
            out += f'<path d="M{ex - 12},{ey - 2} Q{ex},{ey + 12} {ex + 12},{ey - 2}" fill="none" stroke="{INK}" stroke-width="{lw:.2f}" stroke-linecap="round"/>'
        elif eyes == 'wink' and ex > CX:
            pass
    if brows:
        for ex, ey in EYES:
            sg = 1 if ex < CX else -1        # +1 left eye
            inner_dy = 7 if brows == 'angry' else -7
            x1, x2 = ex - 18 * sg, ex + 16 * sg
            ey = ey + 5
            out += (f'<path d="M{x1},{ey - 40} L{x2},{ey - 40 + inner_dy}" stroke="{INK}" stroke-width="{lw * 1.25:.2f}" '
                    f'stroke-linecap="round"/>')
    mx, my = CX, 112
    dark = '#0E2A2E'
    if mouth == 'smile':
        out += f'<path d="M{mx - 14},{my - 4} Q{mx},{my + 12} {mx + 14},{my - 4}" fill="none" stroke="{INK}" stroke-width="{lw * 1.1:.2f}" stroke-linecap="round"/>'
    elif mouth == 'grin':
        out += (f'<path d="M{mx - 17},{my - 8} L{mx + 17},{my - 8} Q{mx + 15},{my + 16} {mx},{my + 16} Q{mx - 15},{my + 16} {mx - 17},{my - 8} Z" '
                f'fill="{dark}" stroke="{INK}" stroke-width="{lw * 0.8:.2f}" stroke-linejoin="round"/>'
                f'<path d="M{mx - 9},{my + 11} Q{mx},{my + 3} {mx + 9},{my + 11} Q{mx + 5},{my + 15} {mx},{my + 15} Q{mx - 5},{my + 15} {mx - 9},{my + 11} Z" fill="#F07C7C"/>')
    elif mouth == 'o':
        out += f'<ellipse cx="{mx}" cy="{my + 2}" rx="7.5" ry="9.5" fill="{dark}" stroke="{INK}" stroke-width="{lw * 0.7:.2f}"/>'
    elif mouth == 'flat':
        out += f'<path d="M{mx - 13},{my + 2} L{mx + 13},{my + 2}" stroke="{INK}" stroke-width="{lw * 1.1:.2f}" stroke-linecap="round"/>'
    elif mouth == 'wavy':
        out += (f'<path d="M{mx - 16},{my + 3} Q{mx - 10},{my - 5} {mx - 4},{my + 3} Q{mx + 2},{my + 10} {mx + 8},{my + 2} Q{mx + 12},{my - 3} {mx + 16},{my + 2}" '
                f'fill="none" stroke="{INK}" stroke-width="{lw:.2f}" stroke-linecap="round"/>')
    elif mouth == 'pout':
        out += f'<path d="M{mx - 9},{my + 6} Q{mx},{my - 3} {mx + 9},{my + 6}" fill="none" stroke="{INK}" stroke-width="{lw:.2f}" stroke-linecap="round"/>'
    return out


def sig(cx, cy, s, rot=0, f='', outline=True):
    """The signet centred at (cx, cy) px, scaled s, rotated rot degrees, with an optional face (local units) on top."""
    r = f' rotate({rot})' if rot else ''
    return (f'<g transform="translate({cx},{cy}){r} scale({s}) translate({-CX},{-CY})">'
            f'{signet_raw(SW / s if outline else 0)}{f}</g>')


# ---- props (sticker px)
def limb(pts, w=24, col=PE, hand=True):
    d = 'M' + ' L'.join(f'{x:.1f},{y:.1f}' for x, y in pts)
    x, y = pts[-1]
    out = (f'<path d="{d}" fill="none" stroke="{INK}" stroke-width="{w + 2 * SW}" stroke-linecap="round" stroke-linejoin="round"/>'
           f'<path d="{d}" fill="none" stroke="{col}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"/>')
    if hand:
        out += f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{w * 0.72:.1f}" fill="{col}" stroke="{INK}" stroke-width="{SW}"/>'
    return out


def text(x, y, s, size, fill, sw=10, rot=0):
    tr = f' transform="rotate({rot} {x} {y})"' if rot else ''
    return (f'<text x="{x}" y="{y}" font-size="{size}" {FONT} text-anchor="middle" fill="{fill}" stroke="{INK}" '
            f'stroke-width="{sw}" stroke-linejoin="round" paint-order="stroke"{tr}>{s}</text>')


def sparkle(x, y, r, col=GOLD):
    k = r * 0.28
    d = (f'M{x},{y - r} Q{x + k},{y - k} {x + r},{y} Q{x + k},{y + k} {x},{y + r} '
         f'Q{x - k},{y + k} {x - r},{y} Q{x - k},{y - k} {x},{y - r} Z')
    return f'<path d="{d}" fill="{col}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>'


def drop(x, y, r=14, col='#8FD3F4'):
    return (f'<path d="M{x},{y - 2.2 * r} Q{x + r * 1.1},{y - 0.4 * r} {x + r},{y + 0.2 * r} A{r},{r} 0 1,1 {x - r},{y + 0.2 * r} '
            f'Q{x - r * 1.1},{y - 0.4 * r} {x},{y - 2.2 * r} Z" fill="{col}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>')


def mug(x, y, rot=0, s=1.0, full=True):
    """Beer mug, centre of the glass at (x, y); handle on the right."""
    beer = (f'<rect x="-31" y="-22" width="62" height="74" rx="6" fill="{BEER}"/>'
            '<circle cx="-12" cy="20" r="4" fill="#FFE29A"/><circle cx="8" cy="36" r="3" fill="#FFE29A"/><circle cx="14" cy="8" r="3.5" fill="#FFE29A"/>'
            f'<path d="M-46,-30 Q-50,-56 -28,-56 Q-22,-74 0,-68 Q18,-80 32,-62 Q52,-60 46,-32 Q48,-14 36,-18 L-36,-18 Q-48,-14 -46,-30 Z" '
            f'fill="#fff" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
            if full else
            '<path d="M-31,44 Q0,36 31,44 L31,52 L-31,52 Z" fill="#FBE3B0"/>'
            f'<path d="M-40,-36 Q-30,-28 -22,-36 M-20,-36 Q-14,-30 -8,-36" fill="none" stroke="#E9E4D6" stroke-width="7" stroke-linecap="round"/>'
            f'<path d="M-36,-12 Q-34,4 -36,14" fill="none" stroke="#E9E4D6" stroke-width="6" stroke-linecap="round"/>')
    return (f'<g transform="translate({x},{y}) rotate({rot}) scale({s})">'
            f'<path d="M38,-14 Q76,-14 76,18 Q76,50 38,50" fill="none" stroke="{INK}" stroke-width="{18 + 2 * SW}" stroke-linecap="round"/>'
            f'<path d="M38,-14 Q76,-14 76,18 Q76,50 38,50" fill="none" stroke="#EAF6F8" stroke-width="18" stroke-linecap="round"/>'
            f'<rect x="-42" y="-38" width="84" height="104" rx="14" fill="#EAF6F8" stroke="{INK}" stroke-width="{SW}"/>'
            + beer +
            '<path d="M-28,-8 L-28,48" stroke="#fff" stroke-width="7" stroke-linecap="round" opacity="0.8"/>'
            '</g>')


def coaster(x, y, size, rot=0, inner=''):
    """The Poolmeier Bierdeckel: square white beer mat, large corner radius, thick ink inner frame."""
    h = size / 2
    i = size * 0.075
    return (f'<g transform="translate({x},{y}) rotate({rot})">'
            f'<rect x="{-h}" y="{-h}" width="{size}" height="{size}" rx="{size * 0.2:.1f}" fill="#fff" stroke="{INK}" stroke-width="{SW + 1}"/>'
            f'<rect x="{-h + i:.1f}" y="{-h + i:.1f}" width="{size - 2 * i:.1f}" height="{size - 2 * i:.1f}" rx="{size * 0.2 - i:.1f}" '
            f'fill="none" stroke="{INK}" stroke-width="{size * 0.028:.1f}"/>'
            f'{inner}</g>')


def badge(x, y, r, col, inner):
    return (f'<circle cx="{x}" cy="{y}" r="{r}" fill="{col}" stroke="{INK}" stroke-width="{SW}"/>'
            f'<circle cx="{x}" cy="{y}" r="{r - 9}" fill="none" stroke="#fff" stroke-width="5" opacity="0.5"/>{inner}')


def check(x, y, r):
    return (f'<path d="M{x - r * 0.45},{y + r * 0.02} L{x - r * 0.12},{y + r * 0.34} L{x + r * 0.48},{y - r * 0.32}" fill="none" '
            f'stroke="#fff" stroke-width="{r * 0.24:.1f}" stroke-linecap="round" stroke-linejoin="round"/>')


def svg(inner, vb='-40 -40 592 592'):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{vb}" width="512" height="512">{DEFS}{inner}</svg>\n'


S = {}

# 1 Servus! waving
s, cx, cy = 1.5, 256, 225
lx, ly = P(cx, cy, s, 352, 70)
S['servus'] = (limb([P(cx, cy, s, 140, 130), (52, 318)])
               + limb([(lx, ly), (462, 118), (468, 82)])
               + f'<path d="M492,40 Q516,62 512,96 M520,14 Q556,50 548,104" fill="none" stroke="{INK}" stroke-width="9" stroke-linecap="round"/>'
               + sig(cx, cy, s, f=face(s, 'happy', 'grin'))
               + text(256, 460, 'Servus!', 92, PE))

# 2 Eine Runde! two beers held up (money out: blue)
s, cx, cy = 1.25, 256, 236
S['runde'] = (limb([P(cx, cy, s, 145, 85), (66, 150)], hand=False) + limb([P(cx, cy, s, 345, 85), (446, 150)], hand=False)
              + mug(56, 120, -14) + mug(456, 120, 14, ) .replace('rotate(14)', 'rotate(14) scale(-1,1)')
              + f'<circle cx="80" cy="158" r="17" fill="{PE}" stroke="{INK}" stroke-width="{SW}"/>'
              + f'<circle cx="432" cy="158" r="17" fill="{PE}" stroke="{INK}" stroke-width="{SW}"/>'
              + sig(cx, cy, s, f=face(s, 'happy', 'grin'))
              + sparkle(256, 60, 24) + sparkle(200, 96, 13) + sparkle(312, 96, 13)
              + text(256, 462, 'Eine Runde!', 80, BL))

# 3 Striche machen: tally marks on a Bierdeckel (money out: blue)
tallies = ''.join(f'<path d="M{x},-62 L{x + 4},62" stroke="{BL}" stroke-width="15" stroke-linecap="round"/>' for x in (-120, -88, -56, -24))
tallies += f'<path d="M-140,40 L0,-44" stroke="{BL}" stroke-width="15" stroke-linecap="round"/>'
tallies += ''.join(f'<path d="M{x},-62 L{x + 4},62" stroke="{BL}" stroke-width="15" stroke-linecap="round"/>' for x in (40, 72))
pencil = ('<g transform="translate(428,322) rotate(-50)">'
          f'<path d="M-24,-110 L24,-110 L24,60 L0,104 L-24,60 Z" fill="{GOLD}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
          f'<path d="M-24,60 L24,60 L0,104 Z" fill="#F3D9B1" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
          f'<path d="M-8,89 L8,89 L0,104 Z" fill="{BL}"/>'
          f'<path d="M-24,-110 L24,-110 L24,-140 Q24,-152 12,-152 L-12,-152 Q-24,-152 -24,-140 Z" fill="{PINK}" stroke="{INK}" stroke-width="{SW}"/>'
          f'<path d="M0,-110 L0,60" stroke="#E0A92E" stroke-width="6"/></g>')
s2 = 0.62
S['striche'] = (coaster(236, 238, 330, -6, f'<g transform="translate(0,26)">{tallies}</g>')
                + sig(240, 82, s2, f=face(s2, 'dot', 'smile', dx=3, dy=6, blush=False))
                + pencil
                + text(256, 470, 'Striche machen', 66, BL))

# 4 Prost! two mugs clinking over the signet
s, cx, cy = 1.25, 256, 306
S['prost'] = (limb([P(cx, cy, s, 150, 80), (172, 170)], hand=False) + limb([P(cx, cy, s, 340, 80), (340, 170)], hand=False)
              + mug(196, 128, 22) + mug(316, 128, -22).replace('rotate(-22)', 'rotate(-22) scale(-1,1)')
              + f'<circle cx="178" cy="168" r="17" fill="{PE}" stroke="{INK}" stroke-width="{SW}"/>'
              + f'<circle cx="334" cy="168" r="17" fill="{PE}" stroke="{INK}" stroke-width="{SW}"/>'
              + drop(256, 18, 11, BEER) + drop(222, 34, 8, BEER) + drop(290, 34, 8, BEER)
              + sig(cx, cy, s, f=face(s, 'happy', 'grin'))
              + text(256, 492, 'Prost!', 92, PE))

# 5 Poolparty: swim ring, party hat, confetti (money in: green)
s, cx, cy = 1.25, 256, 218
ring_d_back = 'M66,300 A190,52 0 0,1 446,300'
ring_d_front = 'M66,300 A190,52 0 0,0 446,300'


def ring(d):
    return (f'<path d="{d}" fill="none" stroke="{INK}" stroke-width="{54 + 2 * SW}" stroke-linecap="round"/>'
            f'<path d="{d}" fill="none" stroke="#fff" stroke-width="54" stroke-linecap="round"/>'
            f'<path d="{d}" fill="none" stroke="{GR}" stroke-width="54" stroke-dasharray="58 58" stroke-dashoffset="29"/>'
            f'<path d="{d}" fill="none" stroke="#fff" stroke-width="8" stroke-linecap="round" opacity="0.55" transform="translate(0,-14)"/>')


water = (f'<path d="M-6,318 Q40,296 86,318 Q132,340 178,318 Q224,296 270,318 Q316,340 362,318 Q408,296 454,318 Q500,340 518,322 '
         f'L518,352 Q480,392 256,394 Q32,392 -6,352 Z" fill="#7FD6CB" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>')
random.seed(7)
conf = ''
for i, (x, y) in enumerate([(30, 40), (100, -6), (420, 0), (486, 64), (-4, 150), (500, 180), (160, 30), (360, 40)]):
    c = [GR, BL, GOLD, PE, PINK][i % 5]
    conf += (f'<circle cx="{x}" cy="{y}" r="13" fill="{c}" stroke="{INK}" stroke-width="6"/>' if i % 3 == 0 else
             f'<rect x="{x - 9}" y="{y - 20}" width="18" height="40" rx="6" fill="{c}" stroke="{INK}" stroke-width="6" '
             f'transform="rotate({random.randint(-60, 60)} {x} {y})"/>')
hx, hy = P(cx, cy, s, 301, 42)
phat = (f'<g transform="translate({hx},{hy}) rotate(16)">'
        f'<path d="M-44,10 L0,-104 L44,10 Q0,26 -44,10 Z" fill="{BL}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
        f'<path d="M-30,-26 L30,-26 M-18,-60 L18,-60" stroke="{GOLD}" stroke-width="12" stroke-linecap="round"/>'
        f'<circle cx="0" cy="-108" r="16" fill="{GOLD}" stroke="{INK}" stroke-width="{SW}"/></g>')
S['poolparty'] = (conf + water + ring(ring_d_back)
                  + limb([P(cx, cy, s, 140, 80), (34, 120)]) + limb([P(cx, cy, s, 350, 80), (478, 120)])
                  + sig(cx, cy, s, f=face(s, 'happy', 'grin')) + phat + ring(ring_d_front)
                  + text(256, 486, 'Poolparty!', 84, GR))

# 6 Poolpegel niedrig…: nearly empty level tube, sweating
s, cx, cy = 1.0, 186, 236
tube = (f'<rect x="372" y="40" width="104" height="330" rx="52" fill="#EAF6F8" stroke="{INK}" stroke-width="{SW}"/>'
        f'<clipPath id="tc"><rect x="372" y="40" width="104" height="330" rx="52"/></clipPath>'
        f'<g clip-path="url(#tc)"><path d="M360,334 Q386,322 412,334 Q438,346 464,334 Q478,328 490,332 L490,380 L360,380 Z" fill="{BL}"/></g>'
        f'<rect x="372" y="40" width="104" height="330" rx="52" fill="none" stroke="{INK}" stroke-width="{SW}"/>'
        + ''.join(f'<path d="M372,{y} L{400 if i % 2 else 412},{y}" stroke="{INK}" stroke-width="6" stroke-linecap="round"/>'
                  for i, y in enumerate(range(100, 330, 38)))
        + f'<path d="M454,92 L454,300" stroke="#fff" stroke-width="10" stroke-linecap="round" opacity="0.9"/>'
        + f'<path d="M352,318 L496,318" stroke="{RED}" stroke-width="8" stroke-linecap="round" stroke-dasharray="14 12"/>')
S['pegel'] = (tube + limb([P(cx, cy, s, 350, 110), (380, 300)]) + limb([P(cx, cy, s, 140, 120), (40, 310)])
              + sig(cx, cy, s, f=face(s, 'dot', 'wavy', dx=8, dy=7, brows='worried', blush=False))
              + drop(64, 112, 14) + drop(300, 96, 11)
              + text(256, 452, 'Poolpegel', 76, PE) + text(256, 520, 'niedrig…', 62, PE))

# 7 Gezahlt ✓ (money in: green)
s, cx, cy = 1.45, 248, 214
S['gezahlt'] = (limb([P(cx, cy, s, 140, 120), (40, 300)]) + sig(cx, cy, s, f=face(s, 'happy', 'grin'))
                + badge(420, 300, 74, GR, check(420, 300, 74))
                + sparkle(470, 160, 24) + sparkle(40, 110, 16) + sparkle(300, 46, 14)
                + text(240, 470, 'Gezahlt!', 92, GR))

# 8 Beleg hochladen: receipt in a camera frame, upload badge (money in: green)
rl = ''.join(f'<path d="M-62,{y} L{w},{y}" stroke="#B7C7CA" stroke-width="11" stroke-linecap="round"/>'
             for y, w in ((-40, 30), (-10, 62), (20, 10), (50, 50)))
receipt = ('<g transform="translate(240,300) rotate(-5) scale(0.88)">'
           f'<path d="M-96,-150 L96,-150 L96,150 L80,136 L64,150 L48,136 L32,150 L16,136 L0,150 L-16,136 L-32,150 L-48,136 L-64,150 L-80,136 L-96,150 Z" '
           f'fill="#fff" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
           f'{rl}<path d="M-62,92 L62,92" stroke="{INK}" stroke-width="6" stroke-dasharray="10 8"/>'
           f'<text x="62" y="128" font-size="34" {FONT} text-anchor="end" fill="{INK}">12,50 €</text></g>')
s, cx, cy = 0.9, 236, 128
cam = (f'<rect x="384" y="350" width="84" height="60" rx="14" fill="#fff"/>'
       f'<rect x="404" y="338" width="34" height="20" rx="6" fill="#fff"/>'
       f'<circle cx="426" cy="380" r="19" fill="{GR}"/><circle cx="426" cy="380" r="10" fill="#fff"/>')
S['beleg'] = (sig(cx, cy, s, f=face(s, 'dot', 'smile', dy=9, blush=False)) + receipt
              + f'<circle cx="150" cy="166" r="17" fill="{PE}" stroke="{INK}" stroke-width="{SW}"/><circle cx="330" cy="150" r="17" fill="{PE}" stroke="{INK}" stroke-width="{SW}"/>'
              + badge(426, 374, 66, GR, cam)
              + text(256, 506, 'Beleg hochladen', 60, GR))

# 9 Der Meier sagt nein: Meier cap, arms crossed, frowning
s, cx, cy = 1.3, 236, 236
cap = ('<g transform="translate(256,138) rotate(-6)">'
       f'<path d="M-70,8 Q-74,-50 0,-56 Q72,-58 76,4 Q4,18 -70,8 Z" fill="{PE}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
       f'<path d="M-18,8 Q60,4 104,22 Q110,34 92,34 Q30,24 -22,22 Z" fill="#0F7D71" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
       f'<circle cx="0" cy="-56" r="9" fill="{PE}" stroke="{INK}" stroke-width="6"/>'
       f'<path d="M-50,-14 Q0,-30 52,-16" fill="none" stroke="#fff" stroke-width="6" stroke-linecap="round" opacity="0.4"/></g>')
finger = ('<g transform="translate(452,150) rotate(-14)">'
          f'<rect x="-12" y="-104" width="24" height="96" rx="12" fill="{PE}" stroke="{INK}" stroke-width="{SW}"/>'
          f'<rect x="-30" y="-28" width="60" height="60" rx="22" fill="{PE}" stroke="{INK}" stroke-width="{SW}"/>'
          f'<rect x="-40" y="-6" width="56" height="22" rx="11" fill="{PE}" stroke="{INK}" stroke-width="{SW}"/></g>')
wag = (f'<path d="M408,52 Q396,80 404,106 M500,40 Q518,70 508,100" fill="none" stroke="{INK}" stroke-width="9" stroke-linecap="round"/>')
S['meier_nein'] = (limb([P(cx, cy, s, 140, 130), (60, 300)])
                   + limb([P(cx, cy, s, 350, 112), (440, 210), (452, 170)], hand=False)
                   + sig(cx, cy, s, f=face(s, 'dot', 'flat', dy=3, brows='angry', blush=False))
                   + cap.replace('translate(256,138) rotate(-6)', 'translate(300,128) rotate(10)') + finger + wag
                   + text(256, 410, 'Der Meier sagt', 56, PE) + text(256, 496, 'Nein!', 92, BL))

# 10 Kasse stimmt: on top of the Poolkasse, thumbs up
box = (f'<rect x="96" y="262" width="320" height="168" rx="22" fill="{PE}" stroke="{INK}" stroke-width="{SW}"/>'
       f'<path d="M96,316 L416,316" stroke="{INK}" stroke-width="{SW}"/>'
       f'<rect x="104" y="270" width="304" height="38" rx="14" fill="#2BB3A3"/>'
       f'<rect x="216" y="280" width="80" height="16" rx="8" fill="{INK}"/>'
       f'<rect x="226" y="346" width="60" height="58" rx="12" fill="{GOLD}" stroke="{INK}" stroke-width="7"/>'
       f'<circle cx="256" cy="368" r="8" fill="{INK}"/><path d="M256,372 L256,390" stroke="{INK}" stroke-width="7" stroke-linecap="round"/>'
       f'<path d="M126,340 L126,404" stroke="#fff" stroke-width="9" stroke-linecap="round" opacity="0.35"/>')
coins = ''.join(f'<ellipse cx="{x}" cy="{y}" rx="34" ry="12" fill="{GOLD}" stroke="{INK}" stroke-width="7"/>' for x, y in ((450, 420), (450, 404), (450, 388)))
coin_fly = (f'<g transform="translate(300,94) rotate(-20)"><ellipse cx="0" cy="0" rx="22" ry="26" fill="{GOLD}" stroke="{INK}" stroke-width="7"/>'
            f'<text x="0" y="11" font-size="30" {FONT} text-anchor="middle" fill="#B5861A">€</text></g>')
thumb = ('<g transform="translate(446,170)">'
         f'<rect x="-34" y="-20" width="68" height="62" rx="20" fill="{PE}" stroke="{INK}" stroke-width="{SW}"/>'
         f'<rect x="-30" y="-74" width="28" height="70" rx="14" fill="{PE}" stroke="{INK}" stroke-width="{SW}" transform="rotate(-8 -16 -20)"/>'
         f'<path d="M0,2 L28,2 M0,20 L28,20" stroke="{INK}" stroke-width="6" stroke-linecap="round"/></g>')
s, cx, cy = 1.0, 246, 196
S['kasse'] = (box + coins + limb([P(cx, cy, s, 350, 110), (424, 222)], hand=False) + limb([P(cx, cy, s, 140, 120), (92, 250)])
              + sig(cx, cy, s, f=face(s, 'happy', 'grin')) + thumb + coin_fly + sparkle(60, 150, 18)
              + text(256, 500, 'Kasse stimmt', 70, PE))

# 11 Noch eins? puppy eyes, empty mug (money out: blue)
s, cx, cy = 1.3, 210, 200
S['noch_eins'] = (limb([P(cx, cy, s, 350, 120), (392, 316)], hand=False)
                  + sig(cx, cy, s, f=face(s, 'puppy', 'pout', dy=-3, brows='worried'))
                  + mug(440, 318, 8, 1.1, full=False)
                  + f'<circle cx="396" cy="320" r="18" fill="{PE}" stroke="{INK}" stroke-width="{SW}"/>'
                  + drop(96, 300, 12)
                  + text(244, 466, 'Noch eins?', 86, BL))

# 12 Pool beigetreten: the pool welcomes a new member with an arm around it
s1, c1 = 1.25, (256, 206)
s2, c2 = 0.62, (256, 312)
heart = ('<g transform="translate(300,96) rotate(12)"><path d="M0,44 C-20,24 -46,18 -46,-6 C-46,-22 -34,-30 -22,-30 C-12,-30 -4,-24 0,-14 '
         'C4,-24 12,-30 22,-30 C34,-30 46,-22 46,-6 C46,18 20,24 0,44 Z" '
         f'fill="{RED}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
         '<ellipse cx="-24" cy="-10" rx="9" ry="6" fill="#fff" opacity="0.6" transform="rotate(-40 -24 -10)"/></g>')
S['beigetreten'] = (sig(*c1, s1, 0, face(s1, 'happy', 'grin'))
                    + sig(*c2, s2, -6, face(s2, 'dot', 'smile', dx=0, dy=-6))
                    + limb([P(*c1, s1, 140, 112), (84, 236), (104, 304), (184, 330)], w=26) + limb([P(*c1, s1, 350, 112), (428, 236), (408, 304), (328, 330)], w=26)
                    + heart.replace('translate(300,96)', 'translate(420,70)') + sparkle(90, 70, 18) + sparkle(470, 190, 12) + sparkle(40, 190, 13)
                    + text(256, 440, 'Pool', 70, PE) + text(256, 504, 'beigetreten', 62, PE))

# 13 bouncing ∞, no caption
s = 1.75
S['huepfen'] = (f'<path d="M150,446 Q256,470 362,446" fill="none" stroke="{INK}" stroke-width="11" stroke-linecap="round"/>'
                + ''.join(f'<path d="M{x1},{y1} L{x2},{y2}" stroke="{INK}" stroke-width="10" stroke-linecap="round"/>'
                          for x1, y1, x2, y2 in ((140, 410, 112, 392), (196, 390, 184, 366), (372, 410, 400, 392), (316, 390, 328, 366)))
                + f'<path d="M64,250 Q40,300 64,350 M448,250 Q472,300 448,350" fill="none" stroke="{INK}" stroke-width="9" stroke-linecap="round"/>'
                + sig(256, 210, s, -8, face(s, 'happy', 'grin'))
                + sparkle(46, 96, 26) + sparkle(470, 70, 20) + sparkle(490, 300, 14) + sparkle(20, 300, 14, BL))

# 14 logo on a Bierdeckel (signet and wordmark untouched, no outline)
logo = open(os.path.join(HERE, 'brand-logo.svg')).read()
logo_inner = re.search(r'</defs>(.*)</svg>', logo, re.S).group(1)
lw = 330
S['logo'] = (coaster(256, 256, 492, 0)
             + sig(256, 196, 1.42, outline=False)
             + f'<g transform="translate({256 - lw / 2},{338}) scale({lw / 1021.7:.4f}) translate(0,9.27)">{logo_inner}</g>')

if __name__ == '__main__':
    for k, v in S.items():
        with open(os.path.join(HERE, f'{k}.svg'), 'w') as f:
            f.write(svg(v))
    print(' '.join(S))
