#!/usr/bin/env python3
"""Generates the SVG sources of the `claude` sticker pack (own original character "Klecks").

Run:  python3 gen.py   -> writes <key>.svg next to this file.
The white sticker border and the shadow are added when rendering (see ../render.py).
"""
import os

HERE = os.path.dirname(os.path.abspath(__file__))

OR = '#D97757'    # body terracotta
ORD = '#BF6243'   # body shade
ORL = '#EE9C7C'   # body highlight
CR = '#F7EDDF'    # cream
INK = '#2A211D'   # outline
CHEEK = '#F2A487'
SW = 11           # outline width
FONT = "font-family=\"Avenir Next, Arial Rounded MT Bold, Arial, sans-serif\" font-weight=\"800\""

BODY = 'M256,150 C342,150 380,192 380,277 C380,362 342,402 256,402 C170,402 132,362 132,277 C132,192 170,150 256,150 Z'


def limb(pts, w=30, col=OR):
    d = 'M' + ' L'.join(f'{x},{y}' for x, y in pts)
    return (f'<path d="{d}" fill="none" stroke="{INK}" stroke-width="{w + 2 * SW}" stroke-linecap="round" stroke-linejoin="round"/>'
            f'<path d="{d}" fill="none" stroke="{col}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"/>')


def feet():
    return (f'<ellipse cx="208" cy="400" rx="36" ry="22" fill="{ORD}" stroke="{INK}" stroke-width="{SW}"/>'
            f'<ellipse cx="304" cy="400" rx="36" ry="22" fill="{ORD}" stroke="{INK}" stroke-width="{SW}"/>')


def antenna(bulb=CR):
    return (f'<path d="M256,152 L256,112" stroke="{INK}" stroke-width="{SW}" stroke-linecap="round"/>'
            f'<circle cx="256" cy="102" r="17" fill="{bulb}" stroke="{INK}" stroke-width="{SW}"/>')


def body(belly=True):
    s = (f'<clipPath id="bc"><path d="{BODY}"/></clipPath>'
         f'<path d="{BODY}" fill="{OR}"/>'
         f'<g clip-path="url(#bc)"><ellipse cx="256" cy="430" rx="170" ry="70" fill="{ORD}"/>'
         f'<ellipse cx="200" cy="190" rx="46" ry="24" fill="{ORL}" transform="rotate(-25 200 190)"/></g>'
         f'<path d="{BODY}" fill="none" stroke="{INK}" stroke-width="{SW}"/>')
    if belly:
        s += (f'<rect x="206" y="300" width="100" height="62" rx="18" fill="{CR}" stroke="{INK}" stroke-width="8"/>'
              f'<path d="M228,316 L246,331 L228,346" fill="none" stroke="{ORD}" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/>'
              f'<path d="M256,347 L284,347" stroke="{ORD}" stroke-width="8" stroke-linecap="round"/>')
    return s


def cheeks(op=0.8):
    return (f'<ellipse cx="190" cy="262" rx="17" ry="10" fill="{CHEEK}" opacity="{op}"/>'
            f'<ellipse cx="322" cy="262" rx="17" ry="10" fill="{CHEEK}" opacity="{op}"/>')


def eyes(kind='dot', dx=0, dy=0):
    L, R, Y = 214, 298, 236
    if kind == 'dot':
        return ''.join(f'<ellipse cx="{x + dx}" cy="{Y + dy}" rx="13" ry="16" fill="{INK}"/>'
                       f'<circle cx="{x + dx + 4}" cy="{Y + dy - 6}" r="4.5" fill="#fff"/>' for x in (L, R))
    if kind == 'happy':  # ^ ^
        return ''.join(f'<path d="M{x - 15},{Y + 6} Q{x},{Y - 16} {x + 15},{Y + 6}" fill="none" stroke="{INK}" stroke-width="9" stroke-linecap="round"/>' for x in (L, R))
    if kind == 'closed':  # sleeping
        return ''.join(f'<path d="M{x - 15},{Y} Q{x},{Y + 14} {x + 15},{Y}" fill="none" stroke="{INK}" stroke-width="9" stroke-linecap="round"/>' for x in (L, R))
    if kind == 'wink':
        return (f'<ellipse cx="{L}" cy="{Y}" rx="13" ry="16" fill="{INK}"/><circle cx="{L + 4}" cy="{Y - 6}" r="4.5" fill="#fff"/>'
                f'<path d="M{R - 16},{Y + 2} Q{R},{Y - 12} {R + 16},{Y + 2}" fill="none" stroke="{INK}" stroke-width="9" stroke-linecap="round"/>')
    if kind == 'panic':
        return ''.join(f'<circle cx="{x}" cy="{Y - 4}" r="25" fill="#fff" stroke="{INK}" stroke-width="8"/>'
                       f'<circle cx="{x}" cy="{Y - 4}" r="7" fill="{INK}"/>' for x in (L, R))
    if kind == 'confused':
        return (f'<ellipse cx="{L}" cy="{Y}" rx="11" ry="13" fill="{INK}"/>'
                f'<ellipse cx="{R}" cy="{Y - 2}" rx="16" ry="20" fill="{INK}"/><circle cx="{R + 5}" cy="{Y - 10}" r="5" fill="#fff"/>'
                f'<path d="M{L - 18},{Y - 30} L{L + 14},{Y - 24}" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>'
                f'<path d="M{R - 18},{Y - 38} Q{R},{Y - 52} {R + 18},{Y - 40}" fill="none" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>')
    if kind == 'half':  # content, half closed
        return ''.join(f'<path d="M{x - 15},{Y} L{x + 15},{Y}" stroke="{INK}" stroke-width="9" stroke-linecap="round"/>'
                       f'<path d="M{x - 13},{Y + 2} Q{x},{Y + 16} {x + 13},{Y + 2}" fill="{INK}"/>' for x in (L, R))
    raise ValueError(kind)


