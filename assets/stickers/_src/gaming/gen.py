#!/usr/bin/env python3
"""Generates the SVG sources of the `gaming` sticker pack (own original character: a golden retriever, "Hound",
drawn after the Houndsridge Studios logo).

The dog follows the logo: slim adult golden retriever in side profile, long snout with a black nose, small eye,
hanging ear, flowing fur drawn as layered tapered strands, flat amber vector shading (light / mid / shadow plus darker
strand lines) and a thin dark-brown outline instead of the thick near-black one of the other packs.
Run:  python3 gen.py   -> writes <key>.svg next to this file (base.svg is the reference pose).
The white sticker border and the shadow are added when rendering (see ../render.py).
"""
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))

# fur, after the logo
FL = '#F2C66B'      # light
FM = '#D9A441'      # mid
FD = '#B07A2A'      # shadow
FDD = '#8E5C1C'     # strand lines
LINE = '#5A3A14'    # thin outline of the dog (and the props)
LW = 4.5            # outline width of the dog
EYE = '#2B1A0B'
NOSE = '#231509'
MOUTH = '#6E2A1C'
TONGUE = '#EE8A86'
TONGUED = '#C9575F'
BLUSH = '#EE8E72'
TXT = '#2A211D'     # caption outline (same as the other packs)
INK = LINE          # props
SW = 6              # prop outline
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
FONT = "font-family=\"Avenir Next, Arial Rounded MT Bold, Arial, sans-serif\" font-weight=\"800\""


def f(v):
    return f'{v:.1f}'.rstrip('0').rstrip('.')


def ln(d, col=INK, w=8, cap='round', extra=''):
    return f'<path d="{d}" fill="none" stroke="{col}" stroke-width="{w}" stroke-linecap="{cap}" stroke-linejoin="round"{extra}/>'


def shape(d, fill, w=SW, extra='', col=INK):
    if not w:
        return f'<path d="{d}" fill="{fill}"{extra}/>'
    return f'<path d="{d}" fill="{fill}" stroke="{col}" stroke-width="{w}" stroke-linejoin="round"{extra}/>'


def fur(d, fill=FM, extra=''):
    return shape(d, fill, LW, extra, LINE)


def thick(d, w=30, col=FM, ow=LW):
    """A stick, strap or limb: thin outline, fill."""
    return ln(d, LINE, w + 2 * ow) + ln(d, col, w)


# ------------------------------------------------------------------ strands (the logo's flowing fur)
def strand(x0, y0, x1, y1, w, bend=0.18, col=FM, line=True):
    """Tapered fur strand: base centred on (x0,y0), width w, tip at (x1,y1), bowed sideways by bend * length."""
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy) or 1
    nx, ny = -dy / L, dx / L
    ax, ay = x0 + nx * w / 2, y0 + ny * w / 2
    bx, by = x0 - nx * w / 2, y0 - ny * w / 2
    mx, my = (x0 + x1) / 2 + nx * bend * L, (y0 + y1) / 2 + ny * bend * L
    d = (f'M{f(ax)},{f(ay)} Q{f(mx + nx * w / 4)},{f(my + ny * w / 4)} {f(x1)},{f(y1)} '
         f'Q{f(mx - nx * w / 4)},{f(my - ny * w / 4)} {f(bx)},{f(by)} Z')
    return fur(d, col) if line else shape(d, col, 0)


def fringe(pts, col=FM, line=True):
    """pts: (x, y, angle_deg, length, width[, bend]) -> strands hanging from (x, y) in direction angle."""
    s = ''
    for p in pts:
        x, y, a, L, w = p[:5]
        b = p[5] if len(p) > 5 else 0.15
        s += strand(x, y, x + L * math.cos(math.radians(a)), y + L * math.sin(math.radians(a)), w, b, col, line)
    return s


def hair(x0, y0, x1, y1, w=5, bend=0.15, col=FDD):
    """Darker strand line inside a fur area."""
    return strand(x0, y0, x1, y1, w, bend, col, False)


def locks(pts, k=0.2):
    """Path data through start, tip, valley, tip, ..., end: each (valley, tip, valley) becomes one soft, rounded lock
    (a single cubic through the tip, so the end is round, not pointed). A trailing end point is joined with a gentle
    curve. Assumes the current point is pts[0]; k bows the joining curve (sign = sweep direction)."""
    d = ''
    i = 1
    while i + 1 < len(pts):
        (ax, ay), (tx, ty), (bx, by) = pts[i - 1], pts[i], pts[i + 1]
        mx, my = (ax + bx) / 2, (ay + by) / 2
        vx, vy = (tx - mx) * 4 / 3, (ty - my) * 4 / 3
        # the lock leans with its tip: the leading side starts steeper, the trailing side drops off softly
        d += f' C{f(ax + vx * 0.85)},{f(ay + vy * 0.85)} {f(bx + vx * 1.15)},{f(by + vy * 1.15)} {f(bx)},{f(by)}'
        i += 2
    if i < len(pts):
        (ax, ay), (bx, by) = pts[i - 1], pts[i]
        cx, cy = (ax + bx) / 2 - (by - ay) * k * 0.5, (ay + by) / 2 + (bx - ax) * k * 0.5
        d += f' Q{f(cx)},{f(cy)} {f(bx)},{f(by)}'
    return d


def saw(p0, p1, n, depth, lean=0.2, side=1, k=0.1):
    """Feathered edge from p0 to p1: n pointed locks sticking out by depth (side flips the normal), tips leaning
    towards p0 (lean ~0.1) or p1 (lean ~0.9). Returns path data starting with M at p0."""
    (x0, y0), (x1, y1) = p0, p1
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy)
    nx, ny = -dy / L * side, dx / L * side
    pts = [p0]
    for i in range(n):
        t = (i + lean) / n
        dd = depth * (1.0 if i % 2 == 0 else 0.78)
        pts += [(x0 + dx * t + nx * dd, y0 + dy * t + ny * dd), (x0 + dx * (i + 1) / n, y0 + dy * (i + 1) / n)]
    return f'M{f(x0)},{f(y0)}' + locks(pts, k * (1 if lean < 0.5 else -1) * side)


def limb(x0, y0, w0, x1, y1, w1, col=FM):
    """Tapered limb from (x0,y0) to (x1,y1), round at both ends."""
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy) or 1
    ux, uy, nx, ny = dx / L, dy / L, -dy / L, dx / L
    a0 = (x0 + nx * w0 / 2, y0 + ny * w0 / 2)
    b0 = (x0 - nx * w0 / 2, y0 - ny * w0 / 2)
    a1 = (x1 + nx * w1 / 2, y1 + ny * w1 / 2)
    b1 = (x1 - nx * w1 / 2, y1 - ny * w1 / 2)
    c1 = (x1 + ux * w1 * 0.75, y1 + uy * w1 * 0.75)
    c0 = (x0 - ux * w0 * 0.75, y0 - uy * w0 * 0.75)
    P = lambda p: f'{f(p[0])},{f(p[1])}'
    return fur(f'M{P(a0)} L{P(a1)} Q{P(c1)} {P(b1)} L{P(b0)} Q{P(c0)} {P(a0)} Z', col)


def paw(x, y, rx=22, ry=11, rot=0, col=FM, toes=True):
    s = (f'<g transform="translate({f(x)},{f(y)}) rotate({rot})">'
         f'<ellipse cx="0" cy="0" rx="{rx}" ry="{ry}" fill="{col}" stroke="{LINE}" stroke-width="{LW}"/>')
    if toes:
        s += ln(f'M{f(rx * 0.35)},{f(-ry * 0.2)} L{f(rx * 0.75)},{f(-ry * 0.2)} M{f(rx * 0.1)},{f(ry * 0.35)} L{f(rx * 0.5)},{f(ry * 0.35)}', FDD, 3)
    return s + '</g>'