def mouth(kind='smile'):
    if kind == 'smile':
        return f'<path d="M238,264 Q256,282 274,264" fill="none" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>'
    if kind == 'grin':
        return (f'<path d="M232,260 Q256,262 280,260 Q276,292 256,292 Q236,292 232,260 Z" fill="#7A2E22" stroke="{INK}" stroke-width="7" stroke-linejoin="round"/>'
                f'<path d="M243,284 Q256,277 269,284 Q262,291 256,291 Q250,291 243,284 Z" fill="#E8776B"/>')
    if kind == 'o':
        return f'<ellipse cx="256" cy="272" rx="9" ry="11" fill="#7A2E22" stroke="{INK}" stroke-width="6"/>'
    if kind == 'scream':
        return f'<ellipse cx="256" cy="278" rx="18" ry="22" fill="#7A2E22" stroke="{INK}" stroke-width="7"/>'
    if kind == 'wavy':
        return f'<path d="M234,272 Q242,262 250,272 Q258,282 266,272 Q274,262 280,270" fill="none" stroke="{INK}" stroke-width="7" stroke-linecap="round"/>'
    if kind == 'flat':
        return f'<path d="M240,276 Q256,270 272,276" fill="none" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>'
    if kind == 'hmm':
        return f'<path d="M244,272 L268,268" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>'
    if kind == 'focus':
        return f'<path d="M246,270 Q256,276 266,270" fill="none" stroke="{INK}" stroke-width="7" stroke-linecap="round"/>'
    raise ValueError(kind)


def text(x, y, s, size, fill, stroke=INK, sw=10, anchor='middle', rot=0):
    tr = f' transform="rotate({rot} {x} {y})"' if rot else ''
    return (f'<text x="{x}" y="{y}" font-size="{size}" {FONT} text-anchor="{anchor}" fill="{fill}" stroke="{stroke}" '
            f'stroke-width="{sw}" stroke-linejoin="round" paint-order="stroke"{tr}>{s}</text>')


def sparkle(x, y, r, col='#F7C548'):
    """A small round 4-point twinkle (own simple design)."""
    k = r * 0.28
    d = (f'M{x},{y - r} Q{x + k},{y - k} {x + r},{y} Q{x + k},{y + k} {x},{y + r} '
         f'Q{x - k},{y + k} {x - r},{y} Q{x - k},{y - k} {x},{y - r} Z')
    return f'<path d="{d}" fill="{col}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>'


def char(face, back='', front='', belly=True, bulb=CR, extra_back=''):
    return extra_back + back + feet() + antenna(bulb) + body(belly) + face + front


def svg(inner, vb='-40 -40 592 592'):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{vb}" width="512" height="512">{inner}</svg>\n'


# ---------------------------------------------------------------- poses
S = {}

S['base'] = char(eyes() + mouth() + cheeks(),
                 back=limb([(146, 292), (112, 340)]) + limb([(366, 292), (400, 340)]))

S['wave'] = char(eyes('happy') + mouth('grin') + cheeks(),
                 back=limb([(146, 292), (110, 342)]) + limb([(366, 286), (418, 212), (426, 168)]),
                 front=(f'<path d="M448,128 Q470,150 468,182" fill="none" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>'
                        f'<path d="M470,110 Q500,142 494,190" fill="none" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>'))

bubble = (f'<ellipse cx="420" cy="110" rx="78" ry="56" fill="#fff" stroke="{INK}" stroke-width="{SW}"/>'
          f'<circle cx="352" cy="180" r="14" fill="#fff" stroke="{INK}" stroke-width="8"/>'
          f'<circle cx="332" cy="206" r="8" fill="#fff" stroke="{INK}" stroke-width="7"/>'
          + ''.join(f'<circle cx="{x}" cy="112" r="11" fill="{INK}"/>' for x in (386, 420, 454)))
S['thinking'] = char(eyes('dot', 8, -8) + mouth('hmm') + cheeks(0.5)
                     + f'<path d="M282,200 L314,192" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>',
                     back=limb([(366, 292), (400, 340)]),
                     front=limb([(150, 300), (196, 318), (226, 298)]) + f'<circle cx="230" cy="296" r="22" fill="{OR}" stroke="{INK}" stroke-width="{SW}"/>' + bubble)