# ------------------------------------------------------------------ head (side profile, facing right, drawn around 0,0)
UP = ('M-60,-4 C-60,-34 -36,-52 0,-54 C22,-55 38,-50 50,-42 C64,-36 94,-32 118,-30 C128,-29 134,-24 133,-15 '
      'C132,-6 124,-1 114,1 C96,4 70,9 44,13 C40,26 20,40 -10,44 C-38,46 -60,28 -60,-4 Z')
JAW = 'M30,11 C60,9 92,5 112,3 C115,12 106,21 90,26 C68,32 44,35 24,35 Z'
HINGE = (34, 13)
FACE = ('M-22,-52 C-12,-54 -6,-54 0,-54 C22,-55 38,-50 50,-42 C64,-36 94,-32 118,-30 C128,-29 134,-24 133,-15 '
        'C132,-6 124,-1 114,1 C96,4 70,9 44,13 C42,20 38,26 32,30')
EAR = 'M-20,-44 C-6,-49 8,-42 9,-30 C10,-6 5,20 -4,38 C-10,50 -23,50 -26,40 C-31,20 -31,-12 -29,-30 C-28,-38 -25,-42 -20,-44 Z'
EARC = '#C8903A'


def rotp(x, y, a, cx, cy):
    r = math.radians(a)
    return (cx + (x - cx) * math.cos(r) - (y - cy) * math.sin(r), cy + (x - cx) * math.sin(r) + (y - cy) * math.cos(r))


def ear(mode='down'):
    tr = {'down': '', 'up': 'translate(2,-6) rotate(-14 -8 -42)', 'back': 'rotate(30 -8 -42)',
          'flat': 'rotate(62 -8 -42)', 'flop': 'rotate(-6 -8 -42)'}[mode]
    s = f'<g transform="{tr}">'
    s += fur('M-26,36' + locks([(-26, 36), (-22, 54), (-14, 46), (-6, 58), (-4, 44), (4, 50), (2, 30)], 0.2) + ' L-10,20 Z', EARC)
    s += fur(EAR, EARC)
    s += hair(-8, -38, -14, 40, 4, 0.06) + hair(-20, -30, -22, 30, 3.5, -0.04) + hair(2, -30, 0, 20, 3.5, 0.05)
    s += hair(-22, -40, -27, 0, 3, 0.1, FL)
    return s + '</g>'


def eye(kind='open'):
    x, y = 48, -34
    if kind == 'open':
        return (f'<ellipse cx="{x}" cy="{y}" rx="7" ry="8" fill="{EYE}"/>'
                f'<circle cx="{x + 2.5}" cy="{y - 3}" r="2.5" fill="#fff"/>')
    if kind == 'wide':
        return (f'<ellipse cx="{x}" cy="{y}" rx="10" ry="11" fill="#fff" stroke="{LINE}" stroke-width="3"/>'
                f'<circle cx="{x + 2}" cy="{y}" r="5.5" fill="{EYE}"/><circle cx="{x + 3.5}" cy="{y - 2}" r="1.8" fill="#fff"/>')
    if kind == 'puppy':
        return (f'<ellipse cx="{x}" cy="{y + 1}" rx="10" ry="11.5" fill="{EYE}"/>'
                f'<circle cx="{x + 3}" cy="{y - 3}" r="4" fill="#fff"/><circle cx="{x - 3}" cy="{y + 5}" r="2" fill="#fff"/>')
    if kind == 'happy':
        return ln(f'M{x - 9},{y + 3} Q{x},{y - 9} {x + 9},{y + 3}', EYE, 4.5)
    if kind == 'closed':
        return ln(f'M{x - 9},{y - 1} Q{x},{y + 8} {x + 9},{y - 1}', EYE, 4.5)
    if kind == 'angry':
        return (f'<path d="M{x - 8},{y - 6} L{x + 8},{y} Q{x + 7},{y + 8} {x},{y + 8} Q{x - 8},{y + 7} {x - 8},{y - 6} Z" fill="{EYE}"/>'
                f'<circle cx="{x + 2}" cy="{y + 2}" r="2" fill="#fff"/>')
    if kind in ('smug', 'tired'):
        lid = f'M{x - 10},{y - 2} L{x + 9},{y - 2}' if kind == 'smug' else f'M{x - 10},{y - 3} Q{x},{y - 1} {x + 9},{y - 3}'
        return (f'<path d="M{x - 8},{y - 2} L{x + 8},{y - 2} Q{x + 7},{y + 8} {x},{y + 8} Q{x - 7},{y + 8} {x - 8},{y - 2} Z" fill="{EYE}"/>'
                f'<circle cx="{x + 3}" cy="{y + 2}" r="1.8" fill="#fff"/>' + ln(lid, LINE, 3.5))
    raise ValueError(kind)


BROWS = {'norm': (34, -49, 62, -48, -0.12), 'up': (34, -52, 62, -54, -0.14), 'angry': (33, -54, 62, -40, 0.08),
         'sad': (33, -45, 62, -56, -0.05), 'smug': (34, -46, 62, -50, -0.1)}


def brow(kind='norm'):
    if kind == 'none':
        return ''
    x0, y0, x1, y1, b = BROWS[kind]
    return hair(x0, y0, x1, y1, 6.5, b, FDD)


def mouth(kind):
    """Returns (behind_jaw, jaw_angle, on_top)."""
    if kind == 'smile':
        return '', 0, ln('M114,1 C96,5 76,11 60,11 Q50,9 48,1', LINE, 4)
    if kind == 'flat':
        return '', 0, ln('M114,1 C96,4 74,9 52,11', LINE, 4)
    if kind == 'frown':
        return '', 0, ln('M114,1 C96,4 74,9 56,13 Q50,15 47,22', LINE, 4)
    if kind == 'smirk':
        return '', 0, ln('M114,1 C96,5 76,11 60,11 Q48,7 48,-4', LINE, 4)
    a = {'open': 22, 'tongue': 13, 'o': 15, 'grin': 10, 'snarl': 13, 'pant': 17}[kind]
    tip = rotp(112, 3, a, *HINGE)
    mid = rotp(80, 9, a, *HINGE)
    inside = (f'<path d="M{HINGE[0]},{HINGE[1]} L116,0 Q{f(tip[0] + 8)},{f(tip[1] - 4)} {f(tip[0])},{f(tip[1])} Z" '
              f'fill="{MOUTH}" stroke="{LINE}" stroke-width="{LW}" stroke-linejoin="round"/>')
    top = ''
    if kind == 'open':
        t0, t1 = rotp(56, 13, a, *HINGE), rotp(98, 11, a, *HINGE)
        inside += (f'<path d="M{f(t0[0])},{f(t0[1] - 2)} Q{f(mid[0])},{f(mid[1] - 14)} {f(t1[0])},{f(t1[1] - 2)} '
                   f'Q{f(mid[0])},{f(mid[1] + 2)} {f(t0[0])},{f(t0[1] - 2)} Z" fill="{TONGUE}"/>')
    if kind in ('tongue', 'pant'):   # tongue hanging out over the lower lip
        hx, hy = rotp(86, 12, a, *HINGE)
        L = 34 if kind == 'tongue' else 28
        top = (f'<path d="M{f(hx - 22)},{f(hy - 4)} Q{f(hx - 20)},{f(hy + L)} {f(hx - 4)},{f(hy + L + 2)} '
               f'Q{f(hx + 10)},{f(hy + L)} {f(hx + 14)},{f(hy - 6)} Z" fill="{TONGUE}" stroke="{LINE}" stroke-width="{LW}" stroke-linejoin="round"/>'
               + ln(f'M{f(hx - 3)},{f(hy + 4)} L{f(hx - 4)},{f(hy + L - 10)}', TONGUED, 3))
    if kind in ('grin', 'snarl'):
        inside += ''.join(shape(f'M{x},{y} L{x + 7},{y + 11} L{x + 13},{y - 1} Z', '#fff', 2.5, col=LINE)
                          for x, y in ((62, 8), (78, 5), (94, 2)))
        inside += ''.join(shape(f'M{f(x)},{f(y)} L{f(x + 7)},{f(y - 11)} L{f(x + 13)},{f(y)} Z', '#fff', 2.5, col=LINE)
                          for x, y in (rotp(66, 15, a, *HINGE), rotp(86, 12, a, *HINGE)))
        if kind == 'snarl':
            top = hair(72, -22, 96, -24, 4, -0.2) + hair(66, -13, 90, -15, 4, -0.2)
    return inside, a, top


def head(x, y, rot=0, s=1.0, eye_='open', mo='smile', br='norm', ears='down', blush=0.0, extra='', over='', under='', cid='hc'):
    behind, a, top = mouth(mo)
    jaw = (f'<g transform="rotate({a} {HINGE[0]} {HINGE[1]})">' + fur(JAW, FM)
           + f'<path d="M40,28 C60,28 84,24 102,17" fill="none" stroke="{FD}" stroke-width="5" stroke-linecap="round"/></g>')
    g = f'<g transform="translate({f(x)},{f(y)}) rotate({rot}) scale({s})">' + under
    # cheek ruff flowing out behind and under the head
    g += behind + jaw
    g += (f'<clipPath id="{cid}"><path d="{UP}"/></clipPath><path d="{UP}" fill="{FM}"/>'
          f'<g clip-path="url(#{cid})">'
          f'<path d="M-6,-46 C10,-50 40,-50 60,-40 C80,-35 110,-35 140,-35 L140,-70 L-10,-70 Z" fill="{FL}"/>'
          f'<path d="M0,40 C20,34 36,24 46,13 L60,60 Z" fill="{FD}" opacity="0.5"/>'
          + hair(64, -24, 106, -20, 4, 0.05, FD) + hair(4, 18, 36, 8, 5, 0.1, FD) + hair(-50, 4, -26, 26, 4, -0.1, FD) + '</g>'
          f'<path d="{FACE}" fill="none" stroke="{LINE}" stroke-width="{LW}" stroke-linecap="round" stroke-linejoin="round"/>')
    g += (f'<ellipse cx="127" cy="-20" rx="10" ry="8.5" fill="{NOSE}" transform="rotate(-10 127 -20)"/>'
          f'<ellipse cx="126" cy="-24" rx="4" ry="2" fill="#fff" opacity="0.55"/>')
    if blush:
        g += f'<ellipse cx="58" cy="-8" rx="11" ry="6" fill="{BLUSH}" opacity="{blush}"/>'
    g += top + eye(eye_) + brow(br) + ear(ears) + extra + over + '</g>'
    return g


# ------------------------------------------------------------------ sitting dog (side profile, facing right)
SIT = ('M322,80 C286,104 258,176 236,236 C214,280 160,308 132,350 C108,386 112,440 150,456 L332,456 '
       'C338,420 344,384 352,352 C378,322 394,282 388,242 C382,212 368,192 352,180 C344,140 340,100 322,80 Z')
THIGH = 'M138,340 C180,300 262,318 278,386 C286,430 264,454 232,456 L158,456 C126,452 116,394 138,340 Z'
HEAD_SIT = (330, 138, -14, 1.3)
MANE_SIT = ('M346,176 C380,190 402,222 404,262'
            + locks([(404, 262), (402, 336), (386, 306), (376, 358), (362, 322), (342, 352), (332, 300)], 0.14),
            ' C316,266 316,218 346,176 Z')


def mane(outer, close, hairs, col=FM):
    """Chest ruff: one shape ending in pointed locks, with light and dark strand lines inside. Only the outer edge
    (the part that is not inside the body) gets the outline."""
    s = shape(outer + close, col, 0) + ln(outer, LINE, LW)
    for i, (x0, y0, x1, y1) in enumerate(hairs):
        s += hair(x0, y0, x1, y1, 5 if i % 2 else 7, 0.08, FD if i % 2 == 0 else FL)
    return s
       # x, y, rot, scale of the head on the sitting body
SHOULDER = (354, 304)


def tail_floor():
    s = fur('M166,434 C120,444 72,434 34,424 C16,420 0,420 -14,426'
            + locks([(-14, 426), (-26, 468), (34, 454), (22, 496), (92, 464), (90, 498), (148, 468), (172, 470)], -0.13)
            + ' Z', FM)
    s += hair(146, 446, 34, 436, 6, 0.04, FD) + hair(130, 460, 50, 454, 5, -0.04, FD) + hair(150, 442, 70, 436, 5, 0.04, FL)
    return s


def tail_up():
    """Wagging plume raised behind the rump."""
    s = fur('M160,392 C140,374 124,340 118,304 C114,280 110,262 100,248'
            + locks([(100, 248), (54, 292), (88, 304), (50, 356), (86, 356), (70, 410), (104, 400), (130, 410)], 0.13)
            + ' Z', FM)
    s += hair(122, 394, 92, 300, 5, -0.05, FD)
    return s


def foreleg(x0, y0, x1, y1, col=FM, w0=44, w1=26, toes=True):
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy)
    ux, uy = dx / L, dy / L
    bx, by = -uy, ux
    if bx > 0:
        bx, by = -bx, -by
    P = lambda t, o: (x0 + dx * t + bx * o, y0 + dy * t + by * o)
    W = lambda t: (w0 + (w1 - w0) * t) / 2
    pts = [P(0.12, W(0.12) * 0.85)]
    for t in (0.22, 0.46):   # feathering on the back of the leg: two soft, long locks swept down
        tip = P(t + 0.12, W(t + 0.12) + 22)
        pts += [(tip[0] + ux * 34, tip[1] + uy * 34), P(t + 0.22, W(t + 0.22) * 0.85)]
    pts[-1] = P(0.72, W(0.72) * 0.85)
    e, b0 = P(0.72, 0), P(0.12, 0)
    s = fur(f'M{f(pts[0][0])},{f(pts[0][1])}' + locks(pts, 0.2 if by < 0 else -0.2) + f' L{f(e[0])},{f(e[1])} L{f(b0[0])},{f(b0[1])} Z', col)
    s += limb(x0, y0, w0, x1, y1, w1, col)
    s += hair(x0 + dx * 0.25 + 6, y0 + dy * 0.25, x0 + dx * 0.7 + 3, y0 + dy * 0.7, 4, 0.05, FD)
    a = math.degrees(math.atan2(dy, dx))
    if abs(a - 90) < 30:   # standing on the ground: paw points forward
        s += paw(x1 + 12, y1 + 6, 25, 11, 0, col, toes)
    else:                  # raised paw, bent down a little
        s += paw(x1 + ux * 8, y1 + uy * 8, 22, 15, a + 30, col, toes)
    return s