thumb = (f'<rect x="398" y="226" width="62" height="56" rx="20" fill="{OR}" stroke="{INK}" stroke-width="{SW}"/>'
         f'<path d="M410,232 L410,180" stroke="{INK}" stroke-width="{26 + 2 * SW}" stroke-linecap="round"/>'
         f'<path d="M410,232 L410,180" stroke="{OR}" stroke-width="26" stroke-linecap="round"/>'
         f'<rect x="398" y="226" width="62" height="56" rx="20" fill="{OR}"/>'
         f'<path d="M420,246 L452,246 M420,262 L452,262" stroke="{INK}" stroke-width="6" stroke-linecap="round"/>'
         f'<path d="M398,246 Q398,226 418,226 L440,226 Q460,226 460,246 L460,262 Q460,282 440,282 L418,282 Q398,282 398,262 Z" fill="none" stroke="{INK}" stroke-width="{SW}"/>')
S['thumbsup'] = char(eyes('wink') + mouth('grin') + cheeks(),
                     back=limb([(146, 292), (110, 342)]),
                     front=limb([(366, 296), (410, 266)]) + thumb + sparkle(470, 150, 26))

laptop = (f'<path d="M150,300 L362,300 L380,410 L132,410 Z" fill="#8E9AAB" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
          f'<path d="M164,314 L348,314 L362,396 L150,396 Z" fill="#A9B4C2"/>'
          f'<circle cx="256" cy="356" r="16" fill="{CR}" stroke="{INK}" stroke-width="6"/>'
          f'<path d="M250,350 L256,356 L250,362" fill="none" stroke="{ORD}" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>'
          f'<path d="M100,410 L412,410 L398,434 L114,434 Z" fill="#6E7A8C" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>')
S['laptop'] = char(eyes('dot', 0, 10) + mouth('focus') + cheeks(0.6)
                   + f'<path d="M196,206 L228,214 M316,206 L284,214" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>',
                   back=limb([(146, 292), (128, 340)]) + limb([(366, 292), (384, 340)]),
                   front=laptop + limb([(150, 330), (182, 398)]) + limb([(362, 330), (330, 398)])
                   + f'<path d="M130,372 L104,360 M126,392 L98,394 M382,372 L408,360 M386,392 L414,394" stroke="{INK}" stroke-width="7" stroke-linecap="round"/>')

conf = ''
import random
random.seed(7)
cols = ['#F7C548', '#5BB8E8', '#E5484D', '#7BC67B', '#B48BE0', '#F7EDDF']
for i, (x, y) in enumerate([(70, 90), (120, 40), (200, 30), (330, 36), (420, 60), (470, 140), (46, 180), (480, 250), (60, 300), (450, 330), (150, 110), (370, 120)]):
    c = cols[i % len(cols)]
    if i % 3 == 0:
        conf += f'<circle cx="{x}" cy="{y}" r="11" fill="{c}" stroke="{INK}" stroke-width="5"/>'
    else:
        conf += f'<rect x="{x - 8}" y="{y - 16}" width="16" height="32" rx="4" fill="{c}" stroke="{INK}" stroke-width="5" transform="rotate({random.randint(-60, 60)} {x} {y})"/>'
hat = (f'<path d="M222,160 L262,40 L300,158 Z" fill="#5BB8E8" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round" transform="rotate(14 260 150)"/>'
       f'<path d="M248,90 L278,98 M236,124 L290,136" stroke="#F7C548" stroke-width="12" transform="rotate(14 260 150)"/>'
       f'<circle cx="262" cy="38" r="15" fill="#F7C548" stroke="{INK}" stroke-width="7" transform="rotate(14 260 150)"/>')
S['party'] = (conf + limb([(150, 280), (96, 196), (92, 150)]) + limb([(362, 280), (416, 196), (420, 150)])
              + feet() + body() + hat + eyes('happy') + mouth('grin') + cheeks())

zzz = (text(350, 150, 'Z', 70, '#fff', rot=-10) + text(410, 96, 'z', 54, '#fff', rot=-10) + text(452, 52, 'z', 40, '#fff', rot=-10))
S['sleep'] = ('<g transform="rotate(-8 256 300)">' + char(eyes('closed') + mouth('o') + cheeks(0.6),
              back=limb([(146, 300), (130, 352)]) + limb([(366, 300), (382, 352)]), bulb='#B9AFA4')
              + '</g>' + zzz)

heart = ('<path d="M256,408 C200,372 150,334 150,290 C150,258 176,240 200,240 C224,240 244,254 256,276 '
         'C268,254 288,240 312,240 C336,240 362,258 362,290 C362,334 312,372 256,408 Z" '
         f'fill="#E5484D" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round" transform="translate(0,4)"/>'
         '<ellipse cx="198" cy="282" rx="16" ry="10" fill="#fff" opacity="0.7" transform="rotate(-40 198 282)"/>')
S['heart'] = char(eyes('happy') + mouth('smile') + cheeks(1.0),
                  front=heart + limb([(146, 300), (170, 318)]) + limb([(366, 300), (342, 318)])
                  + sparkle(96, 170, 22, '#FF8FA3') + sparkle(426, 150, 28, '#FF8FA3'))

sign = (f'<rect x="96" y="276" width="320" height="140" rx="22" fill="#fff" stroke="{INK}" stroke-width="{SW}"/>'
        + text(256, 374, 'LGTM', 92, '#2E9E5B', stroke='#2E9E5B', sw=3)
        + f'<path d="M400,262 L420,282 L462,234" fill="none" stroke="{INK}" stroke-width="{24 + 2 * 8}" stroke-linecap="round" stroke-linejoin="round"/>'
          f'<path d="M400,262 L420,282 L462,234" fill="none" stroke="#3CC274" stroke-width="24" stroke-linecap="round" stroke-linejoin="round"/>')