def dog_sit(hd, front='', back='', raise_=None, raise_far=None, tail='floor', over_body='', paw_over_head=False):
    """raise_ = (x, y) of the near front paw when lifted, raise_far likewise for the far one."""
    s = back
    s += tail_floor() if tail == 'floor' else tail_up() if tail == 'up' else (tail or '')
    sx, sy = SHOULDER
    s += foreleg(sx - 24, sy + 10, *(raise_far or (sx - 30, 444)), FD, 36, 22)
    s += f'<clipPath id="bc"><path d="{SIT}"/></clipPath><path d="{SIT}" fill="{FM}"/>'
    s += (f'<g clip-path="url(#bc)">'
          f'<path d="M300,96 C270,130 250,190 234,230 C212,276 156,306 126,350 L60,360 L60,96 Z" fill="{FL}"/>'
          f'<path d="M180,470 C240,420 300,410 400,420 L400,480 Z" fill="{FD}" opacity="0.6"/>'
          + hair(286, 150, 246, 236, 6, 0.08, FD) + hair(240, 236, 190, 300, 5, 0.06, FD) + hair(318, 200, 312, 270, 5, -0.1, FD)
          + '</g>' + f'<path d="{SIT}" fill="none" stroke="{LINE}" stroke-width="{LW}" stroke-linejoin="round"/>')
    s += paw(262, 449, 34, 11, 0, FM)
    s += fur('M156,352' + locks([(156, 352), (110, 394), (140, 402), (104, 448), (150, 448)], 0.13) + ' Z', FM)
    s += shape(THIGH, FM, 0) + ln('M210,312 C246,320 272,346 278,386 C286,430 264,454 232,456', LINE, LW)
    s += ln('M138,340 C150,326 170,316 196,312', FD, 5) + f'<path d="M150,344 C186,318 242,330 258,370" fill="none" stroke="{FL}" stroke-width="11" stroke-linecap="round"/>'
    s += hair(176, 384, 244, 424, 5, -0.1, FD) + hair(166, 414, 222, 442, 5, -0.1, FD)
    s += over_body
    leg = foreleg(sx, sy, *(raise_ or (sx + 2, 444)), FM)
    s += leg if not raise_ else ''
    s += mane(*MANE_SIT, ((346, 198, 362, 300), (364, 226, 384, 330), (332, 214, 340, 320), (380, 240, 394, 300)))
    s += leg if raise_ and not paw_over_head else ''
    s += hd + (leg if paw_over_head else '') + front
    return s


def head_sit(**kw):
    x, y, r, sc = HEAD_SIT
    kw.setdefault('rot', r)
    kw.setdefault('s', sc)
    return head(kw.pop('x', x), kw.pop('y', y), **kw)


# ------------------------------------------------------------------ lying dog (the logo pose), drawn in logo units
LIE_K, LIE_DX, LIE_DY = 0.6, 0, 40     # logo px -> sticker canvas
# body traced after the logo: the back rises in one line from the low rump up to the nape, deep chest
LIE_UP = ('M640,36 C616,92 600,136 560,160 C500,190 420,210 350,226 C292,240 252,262 238,298 C228,330 238,366 272,374 '
          'L330,374 C400,352 520,340 600,330 C650,322 690,300 712,260 C736,214 738,150 718,96 C708,64 680,36 640,36 Z')
# head lowered onto the front paws
LIE_DOWN = ('M600,150 C540,184 420,210 350,226 C292,240 252,262 238,298 C228,330 238,366 272,374 L330,374 '
            'C420,370 560,372 680,370 C730,368 760,350 760,320 C760,280 730,236 690,206 C660,180 630,160 600,150 Z')


def lie_xy(x, y):
    """Logo units -> sticker canvas."""
    return x * LIE_K + LIE_DX, y * LIE_K + LIE_DY


def fir(x, base, h, light=FL, mid=FM, dark=FD):
    """Slim stylised fir like in the logo: three drooping tiers, sunlit left half, shaded right half, short trunk."""
    w = h * 0.25
    tr = h * 0.2
    s = fur(f'M{x - 5},{base - tr - 10} L{x + 5},{base - tr - 10} L{x + 6},{base} L{x - 6},{base} Z', FD)
    for t, b, ww in ((base - h, base - tr - h * 0.5, w * 0.62), (base - h * 0.74, base - tr - h * 0.24, w * 0.82),
                     (base - h * 0.5, base - tr, w)):
        d = f'M{x},{t:.0f} C{x + ww * 0.3:.0f},{t + (b - t) * 0.4:.0f} {x + ww * 0.7:.0f},{b - 10:.0f} {x + ww:.0f},{b:.0f} ' \
            f'Q{x + ww * 0.5:.0f},{b - 4:.0f} {x},{b + 4:.0f} Q{x - ww * 0.5:.0f},{b - 4:.0f} {x - ww:.0f},{b:.0f} ' \
            f'C{x - ww * 0.7:.0f},{b - 10:.0f} {x - ww * 0.3:.0f},{t + (b - t) * 0.4:.0f} {x},{t:.0f} Z'
        s += fur(d, mid)
        s += shape(f'M{x + 2},{t + 8:.0f} C{x + ww * 0.3:.0f},{t + (b - t) * 0.45:.0f} {x + ww * 0.6:.0f},{b - 10:.0f} {x + ww - 5:.0f},{b - 2:.0f} '
                   f'Q{x + ww * 0.5:.0f},{b - 5:.0f} {x + 2},{b + 2:.0f} Z', dark, 0, ' opacity="0.7"')
        s += hair(x - 3, t + 14, x - ww * 0.6, b - 6, 4, 0.08, light)
    return s


def dog_lie(hk=None, back='', front='', trees=False, down=False, paws=True, front_logo=''):
    """Lying dog after the logo. hk: head kwargs in logo units (x, y, rot, s, ...). back/front: canvas units."""
    global LW
    lw0, LW = LW, LW / LIE_K
    s = ''
    if trees:   # three firs standing behind the back, as in the logo
        s += fir(244, 280, 160) + fir(330, 260, 215) + fir(414, 240, 142)
    # long feathered tail sweeping down to the left, feathering underneath swept towards the tip
    s += fur(saw((252, 350), (8, 404), 3, 36, 0.8, -1, 0.16) + ' C90,344 180,290 262,256 Z', FM)
    s += hair(240, 282, 50, 388, 7, 0.03, FD) + hair(246, 296, 110, 376, 6, 0.02, FL)
    # far front leg (shade), stretched forward
    if paws:
        s += limb(650, 300, 54, 826, 344, 30, FD) + paw(846, 348, 40, 13, 8, FD)
    # belly feathering, swept backwards
    s += fur(saw((326, 372), (612, 330), 2, 13, 0.3, 1, 0.16) + ' L600,310 L320,350 Z', FM)
    body = LIE_DOWN if down else LIE_UP
    s += f'<clipPath id="lc"><path d="{body}"/></clipPath><path d="{body}" fill="{FM}"/>'
    s += (f'<g clip-path="url(#lc)">'
          f'<path d="M230,300 C270,250 360,232 450,214 C520,198 566,172 590,140 C600,120 598,100 590,60 L200,60 Z" fill="{FL}"/>'
          f'<path d="M250,400 C340,340 480,320 640,320 L720,400 Z" fill="{FD}" opacity="0.6"/>'
          + hair(560, 190, 430, 226, 8, 0.05, FD) + hair(500, 246, 390, 270, 7, 0.05, FD) + hair(560, 290, 450, 306, 6, 0.05, FD)
          + hair(600, 170, 590, 250, 6, -0.1, FD)
          + '</g>' + f'<path d="{body}" fill="none" stroke="{LINE}" stroke-width="{LW}" stroke-linejoin="round"/>')
    # haunch, the hind paw stretched back as in the logo
    s += limb(290, 350, 40, 200, 370, 26, FM) + paw(186, 370, 34, 12, 180, FM)
    s += shape('M258,300 C276,252 356,238 420,262 C462,280 470,330 440,368 L300,376 C262,372 248,340 258,300 Z', FM, 0)
    s += ln('M300,376 C262,372 248,340 258,300 C266,278 286,264 316,254', LINE, LW) + ln('M330,250 C370,244 400,252 420,262 C450,278 462,310 452,344', FD, 6)
    s += f'<path d="M276,284 C310,256 370,252 410,268" fill="none" stroke="{FL}" stroke-width="16" stroke-linecap="round"/>'
    s += hair(300, 310, 420, 340, 8, -0.1, FD) + hair(290, 340, 380, 362, 6, -0.08, FD)
    if paws:   # near front leg, stretched forward, feathering underneath
        s += fur(saw((598, 348), (730, 370), 2, 22, 0.25, 1, 0.16) + ' L720,340 L600,330 Z', FM)
        s += limb(600, 326, 60, 830, 366, 34, FM) + paw(852, 370, 42, 14, 6, FM)
        s += hair(650, 338, 790, 360, 6, 0.03, FD)
    if not down:   # chest mane over the top of the legs
        s += mane('M718,96 C746,150 750,214 732,262 ' + saw((732, 262), (640, 290), 3, 36, 0.75, -1, 0.18)[1:].split(' ', 1)[1],
                  ' C620,240 650,150 718,96 Z', ((690, 130, 706, 250), (716, 160, 726, 290), (664, 170, 672, 280), (730, 200, 730, 250)))
    s += front_logo
    if hk:
        s += head(**hk)
    LW = lw0
    return back + f'<g transform="translate({LIE_DX},{LIE_DY}) scale({LIE_K})">' + s + '</g>' + front


LIE_HEAD = dict(x=680, y=58, rot=-16, s=1.36)


# ------------------------------------------------------------------ props
def text(x, y, s, size, fill, stroke=TXT, sw=10, anchor='middle', rot=0, extra=''):
    tr = f' transform="rotate({rot} {x} {y})"' if rot else ''
    return (f'<text x="{x}" y="{y}" font-size="{size}" {FONT} text-anchor="{anchor}" fill="{fill}" stroke="{stroke}" '
            f'stroke-width="{sw}" stroke-linejoin="round" paint-order="stroke"{tr}{extra}>{s}</text>')


def sparkle(x, y, r, col=GOLD):
    k = r * 0.28
    d = (f'M{x},{y - r} Q{x + k},{y - k} {x + r},{y} Q{x + k},{y + k} {x},{y + r} '
         f'Q{x - k},{y + k} {x - r},{y} Q{x - k},{y - k} {x},{y - r} Z')
    return f'<path d="{d}" fill="{col}" stroke="{INK}" stroke-width="4.5" stroke-linejoin="round"/>'


def star(x, y, r, col=GOLD, rot=0, w=4.5, pts=5, inner=0.45):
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
    s += ''.join(f'<polygon points="{P(fc)}" fill="{c}"/>' for fc, c in faces)
    s += ''.join(f'<polygon points="{P(fc)}" fill="none" stroke="{INK}" stroke-width="{max(2.5, R * 0.035):.1f}" stroke-linejoin="round"/>' for fc, _ in faces)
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


def chest(x, y, s=1.0, open_=False, coins=True):
    o = f'<g transform="translate({x},{y}) scale({s})">'
    if open_:
        o += shape('M-92,-30 L-80,-112 Q0,-140 80,-112 L92,-30 Z', WOODD)
        o += shape('M-70,-44 L-62,-100 Q0,-120 62,-100 L70,-44 Z', '#5E3A1E', 0)
    if coins:
        o += f'<path d="M-84,-24 Q-60,-74 -10,-70 Q40,-86 84,-24 Z" fill="{GOLD}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
        o += ''.join(f'<ellipse cx="{cx}" cy="{cy}" rx="14" ry="9" fill="#FFE08A" stroke="{INK}" stroke-width="3.5"/>'
                     for cx, cy in ((-46, -44), (-14, -58), (22, -54), (52, -38), (4, -36)))
        o += sparkle(-30, -84, 12, '#fff') + sparkle(40, -76, 9, '#fff')
    o += shape('M-96,-30 L96,-30 L90,60 Q88,72 76,72 L-76,72 Q-88,72 -90,60 Z', WOOD)
    o += f'<rect x="-96" y="-30" width="192" height="22" fill="{WOODD}" stroke="{INK}" stroke-width="5"/>'
    o += shape('M-58,-30 L-54,72 L-38,72 L-42,-30 Z', STEEL, 4.5) + shape('M58,-30 L54,72 L38,72 L42,-30 Z', STEEL, 4.5)
    o += shape('M-16,-12 L16,-12 L16,22 Q0,32 -16,22 Z', GOLD, 4.5) + f'<circle cx="0" cy="6" r="4" fill="{INK}"/>'
    return o + '</g>'


def coin(x, y, r=18, rot=0):
    return (f'<g transform="rotate({rot} {x} {y})"><ellipse cx="{x}" cy="{y}" rx="{r}" ry="{r * 0.8:.0f}" fill="{GOLD}" stroke="{INK}" stroke-width="4.5"/>'
            f'<ellipse cx="{x}" cy="{y}" rx="{r * 0.55:.0f}" ry="{r * 0.42:.0f}" fill="none" stroke="#C99A1E" stroke-width="3.5"/></g>')


def zzz(x, y):
    return text(x, y, 'Z', 70, '#fff', rot=-10) + text(x + 58, y - 52, 'z', 54, '#fff', rot=-10) + text(x + 100, y - 96, 'z', 40, '#fff', rot=-10)


def drop(x, y, s=1.0, col='#8FD3F4'):
    return (f'<path d="M{x},{y} Q{x - 16 * s},{y + 26 * s} {x},{y + 34 * s} Q{x + 16 * s},{y + 26 * s} {x},{y} Z" '
            f'fill="{col}" stroke="{INK}" stroke-width="4.5" stroke-linejoin="round"/>')


def anger(x, y, s=1.6):
    return (f'<g transform="translate({x},{y}) scale({s})">'
            + ln('M-22,-6 Q-6,-6 -6,-22 M6,-22 Q6,-6 22,-6 M22,6 Q6,6 6,22 M-6,22 Q-6,6 -22,6', RED, 8) + '</g>')


def motion(*segs, col=INK, w=6):
    return ''.join(ln(d, col, w) for d in segs)


def svg(inner, vb='-50 -50 612 712', defs=''):
    return f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="{vb}" width="512" height="512">{defs}{inner}</svg>\n'


S = {}
S['base'] = dog_sit(head_sit())

# ---------------------------------------------------------------- poses
# Avatar: lying like the Houndsridge logo, head up, three firs behind the back
S['lying'] = dog_lie(dict(LIE_HEAD, eye_='open', mo='smile'), trees=True)

# Nat 20!
S['nat20'] = (dog_sit(head_sit(eye_='happy', mo='open', br='up', ears='up', rot=-24, blush=0.5), raise_=(426, 226), tail='up')
              + d20(490, 272, 74, '20', rot=-8) + sparkle(520, 170, 18) + sparkle(250, 40, 16) + sparkle(60, 200, 14)
              + text(256, 540, 'Nat 20!', 100, GOLD))

# Nat 1… (paw over the eyes)
S['nat1'] = (dog_sit(head_sit(eye_='closed', mo='frown', br='sad', ears='back', rot=18, y=160), raise_=(394, 140), paw_over_head=True)
             + d20(452, 392, 62, '1', rot=12)
             + motion('M232,70 Q212,94 232,118', 'M204,84 Q190,98 204,112', col='#9AA3AD')
             + text(256, 540, 'Nat 1…', 100, '#fff'))

# Würfelt Initiative!
S['initiative'] = (dog_sit(head_sit(eye_='open', mo='open', br='up', ears='up', rot=-26), raise_=(428, 220))
                   + motion('M392,116 Q384,86 392,62', 'M366,126 Q352,100 356,76', 'M420,120 Q420,96 432,80')
                   + d20(384, -4, 64, '17', rot=24) + sparkle(330, 30, 14) + sparkle(80, 160, 14)
                   + text(256, 520, 'Würfelt', 62, '#fff') + text(256, 594, 'Initiative!', 86, GOLD))