S['lgtm'] = char(eyes('happy') + mouth('grin') + cheeks(), belly=False,
                 front=sign + f'<circle cx="104" cy="300" r="22" fill="{OR}" stroke="{INK}" stroke-width="{SW}"/>'
                 f'<circle cx="408" cy="380" r="22" fill="{OR}" stroke="{INK}" stroke-width="{SW}"/>')

rocket = ('<g transform="rotate(30 410 220)">'
          f'<path d="M392,292 Q410,350 428,292 Z" fill="#F7C548" stroke="{INK}" stroke-width="8" stroke-linejoin="round"/>'
          f'<path d="M398,292 Q410,326 422,292 Z" fill="#E5484D"/>'
          f'<path d="M378,250 L356,296 L384,290 Z M442,250 L464,296 L436,290 Z" fill="#E5484D" stroke="{INK}" stroke-width="8" stroke-linejoin="round"/>'
          f'<path d="M410,120 Q446,170 442,262 L442,292 L378,292 L378,262 Q374,170 410,120 Z" fill="#fff" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
          f'<path d="M410,120 Q428,142 436,166 L384,166 Q392,142 410,120 Z" fill="#E5484D" stroke="{INK}" stroke-width="8" stroke-linejoin="round"/>'
          f'<circle cx="410" cy="210" r="18" fill="#5BB8E8" stroke="{INK}" stroke-width="8"/>'
          '</g>')
S['shipit'] = (char(eyes('happy') + mouth('grin') + cheeks(),
                    back=limb([(150, 292), (112, 340)]),
                    front=limb([(366, 290), (404, 250)]) + f'<circle cx="406" cy="246" r="22" fill="{OR}" stroke="{INK}" stroke-width="{SW}"/>')
               + '<g transform="translate(14,-70)">' + rocket + '</g>'
               + f'<path d="M300,150 L330,180 M336,128 L366,158 M276,182 L300,206" stroke="{INK}" stroke-width="7" stroke-linecap="round"/>'
               + text(256, 482, 'SHIP IT!', 74, '#F7C548', rot=-4))

steam = ''.join(f'<path d="M{x},250 Q{x - 14},230 {x},212 Q{x + 14},194 {x},174" fill="none" stroke="#B9AFA4" stroke-width="9" stroke-linecap="round" transform="translate(0,-36)"/>' for x in (370, 404))
mug = ('<g transform="translate(384,-6) scale(0.8) translate(-256,0)">'
       f'<path d="M318,316 Q362,312 360,344 Q358,374 316,372" fill="none" stroke="{INK}" stroke-width="{16 + 2 * SW}" stroke-linecap="round"/>'
       f'<path d="M318,316 Q362,312 360,344 Q358,374 316,372" fill="none" stroke="#fff" stroke-width="16" stroke-linecap="round"/>'
       f'<path d="M190,290 L322,290 L314,396 Q312,412 296,412 L216,412 Q200,412 198,396 Z" fill="#fff" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
       f'<ellipse cx="256" cy="292" rx="64" ry="10" fill="#6B3E26" stroke="{INK}" stroke-width="6"/>'
       f'<path d="M232,340 Q232,326 244,326 Q256,326 256,338 Q256,326 268,326 Q280,326 280,340 Q280,356 256,370 Q232,356 232,340 Z" fill="{OR}"/>'
       '</g>')
S['coffee'] = char(eyes('closed') + mouth('smile') + cheeks(1.0),
                   back=limb([(146, 292), (112, 342)]),
                   front=limb([(366, 300), (380, 322)]) + mug + f'<circle cx="384" cy="326" r="20" fill="{OR}" stroke="{INK}" stroke-width="{SW}"/>' + steam)

drops = (f'<path d="M140,190 Q126,214 140,222 Q154,214 140,190 Z" fill="#8FD3F4" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>'
         f'<path d="M374,176 Q358,204 374,214 Q390,204 374,176 Z" fill="#8FD3F4" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>')
gitg = ('<g transform="translate(8,6)">'
        f'<path d="M40,150 L40,40 M40,120 Q40,90 90,80 L110,76" fill="none" stroke="{INK}" stroke-width="22" stroke-linecap="round"/>'
        f'<path d="M40,150 L40,40 M40,120 Q40,90 90,80 L110,76" fill="none" stroke="#7BC67B" stroke-width="10" stroke-linecap="round"/>'
        f'<circle cx="40" cy="40" r="15" fill="#5BB8E8" stroke="{INK}" stroke-width="7"/>'
        f'<circle cx="112" cy="76" r="15" fill="#B48BE0" stroke="{INK}" stroke-width="7"/>'
        f'<circle cx="40" cy="152" r="15" fill="#7BC67B" stroke="{INK}" stroke-width="7"/>'
        '</g>')
boom = (f'<path d="M430,40 L446,78 L486,66 L462,100 L496,124 L456,130 L462,170 L434,142 L406,170 L408,130 L370,126 L402,100 L380,66 L418,78 Z" '
        f'fill="#E5484D" stroke="{INK}" stroke-width="8" stroke-linejoin="round"/>' + text(433, 130, '!', 64, '#fff', sw=8))