# Zauberer
HAT, HATD = '#4A63C9', '#36489A'
hat = ('<g transform="translate(-6,-46) rotate(-8)">'
       + shape('M-58,0 C-44,-50 -20,-100 -70,-150 C-10,-140 30,-80 54,0 Z', HAT)
       + shape('M-56,-4 Q0,-18 54,-4 L50,-24 Q0,-36 -50,-24 Z', GOLD, 4.5)
       + f'<ellipse cx="0" cy="2" rx="96" ry="18" fill="{HATD}" stroke="{INK}" stroke-width="{SW}"/>'
       + star(-8, -60, 12, GOLD, 10, 4) + star(-30, -104, 8, GOLD, -8, 4) + sparkle(18, -40, 7, '#fff') + '</g>')
staff = (thick('M424,470 L444,110', 14, WOOD) + f'<circle cx="446" cy="84" r="28" fill="#9FE3FF" stroke="{INK}" stroke-width="{SW}"/>'
         + f'<circle cx="438" cy="74" r="8" fill="#fff"/>' + ln('M416,64 Q446,40 476,64', INK, 6))
S['wizard'] = (staff + dog_sit(head_sit(eye_='open', mo='smirk', br='smug', over=hat), raise_=(424, 266))
               + sparkle(500, 40, 20, '#9FE3FF') + sparkle(40, 180, 16, '#9FE3FF') + sparkle(500, 200, 14, '#9FE3FF')
               + sparkle(80, 90, 12, GOLD))

# Ritter
helmet = ('<g transform="translate(-4,-6)">'
          + shape('M-66,-10 C-70,-80 30,-92 62,-48 L56,-30 Q0,-42 -66,-10 Z', STEEL)
          + ln('M-60,-16 Q0,-44 58,-36', STEELD, 6) + ln('M-40,-60 Q-52,-44 -56,-28', '#fff', 5, extra=' opacity="0.7"')
          + shape('M-10,-74 C-30,-120 -80,-136 -120,-110 C-80,-106 -50,-90 -34,-62 Z', RED) + ln('M-24,-80 C-44,-106 -70,-116 -100,-112', '#B8323A', 4)
          + '</g>')
shield = ('<g transform="translate(276,368)">'
          + shape('M-66,-76 L66,-76 L66,0 C66,46 30,74 0,90 C-30,74 -66,46 -66,0 Z', '#3E78C9')
          + ln('M-50,-60 L50,-60 L50,0 C50,36 24,58 0,70 C-24,58 -50,36 -50,0 Z', GOLD, 5)
          + paw(0, 4, 20, 14, -90, GOLD, False) + '</g>')
sword = '<g transform="translate(18,0)">' + (shape('M408,272 L430,40 L444,26 L450,44 L428,274 Z', STEEL) + ln('M432,190 L440,60', '#fff', 4)
         + shape('M388,268 L452,276 L450,290 L386,282 Z', GOLD, 4.5) + thick('M420,286 L418,318', 12, WOODD)) + '</g>'
S['knight'] = (dog_sit(head_sit(eye_='open', mo='smile', br='angry', over=helmet), raise_=(432, 300),
                                        back=sword, front=shield) + sparkle(500, 160, 16) + sparkle(60, 120, 14))

# Mimic beißt in den Schwanz (tail stretched left into the chest's mouth)
mim_in = shape('M-36,376 L-26,290 Q46,256 118,290 L126,376 Z', '#5A1E1E')
mim_box = (shape('M-36,372 L126,372 L120,458 Q118,468 106,468 L-18,468 Q-30,468 -32,458 Z', WOOD)
           + f'<rect x="-36" y="372" width="162" height="18" fill="{WOODD}" stroke="{INK}" stroke-width="5"/>'
           + shape('M-6,372 L-2,468 L12,468 L8,372 Z', STEEL, 4.5) + shape('M96,372 L92,468 L78,468 L82,372 Z', STEEL, 4.5)
           + ''.join(shape(f'M{x},374 L{x + 9},348 L{x + 18},374 Z', '#fff', 3.5) for x in range(-26, 114, 24)))
mim_lid = (shape('M-30,312 L-22,256 Q46,222 114,256 L122,312 Q46,294 -30,312 Z', WOOD)
           + ''.join(shape(f'M{x},306 L{x + 9},334 L{x + 18},304 Z', '#fff', 3.5) for x in range(-20, 110, 24))
           + f'<ellipse cx="46" cy="268" rx="22" ry="15" fill="#FFE08A" stroke="{INK}" stroke-width="4.5"/>'
           + f'<ellipse cx="46" cy="268" rx="5" ry="12" fill="{INK}"/>' + ln('M20,246 L72,252', INK, 6))
mim_tail = (fringe([(150, 404, 170, 24, 12), (122, 396, 176, 24, 12)], FM)
            + fur('M160,380 C130,376 110,372 90,368 L92,398 C110,400 136,404 160,408 Z', FM))
S['mimic'] = (mim_in + mim_tail + mim_lid + mim_box
              + dog_sit(head_sit(eye_='wide', mo='o', br='up', ears='up', rot=-8), tail=None)
              + motion('M140,330 L110,312', 'M150,300 L128,270') + drop(270, 96, 1.0)
              + text(420, 60, '!', 110, RED, rot=10) + text(256, 540, 'Mimic!', 92, RED))

# Ich will das looten
S['loot'] = ('<g transform="translate(-70,-10)">' + dog_sit(head_sit(eye_='puppy', mo='tongue', br='up', blush=0.6, rot=8, y=160)) + '</g>'
             + chest(372, 404, 1.0, True) + paw(312, 360, 22, 12, -20, FM) + paw(296, 366, 22, 12, -10, FD)
             + coin(500, 250, 18, -20) + coin(470, 160, 16, 25) + coin(40, 120, 16, 10)
             + sparkle(470, 80, 20) + sparkle(250, 50, 16) + sparkle(520, 330, 14)
             + text(256, 540, 'Ich will', 64, '#fff') + text(256, 608, 'das looten!', 76, GOLD))

# Der Spielleiter lächelt…
GMS, GMSD = '#A94A4A', '#7E3434'
screen = (shape('M156,292 L60,312 L60,452 L156,462 Z', GMSD) + shape('M356,292 L452,312 L452,452 L356,462 Z', GMSD)
          + shape('M150,288 L362,288 L362,466 L150,466 Z', GMS)
          + ln('M170,308 L342,308 L342,446 L170,446 Z', GOLD, 4.5)
          + ln('M78,330 L140,318 M78,356 L140,348 M78,382 L140,378 M372,318 L434,330 M372,348 L434,356 M372,378 L434,382', '#E8C9C9', 5)
          + d20(256, 378, 48, '?', col='#D4A23A', dark='#A87A22', light='#F2CF74'))
gm_neck = fur('M150,300 C150,230 170,170 210,140 L260,190 C280,230 290,270 286,300 Z', FM)
S['gm'] = (gm_neck + head(226, 214, -8, 1.6, 'smug', 'grin', 'smug') + screen
           + paw(206, 290, 26, 12, 0, FM) + paw(318, 290, 26, 12, 0, FM)
           + sparkle(470, 140, 16, '#fff') + sparkle(56, 170, 12, '#fff')
           + text(256, 540, 'Der Spielleiter', 58, '#fff') + text(256, 606, 'lächelt…', 70, GOLD))

# Kritischer Treffer
crit_sword = ('<g transform="translate(22,8) rotate(40 404 280)">' + shape('M398,272 L412,70 L424,54 L432,72 L416,274 Z', STEEL) + ln('M414,200 L422,90', '#fff', 4)
              + shape('M376,266 L440,272 L438,286 L374,280 Z', GOLD, 4.5) + thick('M408,284 L406,314', 12, WOODD) + '</g>')