S['merge_panic'] = (gitg + boom + char(eyes('panic') + mouth('scream') + drops,
                    back=limb([(150, 280), (100, 220), (92, 186)]) + limb([(362, 280), (412, 226), (430, 196)])))

bug = ('<g transform="rotate(-20 420 150)">'
       + ''.join(f'<path d="M{a},{b} L{c},{d}" stroke="{INK}" stroke-width="7" stroke-linecap="round"/>' for a, b, c, d in
                 [(396, 140, 368, 126), (394, 160, 364, 162), (398, 180, 372, 198), (444, 140, 472, 126), (446, 160, 476, 162), (442, 180, 468, 198),
                  (410, 98, 396, 72), (430, 98, 444, 72)])
       + f'<ellipse cx="420" cy="160" rx="34" ry="44" fill="#6FBF5E" stroke="{INK}" stroke-width="8"/>'
       f'<path d="M420,124 L420,202" stroke="{INK}" stroke-width="6"/>'
       f'<circle cx="406" cy="152" r="6" fill="{INK}"/><circle cx="434" cy="176" r="6" fill="{INK}"/><circle cx="406" cy="184" r="5" fill="{INK}"/>'
       f'<circle cx="420" cy="112" r="18" fill="#3F7F37" stroke="{INK}" stroke-width="8"/>'
       f'<circle cx="413" cy="108" r="4" fill="#fff"/><circle cx="427" cy="108" r="4" fill="#fff"/>'
       '</g>')
S['bug'] = char(eyes('dot', 10, -6) + mouth('grin') + cheeks()
                + f'<path d="M196,204 L226,198 M290,192 L322,186" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>',
                back=limb([(146, 292), (110, 342)]),
                front=limb([(366, 290), (404, 240)]) + bug + f'<circle cx="400" cy="244" r="22" fill="{OR}" stroke="{INK}" stroke-width="{SW}"/>')

qs = text(402, 150, '?', 120, '#F7C548', sw=12, rot=12) + text(462, 96, '?', 70, '#F7C548', sw=10, rot=18)
S['confused'] = ('<g transform="rotate(8 256 300)">' + char(eyes('confused') + mouth('wavy'),
                 back=limb([(146, 292), (112, 342)]),
                 front=limb([(370, 292), (414, 232), (376, 180)]) + f'<circle cx="370" cy="176" r="22" fill="{OR}" stroke="{INK}" stroke-width="{SW}"/>')
                 + '</g>' + qs)

palm = (''.join(limb([(x0, y0), (x1, y1)], w=18) for x0, y0, x1, y1 in
                [(300, 208, 196, 200), (304, 226, 186, 224), (304, 244, 190, 248), (300, 262, 204, 270)])
        + ''.join(f'<path d="M{x0},{y0} L{x1},{y1}" stroke="{OR}" stroke-width="18" stroke-linecap="round"/>' for x0, y0, x1, y1 in
                [(300, 208, 196, 200), (304, 226, 186, 224), (304, 244, 190, 248), (300, 262, 204, 270)])
        + f'<ellipse cx="300" cy="236" rx="38" ry="44" fill="{OR}" stroke="{INK}" stroke-width="{SW}"/>'
        + f'<path d="M262,214 L262,258" stroke="{OR}" stroke-width="20"/>')
S['facepalm'] = char(mouth('wavy') + f'<path d="M386,178 Q372,202 386,210 Q400,202 386,178 Z" fill="#8FD3F4" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>',
                     back=limb([(146, 292), (112, 342)]),
                     front=limb([(366, 300), (372, 280), (330, 260)]) + palm)

# ---------------------------------------------------------------- poses, second batch
def hand(x, y, r=22):
    return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{OR}" stroke="{INK}" stroke-width="{SW}"/>'


GREEN, GREEND = '#3CC274', '#2E9E5B'


def check(x, y, s=1.0, w=14):
    d = f'M{x - 14 * s},{y} L{x - 3 * s},{y + 11 * s} L{x + 16 * s},{y - 12 * s}'
    return (f'<path d="{d}" fill="none" stroke="{INK}" stroke-width="{w + 10}" stroke-linecap="round" stroke-linejoin="round"/>'
            f'<path d="{d}" fill="none" stroke="{GREEN}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"/>')


# Tests grün: clipboard with three green checks
board = (f'<rect x="150" y="262" width="212" height="182" rx="18" fill="#C98B55" stroke="{INK}" stroke-width="{SW}"/>'
         f'<rect x="168" y="284" width="176" height="146" rx="8" fill="#fff" stroke="{INK}" stroke-width="6"/>'
         f'<rect x="222" y="248" width="68" height="30" rx="10" fill="#8E9AAB" stroke="{INK}" stroke-width="8"/>'
         + ''.join(check(196, y, 0.9, 11) + f'<path d="M232,{y} L322,{y}" stroke="#B9AFA4" stroke-width="10" stroke-linecap="round"/>'
                   for y in (318, 358, 398)))
S['tests_green'] = char(eyes('happy') + mouth('grin') + cheeks(), belly=False,
                        front=board + hand(152, 330) + hand(360, 330) + sparkle(452, 214, 26) + sparkle(76, 236, 18)
                        + text(256, 512, 'Tests grün', 70, GREEN))

# Rebase…: juggling three commits
def commit(x, y, col):
    return (f'<circle cx="{x}" cy="{y}" r="34" fill="{col}" stroke="{INK}" stroke-width="{SW}"/>'
            f'<circle cx="{x}" cy="{y}" r="11" fill="#fff" stroke="{INK}" stroke-width="6"/>')


arc = (f'<path d="M110,170 Q120,40 236,26 M286,26 Q392,40 402,170" fill="none" stroke="{INK}" stroke-width="7" '
       f'stroke-linecap="round" stroke-dasharray="4 18"/>')
S['rebase'] = (arc + limb([(150, 280), (112, 214), (104, 186)]) + limb([(362, 280), (400, 214), (408, 186)])
               + feet() + antenna() + body() + eyes('dot', 0, -12) + mouth('o') + cheeks()
               + hand(104, 184) + hand(408, 184)
               + commit(100, 124, '#5BB8E8') + commit(261, 14, '#B48BE0') + commit(414, 124, '#7BC67B')
               + text(256, 500, 'Rebase…', 74, '#B48BE0'))

# Rate Limit: out of breath, sweating
pant = (f'<path d="M234,262 Q256,256 278,262 Q276,296 256,296 Q236,296 234,262 Z" fill="#7A2E22" stroke="{INK}" stroke-width="7" stroke-linejoin="round"/>'
        f'<path d="M244,284 Q256,280 268,284 L268,306 Q268,318 256,318 Q244,318 244,306 Z" fill="#E8776B" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>')
def drop(x, y, s=1.0):
    return (f'<path d="M{x},{y} Q{x - 16 * s},{y + 26 * s} {x},{y + 34 * s} Q{x + 16 * s},{y + 26 * s} {x},{y} Z" '
            f'fill="#8FD3F4" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>')
tired = ''.join(f'<path d="M{x - 16},{230} Q{x},{246} {x + 16},{230}" fill="none" stroke="{INK}" stroke-width="9" stroke-linecap="round"/>'
                f'<path d="M{x - 18},{212} L{x + 14},{220}" stroke="{INK}" stroke-width="7" stroke-linecap="round" transform="{"" if x < 256 else f"scale(-1,1) translate(-{2 * x},0)"}"/>'
                for x in (214, 298))
S['rate_limit'] = ('<g transform="rotate(-6 256 300)">'
                   + char(tired + pant + cheeks(1.0), belly=False, back=limb([(146, 300), (124, 356)]) + limb([(366, 300), (388, 356)]), bulb='#E5484D')
                   + '</g>' + drop(116, 168) + drop(392, 150, 1.2) + drop(424, 214, 0.8) + drop(86, 236, 0.8)
                   + f'<path d="M296,96 Q316,74 300,52 M330,108 Q356,90 346,62" fill="none" stroke="#B9AFA4" stroke-width="9" stroke-linecap="round"/>'
                   + text(256, 500, 'Rate Limit', 72, '#E5484D'))

# Kontext voll: head bursting with papers
def paper(x, y, rot, s=1.0):
    return (f'<g transform="translate({x},{y}) rotate({rot}) scale({s})">'
            f'<rect x="-30" y="-38" width="60" height="76" rx="6" fill="#fff" stroke="{INK}" stroke-width="7"/>'
            f'<path d="M-16,-20 L16,-20 M-16,-6 L16,-6 M-16,8 L10,8 M-16,22 L14,22" stroke="#B9AFA4" stroke-width="5" stroke-linecap="round"/></g>')
burst = (f'<path d="M256,70 L286,120 L344,84 L338,144 L408,140 L362,186 L236,186 L150,186 L104,140 L174,144 L168,84 L226,120 Z" '
         f'fill="#F7C548" stroke="{INK}" stroke-width="8" stroke-linejoin="round"/>')
swirl = ''.join(f'<path d="M{x},{236} m-4,0 a4,4 0 1,1 8,0 a9,9 0 1,1 -18,0 a14,14 0 1,1 28,0" fill="none" stroke="{INK}" stroke-width="6" stroke-linecap="round"/>' for x in (214, 298))
S['context_full'] = (burst + paper(110, 70, -28) + paper(200, 20, -10, 1.1) + paper(316, 16, 14, 1.1) + paper(412, 66, 30)
                     + paper(462, 168, 50, 0.85) + paper(52, 170, -48, 0.85)
                     + feet() + body() + swirl + mouth('wavy') + cheeks()
                     + limb([(146, 292), (100, 250), (96, 214)], 30) + limb([(366, 292), (412, 250), (416, 214)])
                     + hand(96, 214) + hand(416, 214)
                     + text(256, 500, 'Kontext voll', 70, '#F7C548'))

# Ich prüf das: magnifying glass over one eye
lens = (f'<path d="M340,280 L410,352" stroke="{INK}" stroke-width="{26 + 2 * SW}" stroke-linecap="round"/>'
        f'<path d="M340,280 L410,352" stroke="#6B3E26" stroke-width="26" stroke-linecap="round"/>'
        f'<circle cx="300" cy="234" r="62" fill="#fff" stroke="{INK}" stroke-width="{SW + 6}"/>'
        f'<circle cx="300" cy="234" r="62" fill="none" stroke="#8E9AAB" stroke-width="8"/>'
        f'<ellipse cx="300" cy="236" rx="26" ry="32" fill="{INK}"/><circle cx="309" cy="224" r="9" fill="#fff"/>'
        f'<path d="M262,206 Q272,190 290,186" fill="none" stroke="#C8D6E5" stroke-width="8" stroke-linecap="round"/>')