S['crit'] = (burst(150, 96, 104, 62, 12, GOLD) + text(150, 114, 'KRIT!', 50, RED, TXT, 8, rot=-12)
             + dog_sit(head_sit(eye_='angry', mo='snarl', br='angry', ears='back'), raise_=(424, 286), front=crit_sword)
             + motion('M520,150 Q548,190 540,240', 'M500,120 Q520,140 524,160')
             + text(256, 540, 'Kritischer', 72, '#fff') + text(256, 612, 'Treffer!', 84, GOLD))

# Rasten? (lying at the campfire, marshmallow on a stick)
fire = ('<g transform="translate(486,312) scale(0.8)">'
        + shape('M-80,20 L60,-14 L72,8 L-70,42 Z', WOOD, 5) + shape('M80,20 L-60,-14 L-72,8 L70,42 Z', WOODD, 5)
        + shape('M0,-150 C30,-110 70,-80 56,-30 C50,-6 24,4 0,4 C-24,4 -50,-6 -56,-30 C-66,-70 -30,-90 -18,-120 C-12,-100 -4,-96 0,-150 Z', '#F28A2E')
        + shape('M0,-86 C18,-64 34,-46 28,-22 C24,-8 12,-2 0,-2 C-12,-2 -26,-8 -28,-22 C-32,-46 -10,-58 0,-86 Z', GOLD, 4.5) + '</g>')
moon = shape('M90,20 C50,30 40,90 80,110 C40,120 0,80 14,40 C24,10 60,0 90,20 Z', '#FFE9A8', 4.5)
stick = ln('M430,330 L470,196', WOODD, 7) + f'<rect x="458" y="170" width="28" height="26" rx="8" fill="#fff" stroke="{INK}" stroke-width="4.5" transform="rotate(-20 472 183)"/>'
S['rest'] = (moon + star(150, 40, 10, '#fff', 0, 4) + star(30, 160, 8, '#fff', 0, 4)
             + '<g transform="translate(-76,60)">' + dog_lie(dict(LIE_HEAD, rot=-8, eye_='happy', mo='pant', blush=0.5)) + '</g>'
             + stick + fire + text(256, 440, 'Rasten?', 96, '#fff'))

# GG (controller held up in the raised paw)
S['gg'] = (dog_sit(head_sit(eye_='happy', mo='tongue', br='up', blush=0.5), raise_=(426, 238),
                   front=controller(470, 206, 0.9, -20))
           + sparkle(500, 90, 20) + sparkle(64, 140, 16) + text(256, 540, 'GG', 140, GOLD))

# AFK (asleep with the head on the paws and the headset)
HS_AFK = ('<g transform="translate(-6,6)">' + ln('M-60,10 C-70,-80 70,-80 60,10', LINE, 18 + 2 * 4.5) + ln('M-60,10 C-70,-80 70,-80 60,10', '#3B3F4A', 18)
      + ''.join(f'<rect x="{x - 22}" y="-6" width="44" height="40" rx="14" fill="#3B3F4A" stroke="{INK}" stroke-width="{SW}"/>'
                f'<rect x="{x - 14}" y="4" width="28" height="12" rx="6" fill="{BLUE}"/>' for x in (-60, 60)) + '</g>')
HS_AFK = ''
HS_AFK = (ln('M680,372 C670,170 900,170 892,372', LINE, 34 + 15) + ln('M680,372 C670,170 900,170 892,372', '#3B3F4A', 34)
          + ''.join(f'<rect x="{x - 36}" y="330" width="72" height="62" rx="24" fill="#3B3F4A" stroke="{LINE}" stroke-width="10"/>'
                    f'<rect x="{x - 22}" y="348" width="44" height="20" rx="10" fill="{BLUE}"/>' for x in (680, 892)))
S['afk'] = (dog_lie(dict(x=750, y=282, rot=8, s=1.45, eye_='closed', mo='smile', br='none', ears='flop'), down=True, front_logo=HS_AFK)
            + zzz(400, 150)
            + text(256, 400, 'AFK', 120, BLUE))

# Lag!
dog = dog_sit(head_sit(eye_='wide', mo='o', br='up'))
glitch_defs = ('<defs><g id="dog">' + dog + '</g>'
               '<filter id="fc"><feFlood flood-color="#26D9E8"/><feComposite in2="SourceAlpha" operator="in"/></filter>'
               '<filter id="fm"><feFlood flood-color="#F2479B"/><feComposite in2="SourceAlpha" operator="in"/></filter>'
               '<clipPath id="g1"><rect x="-60" y="130" width="640" height="34"/></clipPath>'
               '<clipPath id="g2"><rect x="-60" y="290" width="640" height="26"/></clipPath>'
               '<clipPath id="g3"><rect x="-60" y="400" width="640" height="18"/></clipPath></defs>')
LAG = ('<g transform="translate(-16,0)" filter="url(#fc)" opacity="0.9"><use href="#dog" xlink:href="#dog"/></g>'
       '<g transform="translate(16,0)" filter="url(#fm)" opacity="0.9"><use href="#dog" xlink:href="#dog"/></g>'
       '<use href="#dog" xlink:href="#dog"/>'
       '<g clip-path="url(#g1)"><g transform="translate(26,0)"><use href="#dog" xlink:href="#dog"/></g></g>'
       '<g clip-path="url(#g2)"><g transform="translate(-30,0)"><use href="#dog" xlink:href="#dog"/></g></g>'
       '<g clip-path="url(#g3)"><g transform="translate(20,0)"><use href="#dog" xlink:href="#dog"/></g></g>'
       + ''.join(f'<rect x="{x}" y="{y}" width="{w}" height="{w}" fill="{c}" stroke="{INK}" stroke-width="4"/>'
                 for x, y, w, c in ((40, 90, 26, '#26D9E8'), (70, 60, 16, '#F2479B'), (480, 220, 30, '#F2479B'), (500, 180, 16, '#26D9E8'),
                                    (30, 300, 18, '#9AA3AD'), (470, 330, 22, '#26D9E8'), (200, 40, 14, '#9AA3AD')))
       + text(244, 540, 'Lag!', 116, '#26D9E8', '#26D9E8', 0) + text(268, 540, 'Lag!', 116, '#F2479B', '#F2479B', 0)
       + text(256, 540, 'Lag!', 116, '#fff'))
S['lag'] = (glitch_defs, LAG)

# Noch eine Runde? (lying, controller between the paws, puppy eyes)
S['one_more'] = (dog_sit(head_sit(eye_='puppy', mo='smile', br='sad', ears='back', blush=0.6, rot=4, y=144), raise_=(424, 296),
                         front=controller(468, 300, 0.85, -8))
                 + sparkle(500, 120, 16) + sparkle(60, 160, 14) + text(500, 60, '?', 80, '#fff', rot=12)
                 + text(256, 540, 'Noch eine', 70, '#fff') + text(256, 612, 'Runde?', 86, GOLD))

# Respawn…
g = dog_sit(head_sit(eye_='closed', mo='smile', br='norm'), tail='up')
for a, b in ((FD, '#B4C6DA'), (FL, '#F6FAFE'), (FM, '#DCE8F4'), (FDD, '#9AB0C8'), (LINE, '#6F86A0')):
    g = g.replace(a, b)
S['respawn'] = (f'<g opacity="0.92">{g}</g>'
                + f'<ellipse cx="318" cy="56" rx="62" ry="16" fill="none" stroke="{INK}" stroke-width="{14 + 9}" transform="rotate(-15 318 56)"/>'
                  f'<ellipse cx="318" cy="56" rx="62" ry="16" fill="none" stroke="{GOLD}" stroke-width="14" transform="rotate(-15 318 56)"/>'
                + ln('M40,300 Q20,340 40,380 M470,300 Q490,340 470,380', '#9AB3CC', 6)
                + sparkle(490, 140, 16, '#DCE8F4') + sparkle(70, 170, 14, '#DCE8F4')
                + text(256, 540, 'Respawn…', 92, '#DCE8F4'))