S['inspect'] = char(f'<path d="M196,238 L232,238" stroke="{INK}" stroke-width="9" stroke-linecap="round"/>'
                    f'<path d="M192,212 L232,222" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>' + mouth('hmm') + cheeks(0.6),
                    back=limb([(146, 292), (112, 342)]),
                    front=lens + limb([(366, 300), (404, 350)]) + hand(406, 352)
                    + text(256, 500, 'Ich prüf das', 68, '#5BB8E8'))

# Gute Nacht: nightcap, moon, stars
cap = (f'<path d="M168,204 Q176,110 262,100 Q356,92 410,160 Q440,200 436,250 Q414,206 386,190 Q362,178 348,204 Z" '
       f'fill="#3E5BA9" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
       + ''.join(f'<circle cx="{x}" cy="{y}" r="6" fill="#F7C548"/>' for x, y in ((222, 152), (290, 130), (352, 150), (264, 178), (400, 196)))
       + f'<path d="M160,212 Q256,168 352,212" fill="none" stroke="{INK}" stroke-width="{30 + 2 * SW}" stroke-linecap="round"/>'
       f'<path d="M160,212 Q256,168 352,212" fill="none" stroke="#fff" stroke-width="30" stroke-linecap="round"/>'
       f'<circle cx="438" cy="258" r="26" fill="#fff" stroke="{INK}" stroke-width="{SW}"/>')
moon = (f'<path d="M96,40 A62,62 0 1,0 150,140 A48,48 0 1,1 96,40 Z" fill="#F7C548" stroke="{INK}" stroke-width="8" stroke-linejoin="round"/>'
        + sparkle(176, 50, 16, '#fff') + sparkle(40, 190, 13, '#fff'))
S['goodnight'] = (moon + limb([(146, 300), (130, 352)]) + limb([(366, 300), (382, 352)])
                  + feet() + body() + eyes('closed', 0, 8) + mouth('smile') + cheeks(1.0) + cap
                  + text(256, 500, 'Gute Nacht', 70, '#3E5BA9', stroke=INK))


# ---------------------------------------------------------------- seasonal: Weihnachten, Silvester, Ostern, Geburtstag, Halloween
import math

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


def santa_hat():
    return (f'<path d="M168,204 Q176,110 262,100 Q356,92 410,160 Q440,200 436,250 Q414,206 386,190 Q362,178 348,204 Z" '
            f'fill="{SANTA}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
            f'<path d="M160,212 Q256,168 352,212" fill="none" stroke="{INK}" stroke-width="{30 + 2 * SW}" stroke-linecap="round"/>'
            f'<path d="M160,212 Q256,168 352,212" fill="none" stroke="#fff" stroke-width="30" stroke-linecap="round"/>'
            f'<circle cx="438" cy="258" r="26" fill="#fff" stroke="{INK}" stroke-width="{SW}"/>')


# Frohe Weihnachten: Santa hat, gift
S['weihnachten'] = (snowflake(64, 84, 34) + snowflake(462, 70, 30) + snowflake(482, 330, 22) + snowflake(34, 270, 24)
                    + feet() + body(False) + eyes('happy', 0, 8) + mouth('grin') + cheeks() + santa_hat()
                    + limb([(150, 300), (184, 372)]) + limb([(362, 300), (328, 372)])
                    + gift(184, 340, 144, 84, SANTA) + hand(184, 376) + hand(328, 376)
                    + text(256, 506, 'Frohe Weihnachten', 56, SANTA))

# schmückt den Weihnachtsbaum
S['weihnachtsbaum'] = (tree(124, 52, 0.95, ((-74, 336, '#E5484D'), (66, 342, '#5BB8E8'), (-40, 226, GOLD), (36, 210, '#B48BE0'), (-4, 112, '#E5484D')))
                       + f'<path d="M231,282 L231,304" stroke="{INK}" stroke-width="4"/>' + bauble(231, 326, 19, GOLD)
                       + '<g transform="translate(176,118) scale(0.78)">'
                       + char(eyes('dot', -10, -4) + mouth('smile') + cheeks(), back=limb([(366, 292), (400, 340)]),
                              front=limb([(146, 292), (70, 210)]) + hand(70, 210))
                       + '</g>' + sparkle(474, 96, 26) + sparkle(404, 44, 15))

# Guten Rutsch: fireworks, party hat
S['guten_rutsch'] = (firework(72, 66, 58, GOLD) + firework(444, 60, 62, '#5BB8E8') + firework(496, 222, 34, '#E8789B') + firework(26, 222, 32, '#7BC67B')
                     + limb([(150, 280), (96, 196), (92, 150)]) + limb([(362, 280), (416, 196), (420, 150)])
                     + feet() + body() + hat + eyes('happy') + mouth('grin') + cheeks()
                     + text(256, 504, 'Guten Rutsch!', 66, GOLD))

# Frohes neues Jahr: sparkler, 2027
S['neujahr'] = (sparkler(420, 214, 472, 108, 52)
                + char(eyes('happy') + mouth('grin') + cheeks(), back=limb([(146, 292), (110, 342)]),
                       front=limb([(366, 286), (414, 220)]) + hand(418, 214))
                + text(128, 98, '2027', 76, GOLD, rot=-8) + sparkle(52, 176, 18) + sparkle(222, 36, 14, '#fff')
                + text(256, 504, 'Frohes neues Jahr!', 54, '#5BB8E8'))

# Frohe Ostern: painted egg
S['ostern'] = (egg(100, 414, 0.62, '#B48BE0', GOLD, '#fff', -18, 'e2')
               + char(eyes('happy') + mouth('smile') + cheeks(), belly=False,
                      front=limb([(150, 300), (186, 388)]) + limb([(362, 300), (326, 388)])
                      + egg(256, 378, 1.4, '#8FD3F4', GOLD, '#E8789B', 0, 'e1') + hand(188, 392) + hand(324, 392))
               + sparkle(446, 120, 24, '#FF8FA3') + sparkle(70, 150, 18)
               + text(256, 520, 'Frohe Ostern', 70, '#7BC67B'))

# mit Hasenohren
EAR = 'M200,186 C166,124 158,40 190,22 C224,6 242,96 238,178 Z'
EAR_IN = 'M206,160 C186,112 184,58 196,46 C212,38 224,104 222,156 Z'
_ear = f'<path d="{EAR}" fill="{CR}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/><path d="{EAR_IN}" fill="#F4A6AE"/>'
S['osterhase'] = (f'<g transform="rotate(-8 220 180)">{_ear}</g><g transform="translate(512,0) scale(-1,1) rotate(-24 220 180)">{_ear}</g>'
                  + feet() + body(False)
                  + f'<path d="M166,210 Q256,146 346,210" fill="none" stroke="{INK}" stroke-width="30" stroke-linecap="round"/>'
                  f'<path d="M166,210 Q256,146 346,210" fill="none" stroke="#E8789B" stroke-width="10" stroke-linecap="round"/>'
                  + eyes('happy') + mouth('grin') + cheeks(1.0)
                  + limb([(150, 312), (206, 322)]) + limb([(362, 312), (306, 322)]) + hand(210, 322, 20) + hand(302, 322, 20)
                  + egg(440, 414, 0.62, '#E8789B', '#8FD3F4', GOLD, 16, 'e3') + sparkle(80, 120, 22, '#FF8FA3') + sparkle(440, 110, 18))

# Alles Gute: cake with candles
S['geburtstag'] = (conf + '<g transform="translate(0,-50)">' + feet() + body(False) + hat + eyes('happy') + mouth('grin') + cheeks() + '</g>'
                   + limb([(150, 262), (148, 340)]) + limb([(362, 262), (364, 340)])
                   + cake(136, 334, 240, 96, (196, 256, 316))
                   + hand(146, 346) + hand(366, 346)
                   + text(256, 510, 'Alles Gute!', 76, '#E8789B'))

# Buh!: ghost sheet
GHOST = ('M256,92 C352,92 392,172 396,262 C400,330 408,378 428,420 Q404,404 382,432 Q358,404 334,434 Q308,406 282,436 '
         'Q256,406 230,436 Q204,406 178,434 Q154,404 130,432 Q108,404 84,420 C104,378 112,330 116,262 C120,172 160,92 256,92 Z')
S['halloween'] = (bat(92, 96, 1.1) + bat(432, 70, 1.3)
                  + f'<ellipse cx="208" cy="438" rx="34" ry="20" fill="{ORD}" stroke="{INK}" stroke-width="{SW}"/>'
                  f'<ellipse cx="304" cy="438" rx="34" ry="20" fill="{ORD}" stroke="{INK}" stroke-width="{SW}"/>'
                  f'<clipPath id="gc"><path d="{GHOST}"/></clipPath><path d="{GHOST}" fill="#fff"/>'
                  f'<g clip-path="url(#gc)"><ellipse cx="400" cy="330" rx="70" ry="200" fill="#E3E8EF"/></g>'
                  f'<path d="{GHOST}" fill="none" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
                  + ''.join(f'<ellipse cx="{x}" cy="224" rx="25" ry="31" fill="{OR}" stroke="{INK}" stroke-width="8"/>'
                            f'<ellipse cx="{x + 2}" cy="228" rx="12" ry="15" fill="{INK}"/><circle cx="{x + 6}" cy="222" r="4.5" fill="#fff"/>' for x in (212, 300))
                  + f'<ellipse cx="256" cy="300" rx="24" ry="30" fill="#3A2E2A" stroke="{INK}" stroke-width="7"/>'
                  + antenna().replace('M256,152 L256,112', 'M256,96 L256,66').replace('cy="102"', 'cy="56"')
                  + pumpkin(462, 434, 0.4)
                  + text(256, 534, 'Buh!', 96, '#B48BE0'))


if __name__ == '__main__':
    for k, v in S.items():
        with open(os.path.join(HERE, f'{k}.svg'), 'w') as f:
            f.write(svg(v))
    print(' '.join(S))