# Mic stumm?
headset = ('<g>' + ln('M-30,-58 C-10,-86 40,-70 30,-10', LINE, 16 + 9) + ln('M-30,-58 C-10,-86 40,-70 30,-10', '#3B3F4A', 16)
           + f'<rect x="-24" y="-30" width="44" height="58" rx="18" fill="#3B3F4A" stroke="{INK}" stroke-width="{SW}"/>'
           + f'<rect x="-12" y="-18" width="20" height="34" rx="9" fill="{BLUE}"/>'
           + ln('M0,24 Q20,56 74,36', LINE, 8 + 9) + ln('M0,24 Q20,56 74,36', '#3B3F4A', 8)
           + f'<ellipse cx="78" cy="34" rx="12" ry="9" fill="#3B3F4A" stroke="{INK}" stroke-width="4.5"/></g>')
micicon = ('<g transform="translate(150,92)">' + f'<ellipse cx="0" cy="0" rx="74" ry="66" fill="#fff" stroke="{INK}" stroke-width="{SW}"/>'
           + f'<path d="M44,46 L62,86 L12,62 Z" fill="#fff" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
           + f'<ellipse cx="48" cy="56" rx="20" ry="12" fill="#fff"/>'
           + f'<rect x="-14" y="-40" width="28" height="48" rx="14" fill="#3B3F4A" stroke="{INK}" stroke-width="4.5"/>'
           + ln('M-26,-4 Q-26,24 0,24 Q26,24 26,-4 M0,24 L0,38 M-14,38 L14,38', INK, 5)
           + ln('M-40,-40 L40,40', RED, 11) + '</g>')
S['mic'] = (dog_sit(head_sit(eye_='open', mo='flat', br='sad', rot=-4, over=headset))
            + micicon + text(470, 70, '?', 90, '#fff', rot=14)
            + text(256, 540, 'Mic stumm?', 86, '#fff'))

# Rage Quit
bits = ''.join(shape(f'M{x},{y} l14,-6 l4,14 l-12,6 Z', PADGREY, 4) for x, y in ((470, 230), (510, 170), (380, 40), (500, 280)))
S['ragequit'] = (dog_sit(head_sit(eye_='angry', mo='snarl', br='angry', ears='back', rot=-6), raise_=(432, 222))
                 + controller(492, 96, 0.85, 38) + bits + motion('M418,180 Q428,150 438,140', 'M450,206 Q470,186 480,176')
                 + anger(120, 110) + text(256, 540, 'Rage Quit!', 90, RED))

# Bin dabei! (waving paw)
S['dabei'] = (dog_sit(head_sit(eye_='happy', mo='open', br='up', ears='up', blush=0.5, rot=-20), raise_=(430, 198), tail='up')
              + motion('M472,160 Q496,182 494,214', 'M488,130 Q522,166 516,216')
              + sparkle(70, 140, 16) + text(256, 540, 'Bin dabei!', 92, GREEN))

# Loading…
bar = (f'<rect x="96" y="-30" width="320" height="56" rx="28" fill="#fff" stroke="{INK}" stroke-width="{SW}"/>'
       f'<clipPath id="pb"><rect x="102" y="-24" width="190" height="44" rx="22"/></clipPath>'
       f'<rect x="102" y="-24" width="190" height="44" rx="22" fill="{BLUE}"/>'
       f'<g clip-path="url(#pb)">' + ''.join(ln(f'M{x},30 L{x + 30},-34', '#8FD3F4', 12) for x in range(90, 300, 34)) + '</g>')
S['loading'] = (bar + dog_sit(head_sit(eye_='tired', mo='flat', br='none', ears='down', rot=0, y=156))
                + text(256, 540, 'Loading…', 92, '#fff'))

# Headshot
target = ('<g transform="translate(478,40) scale(0.9)">' + ''.join(f'<circle r="{r}" fill="{c}" stroke="{INK}" stroke-width="{w}"/>'
                                                       for r, c, w in ((62, '#fff', SW), (46, RED, 0), (31, '#fff', 0), (16, RED, 0)))
          + ln('M0,-86 L0,-52 M0,52 L0,86 M-86,0 L-52,0 M52,0 L86,0', INK, 7)
          + ln('M-6,6 L-40,40', '#5BB8E8', 10) + f'<circle cx="-3" cy="3" r="8" fill="{GOLD}" stroke="{INK}" stroke-width="4"/>' + '</g>')
blaster = ('<g transform="translate(446,230) rotate(-32)">' + shape('M-30,-22 L70,-22 L70,8 L10,8 L4,44 L-22,44 L-14,8 L-30,8 Z', '#F28A2E', 5)
           + f'<rect x="70" y="-18" width="26" height="20" rx="4" fill="{BLUE}" stroke="{INK}" stroke-width="4.5"/></g>')
S['headshot'] = (target + '<g transform="translate(-64,24)">'
                 + dog_sit(head_sit(eye_='happy', mo='smirk', br='smug'), raise_=(440, 244), front=blaster) + '</g>'
                 + sparkle(500, 250, 14) + text(256, 540, 'Headshot!', 90, RED))

# Level Up! (jumping: both front paws up, tail up)
arrow = lambda x, y, s: f'<g transform="translate({x},{y}) scale({s})">' + shape('M0,-60 L44,-10 L18,-10 L18,50 L-18,50 L-18,-10 L-44,-10 Z', GREEN, 5) + '</g>'
S['levelup'] = (arrow(60, 200, 1.0) + arrow(500, 250, 1.1)
                + '<g transform="translate(-10,-40) rotate(-8 256 300)">'
                + dog_sit(head_sit(eye_='happy', mo='open', br='up', ears='up', blush=0.5, rot=-24), raise_=(432, 214), raise_far=(412, 236), tail='up')
                + '</g>' + motion('M180,470 L170,500', 'M250,474 L250,506', 'M320,470 L330,500')
                + sparkle(256, 0, 18) + sparkle(470, 90, 14) + sparkle(40, 320, 12)
                + text(256, 570, 'Level Up!', 92, GREEN))

# Sieg! (Krone, Kopf hoch wie im Logo)
crown = ('<g transform="translate(-6,-50) rotate(-6) scale(0.8)">'
         + shape('M-62,6 L-74,-70 L-34,-32 L0,-90 L34,-32 L74,-70 L62,6 Q0,-6 -62,6 Z', GOLD)
         + f'<circle cx="0" cy="-24" r="9" fill="{RED}" stroke="{INK}" stroke-width="4"/>'
         + f'<circle cx="-40" cy="-12" r="7" fill="{BLUE}" stroke="{INK}" stroke-width="4"/><circle cx="40" cy="-12" r="7" fill="{GREEN}" stroke="{INK}" stroke-width="4"/></g>')
conf = ''.join(f'<rect x="{x}" y="{y}" width="14" height="24" rx="3" fill="{c}" stroke="{INK}" stroke-width="3.5" transform="rotate({r} {x} {y})"/>'
               for x, y, c, r in ((60, 60, RED, 20), (130, 20, BLUE, -30), (470, 200, GREEN, 30), (500, 290, PINK, -20), (40, 220, GOLD, 40),
                                  (460, 20, BLUE, 10), (100, 140, PINK, -10), (210, 30, RED, 60)))
S['victory'] = (conf + dog_sit(head_sit(eye_='happy', mo='smile', br='norm', rot=-24, over=crown, blush=0.4), tail='up')
                + text(256, 540, 'Sieg!', 120, GOLD))


if __name__ == '__main__':
    for k, v in S.items():
        with open(os.path.join(HERE, f'{k}.svg'), 'w') as fh:
            fh.write(svg(v[1], defs=v[0]) if isinstance(v, tuple) else svg(v))
    print(' '.join(S))
