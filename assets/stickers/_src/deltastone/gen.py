#!/usr/bin/env python3
"""Generates the SVG sources of the `deltastone` sticker pack around the deltastone signet and logo.

Run:  python3 gen.py   -> writes <key>.svg next to this file (brand-signet.svg / brand-logo.svg are the originals).
The signet keeps its exact geometry: it is only translated, scaled uniformly or rotated.
The white sticker border and the shadow are added when rendering (see ../render.py).
"""
import os, re

HERE = os.path.dirname(os.path.abspath(__file__))
D, L, G = '#E08700', '#F7A941', '#686867'   # brand: dark orange, light orange, grey
INK = '#2B2B2A'
FONT = 'font-family="Avenir Next, Arial, sans-serif" font-weight="800"'

SIGNET = (f'<polygon fill="{D}" points="432.4,69.5 220.5,69.5 0,500.1 220.5,930.6 432.4,930.6 211.8,500.1"/>'
          f'<polygon fill="{L}" points="432.4,69.5 220.6,69.5 0,500.1 211.7,500.1"/>'
          f'<polygon fill="{D}" points="567.6,930.6 779.3,930.6 1000,500.1 779.3,69.5 567.6,69.5 788.1,500.1"/>'
          f'<polygon fill="{L}" points="567.6,930.6 779.3,930.6 1000,500.1 788.1,500.1"/>'
          f'<polygon fill="{D}" points="779.3,69.5 567.6,69.5 220.5,930.6 432.4,930.6"/>')

# the small brackets of the wordmark (logo.svg), normalised to x 0..13, y 0..25
CH_L = (f'<polygon fill="{D}" points="12.55,0.01 6.4,0.01 0,12.5 6.4,24.99 12.55,24.99 6.15,12.5"/>'
        f'<polygon fill="{L}" points="12.55,0.01 6.4,0.01 0,12.5 6.15,12.5"/>')
CH_R = (f'<polygon fill="{D}" points="0,24.99 6.14,24.99 12.54,12.5 6.14,0 0,0 6.4,12.5"/>'
        f'<polygon fill="{L}" points="0,24.99 6.14,24.99 12.54,12.5 6.4,12.5"/>')


def signet(x=0, y=0, s=1.0, rot=0):
    r = f' rotate({rot} 500 500)' if rot else ''
    return f'<g transform="translate({x},{y}) scale({s}){r}">{SIGNET}</g>'


def chev(side, x, y, h):
    s = h / 25
    return f'<g transform="translate({x},{y}) scale({s})">{CH_L if side == "l" else CH_R}</g>'


def eyes(kind='dot', dx=0, dy=0):
    out = ''
    for cx in (264, 736):
        cy = 220
        if kind == 'dot':
            out += (f'<ellipse cx="{cx}" cy="{cy}" rx="78" ry="88" fill="#fff"/>'
                    f'<circle cx="{cx + dx}" cy="{cy + dy}" r="40" fill="{INK}"/><circle cx="{cx + dx + 14}" cy="{cy + dy - 16}" r="12" fill="#fff"/>')
        elif kind == 'happy':
            out += f'<path d="M{cx - 60},{cy + 26} Q{cx},{cy - 70} {cx + 60},{cy + 26}" fill="none" stroke="#fff" stroke-width="40" stroke-linecap="round"/>'
        elif kind == 'panic':
            out += (f'<circle cx="{cx}" cy="{cy}" r="92" fill="#fff"/>'
                    f'<circle cx="{cx}" cy="{cy}" r="20" fill="{INK}"/>')
        elif kind == 'closed':
            out += f'<path d="M{cx - 60},{cy} Q{cx},{cy + 60} {cx + 60},{cy}" fill="none" stroke="#fff" stroke-width="36" stroke-linecap="round"/>'
    return out


def mouth(kind='smile'):
    if kind == 'smile':
        return f'<path d="M392,560 Q475,640 558,560" fill="none" stroke="{INK}" stroke-width="34" stroke-linecap="round"/>'
    if kind == 'open':
        return (f'<path d="M396,548 L556,548 Q552,670 476,670 Q400,670 396,548 Z" fill="#5A2A10" stroke="{INK}" stroke-width="16" stroke-linejoin="round"/>'
                '<path d="M432,640 Q476,604 520,640 Q500,664 476,664 Q452,664 432,640 Z" fill="#FF8A80"/>')
    if kind == 'o':
        return f'<ellipse cx="476" cy="600" rx="50" ry="64" fill="#5A2A10" stroke="{INK}" stroke-width="16"/>'
    if kind == 'flat':
        return f'<path d="M410,590 L540,590" stroke="{INK}" stroke-width="34" stroke-linecap="round"/>'
    raise ValueError(kind)


def arm(pts, w=56, col=G):
    d = 'M' + ' L'.join(f'{x},{y}' for x, y in pts)
    x, y = pts[-1]
    return (f'<path d="{d}" fill="none" stroke="{col}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"/>'
            f'<circle cx="{x}" cy="{y}" r="{w * 0.9}" fill="{col}"/>')


def text(x, y, s, size, fill=G, anchor='middle', rot=0, extra=''):
    tr = f' transform="rotate({rot} {x} {y})"' if rot else ''
    return f'<text x="{x}" y="{y}" font-size="{size}" {FONT} text-anchor="{anchor}" fill="{fill}"{tr}{extra}>{s}</text>'


def svg(inner, vb='-300 -300 1600 1600'):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{vb}" width="512" height="512">{inner}</svg>\n'


S = {}

# 1 plain logo
logo = open(os.path.join(HERE, 'brand-logo.svg')).read()
logo_inner = re.search(r'<g id="Ebene_1-2">(.*)</g>\s*</svg>', logo, re.S).group(1)
S['logo'] = signet(170, 0, 0.66) + f'<g transform="translate(0,720) scale({1000 / 300.73:.4f})">{logo_inner}</g>'

# 2 hello
S['hello'] = (arm([(930, 560), (1130, 380), (1170, 230)], w=80) + signet() + eyes('dot') + mouth('open')
              + f'<path d="M1210,110 Q1270,170 1262,250 M1270,50 Q1350,140 1336,260" fill="none" stroke="{G}" stroke-width="30" stroke-linecap="round"/>')

# 3 hug: the wordmark brackets embrace a heart
heart = ('<path d="M500,880 C380,800 250,700 250,560 C250,470 320,420 390,420 C440,420 480,450 500,500 '
         'C520,450 560,420 610,420 C680,420 750,470 750,560 C750,700 620,800 500,880 Z" fill="#E5484D"/>'
         '<ellipse cx="350" cy="540" rx="40" ry="24" fill="#fff" opacity="0.6" transform="rotate(-40 350 540)"/>')
S['hug'] = chev('l', 20, 330, 620) + heart + chev('r', 670, 330, 620)

# 4 Feierabend: cool signet with shades + bracketed word
shades = (f'<path d="M150,180 L850,180" stroke="{INK}" stroke-width="30" stroke-linecap="round"/>'
          f'<path d="M160,170 L380,170 Q380,300 280,300 Q170,300 160,170 Z M620,170 L840,170 Q830,300 720,300 Q620,300 620,170 Z" fill="{INK}"/>'
          f'<path d="M200,200 L250,200 M660,200 L710,200" stroke="#fff" stroke-width="18" stroke-linecap="round" opacity="0.7"/>')
S['feierabend'] = (signet(140, 0, 0.72) + f'<g transform="translate(140,0) scale(0.72)">{shades}{mouth("smile")}</g>'
                   + chev('l', -200, 840, 190) + text(500, 1000, 'Feierabend', 200) + chev('r', 1080, 840, 190))

# 5 Deploy läuft…
bar = (f'<rect x="-60" y="1080" width="1120" height="130" rx="65" fill="#fff" stroke="{G}" stroke-width="34"/>'
       f'<rect x="-20" y="1118" width="720" height="54" rx="27" fill="{D}"/>'
       f'<path d="M80,1118 L40,1172 M200,1118 L160,1172 M320,1118 L280,1172 M440,1118 L400,1172 M560,1118 L520,1172 M680,1118 L640,1172" stroke="{L}" stroke-width="22"/>')
sweat = '<path d="M940,60 Q900,140 940,170 Q980,140 940,60 Z" fill="#8FD3F4"/>'
S['deploy'] = signet() + eyes('dot', 0, -30) + mouth('flat') + sweat + bar + text(500, 1420, 'Deploy läuft…', 170)

# 6 Meeting? with coffee
cup = (f'<path d="M1000,640 Q1120,630 1116,720 Q1112,800 1000,790" fill="none" stroke="#fff" stroke-width="44" stroke-linecap="round"/>'
       f'<path d="M1000,640 Q1120,630 1116,720 Q1112,800 1000,790" fill="none" stroke="{G}" stroke-width="20" stroke-linecap="round"/>'
       f'<path d="M760,560 L1030,560 L1010,880 Q1006,910 976,910 L814,910 Q784,910 780,880 Z" fill="#fff" stroke="{G}" stroke-width="26" stroke-linejoin="round"/>'
       f'<ellipse cx="895" cy="568" rx="128" ry="22" fill="#6B3E26"/>'
       + ''.join(f'<path d="M{x},520 Q{x - 30},470 {x},420 Q{x + 30},370 {x},320" fill="none" stroke="#B9B9B8" stroke-width="22" stroke-linecap="round"/>' for x in (850, 940)))
S['meeting'] = (signet(0, 0, 0.85) + f'<g transform="scale(0.85)">{eyes("dot", 30, 10)}{mouth("flat")}</g>'
                + cup + text(500, 1150, 'Meeting?', 230))

# 7 Ticket erledigt
check = (f'<circle cx="930" cy="760" r="210" fill="#2E9E5B" stroke="#fff" stroke-width="30"/>'
         f'<path d="M830,760 L905,835 L1040,690" fill="none" stroke="#fff" stroke-width="60" stroke-linecap="round" stroke-linejoin="round"/>')
S['done'] = signet() + eyes('happy') + mouth('open') + check + text(500, 1220, 'Ticket erledigt', 160)

# 8 signet as rocket
flame = ('<g transform="rotate(-45 500 500)">'
         f'<path d="M70,330 Q-900,500 70,670 Z" fill="{L}"/><path d="M70,410 Q-560,500 70,590 Z" fill="#FFE08A"/>'
         '</g>')
speed = ''.join(f'<path d="M{x},{y} L{x - 240},{y + 240}" stroke="{G}" stroke-width="34" stroke-linecap="round"/>'
                for x, y in ((60, 1000), (-110, 860), (250, 1130)))
S['rocket'] = flame + speed + signet(rot=-45) + f'<g transform="rotate(-45 500 500)">{eyes("dot", 20, -20)}{mouth("open")}</g>'

# 9 Prod ist down (on fire)
fire = ''.join(f'<path d="M{x - w},{y} Q{x - w},{y - h * 0.6} {x},{y - h} Q{x + w * 0.2},{y - h * 0.5} {x + w},{y} Z" fill="{c}"/>'
               for x, y, w, h, c in ((160, 160, 110, 300, '#E5484D'), (420, 120, 140, 400, '#E5484D'), (720, 140, 130, 360, '#E5484D'),
                                     (880, 230, 90, 260, '#E5484D'), (190, 170, 70, 190, '#FFB13B'), (430, 130, 90, 270, '#FFB13B'),
                                     (720, 150, 80, 240, '#FFB13B'), (430, 140, 44, 140, '#FFE08A'), (720, 160, 40, 120, '#FFE08A')))
S['prod_down'] = (fire + signet() + eyes('panic') + mouth('o') + sweat
                  + text(500, 1180, 'PROD', 210, '#E5484D') + text(500, 1400, 'IST DOWN', 190, '#E5484D'))

# 10 Code Review with a magnifying glass
glass = (f'<path d="M930,640 L1180,890" stroke="{G}" stroke-width="80" stroke-linecap="round"/>'
         f'<circle cx="736" cy="440" r="270" fill="#fff" fill-opacity="0.35" stroke="{G}" stroke-width="56"/>')
S['review'] = (signet() + f'<ellipse cx="264" cy="220" rx="78" ry="88" fill="#fff"/><circle cx="284" cy="230" r="40" fill="{INK}"/>'
               f'<ellipse cx="736" cy="300" rx="150" ry="170" fill="#fff"/><circle cx="756" cy="320" r="78" fill="{INK}"/><circle cx="786" cy="290" r="22" fill="#fff"/>'
               + mouth('flat') + glass + text(500, 1200, 'Code Review', 180))

# ---------------------------------------------------------------- second batch
RED = '#E5484D'


def sad_face():
    out = ''
    for cx, sgn in ((264, 1), (736, -1)):
        out += (f'<ellipse cx="{cx}" cy="230" rx="74" ry="82" fill="#fff"/>'
                f'<circle cx="{cx}" cy="262" r="38" fill="{INK}"/><circle cx="{cx + 12}" cy="248" r="11" fill="#fff"/>'
                f'<path d="M{cx - 80 * sgn},{100} L{cx + 70 * sgn},{50}" stroke="{INK}" stroke-width="30" stroke-linecap="round"/>')
    return (out + f'<path d="M400,640 Q476,560 552,640" fill="none" stroke="{INK}" stroke-width="34" stroke-linecap="round"/>'
            '<path d="M200,330 Q160,410 200,440 Q240,410 200,330 Z" fill="#8FD3F4"/>')


def note(x, y, rot, col, s=1.0):
    return (f'<g transform="translate({x},{y}) rotate({rot}) scale({s})">'
            f'<rect x="-150" y="-150" width="300" height="300" rx="14" fill="{col}"/>'
            f'<rect x="-150" y="-150" width="300" height="60" rx="14" fill="#000" opacity="0.08"/>'
            f'<path d="M-100,-30 L100,-30 M-100,30 L100,30 M-100,90 L40,90" stroke="{G}" stroke-width="24" stroke-linecap="round"/></g>')


# Sprint Planning: sticky notes all around
S['sprint_planning'] = (note(-130, -70, -12, '#FFE066', 1.1) + note(1110, -30, 10, '#FF9EBB', 1.1) + note(1150, 470, -8, '#8FD3F4')
                        + note(-150, 520, 8, '#B8E986')
                        + signet() + eyes('dot', 24, -24) + mouth('smile') + text(500, 1230, 'Sprint Planning', 168))

# Hotfix: band-aid on the signet, wrench in hand
bandaid = ('<g transform="translate(419,735) rotate(22)">'
           '<rect x="-230" y="-72" width="460" height="144" rx="72" fill="#F2C49B"/>'
           '<rect x="-74" y="-72" width="148" height="144" fill="#DDA273"/>'
           + ''.join(f'<circle cx="{x}" cy="{y}" r="10" fill="#C98B55"/>' for x in (-160, -120, 120, 160) for y in (-26, 26))
           + '</g>')
wrench = ('<g transform="translate(1170,330) rotate(35)">'
          '<path d="M0,90 L0,560" stroke="#9AA3AD" stroke-width="90" stroke-linecap="round"/>'
          '<path d="M-62,-48 A100,100 0 1,0 62,-48" fill="none" stroke="#9AA3AD" stroke-width="90" stroke-linecap="round"/>'
          '<path d="M-20,180 L-20,500" stroke="#C4CBD3" stroke-width="22" stroke-linecap="round"/></g>')
S['hotfix'] = (wrench + arm([(930, 600), (1110, 520), (1160, 470)], w=80) + signet() + eyes('dot', -10, 10)
               + f'<path d="M180,100 L340,140 M660,140 L820,100" stroke="{INK}" stroke-width="30" stroke-linecap="round"/>'
               + mouth('flat') + bandaid + text(500, 1230, 'Hotfix', 220, RED))

# Kaffee leer: empty cup upside down, sad
empty_cup = ('<g transform="translate(1010,760) rotate(-12)">'
             f'<path d="M120,-60 Q230,-70 226,20 Q222,100 120,90" fill="none" stroke="{G}" stroke-width="40" stroke-linecap="round"/>'
             f'<path d="M-140,-140 L130,-140 L110,180 Q106,210 76,210 L-86,210 Q-116,210 -120,180 Z" fill="#fff" stroke="{G}" stroke-width="30" stroke-linejoin="round"/>'
             f'<ellipse cx="-5" cy="-136" rx="128" ry="44" fill="#D9D9D8"/><ellipse cx="-5" cy="-120" rx="70" ry="16" fill="#6B3E26" opacity="0.5"/></g>'
             + ''.join(f'<path d="M{x},{y} l{dx},{dy}" stroke="{G}" stroke-width="22" stroke-linecap="round"/>' for x, y, dx, dy in ((880, 470, -30, -70), (1000, 440, 0, -80), (1120, 470, 30, -70))))
S['coffee_empty'] = (arm([(930, 640), (1040, 760)], w=80) + empty_cup
                     + signet() + sad_face() + text(500, 1230, 'Kaffee leer', 200))

# Release Day: party hat, confetti, arms up
import random
random.seed(11)
conf = ''
for i, (x, y) in enumerate([(-180, -160), (-20, -250), (1060, -240), (1200, -40), (-260, 80), (1250, 300), (-240, 560), (1180, 640), (220, -260), (940, -330)]):
    c = ['#F7C548', '#5BB8E8', RED, '#7BC67B', '#B48BE0', L][i % 6]
    conf += (f'<circle cx="{x}" cy="{y}" r="34" fill="{c}"/>' if i % 3 == 0 else
             f'<rect x="{x - 24}" y="{y - 50}" width="48" height="100" rx="12" fill="{c}" transform="rotate({random.randint(-60, 60)} {x} {y})"/>')
phat = ('<g transform="rotate(18 690 60)">'
        '<path d="M560,80 L700,-300 L830,80 Z" fill="#5BB8E8"/>'
        '<path d="M625,-90 L770,-90 L790,-30 L605,-30 Z M582,20 L812,20 L826,70 L566,70 Z" fill="#F7C548"/>'
        f'<circle cx="700" cy="-300" r="46" fill="{RED}"/></g>')
S['release_day'] = (conf + arm([(70, 560), (-130, 380), (-170, 220)], w=80) + arm([(930, 560), (1130, 380), (1170, 220)], w=80)
                    + signet() + eyes('happy') + mouth('open') + phat + text(500, 1230, 'Release Day', 200))

# Läuft bei mir: shades + thumbs up
thumbup = (arm([(930, 600), (1120, 560)], w=80)
           + f'<rect x="1040" y="400" width="240" height="230" rx="80" fill="{G}"/>'
           f'<rect x="1046" y="220" width="110" height="260" rx="55" fill="{G}" transform="rotate(-10 1100 400)"/>'
           f'<path d="M1170,470 L1260,470 M1170,530 L1260,530 M1170,590 L1250,590" stroke="#4E4E4D" stroke-width="20" stroke-linecap="round"/>')
star = lambda x, y, r: (f'<path d="M{x},{y - r} Q{x + r * .28},{y - r * .28} {x + r},{y} Q{x + r * .28},{y + r * .28} {x},{y + r} '
                        f'Q{x - r * .28},{y + r * .28} {x - r},{y} Q{x - r * .28},{y - r * .28} {x},{y - r} Z" fill="{L}"/>')
S['laeuft'] = (signet() + shades + mouth('open') + thumbup + star(1250, 120, 90) + star(-180, 60, 60)
               + text(500, 1230, 'Läuft bei mir', 190))

# Urlaub: beach, palm tree, sun
sun = ('<circle cx="-80" cy="-120" r="130" fill="#FFD24D"/>'
       + ''.join(f'<path d="M-170,-340 L-170,-400" stroke="#FFD24D" stroke-width="40" stroke-linecap="round" transform="translate(90,50) rotate({a} -170 -170)"/>' for a in range(0, 360, 45)))
fronds = ''.join(f'<path d="M0,0 Q{dx * 0.5},{-120} {dx},{dy} Q{dx * 0.45},{-40} 0,0 Z" fill="{c}"/>'
                 for dx, dy, c in ((-360, 80, '#3FA34D'), (-300, -200, '#57BF5F'), (40, -340, '#3FA34D'), (330, -160, '#57BF5F'), (380, 120, '#3FA34D')))
palm = ('<path d="M1210,1000 Q1240,560 1080,180" fill="none" stroke="#B07A4A" stroke-width="80" stroke-linecap="round"/>'
        + ''.join(f'<path d="M{1180 + (1000 - y) * -0.12},{y} l70,-20" stroke="#8C5E34" stroke-width="16" stroke-linecap="round"/>' for y in range(880, 300, -110))
        + f'<g transform="translate(1080,180)">{fronds}</g>'
        + '<circle cx="1050" cy="230" r="44" fill="#8C5E34"/><circle cx="1120" cy="240" r="40" fill="#8C5E34"/>')
sand = ('<ellipse cx="520" cy="1010" rx="860" ry="110" fill="#F5D99A"/>'
        '<path d="M-300,1110 Q-200,1060 -100,1110 Q0,1160 100,1110 Q200,1060 300,1110 Q400,1160 500,1110 Q600,1060 700,1110 Q800,1160 900,1110 Q1000,1060 1100,1110 Q1200,1160 1300,1110" '
        'fill="none" stroke="#5BB8E8" stroke-width="40" stroke-linecap="round"/>')
S['urlaub'] = (sun + sand + palm + signet(40, 60, 0.88) + f'<g transform="translate(40,60) scale(0.88)">{eyes("happy")}{mouth("open")}</g>'
               + text(500, 1340, 'Urlaub', 220))


# ---------------------------------------------------------------- seasonal: Weihnachten, Silvester, Ostern, Geburtstag, Halloween
# Props in free colours, flat like the rest of the pack; the signet itself is only moved or scaled.
import math

SANTA, GOLD, PINES = '#D93A3A', '#F7C548', ('#2E8B3E', '#3FA34D', '#57BF5F')
PUMPKIN, PUMPKIND = '#F28C28', '#C96A12'


def snow_d(x, y, r, col='#8FD3F4'):
    d = ''
    for i in range(6):
        a = math.pi / 3 * i + math.pi / 6
        c, s = math.cos(a), math.sin(a)
        d += f'M{x},{y} L{x + r * c:.0f},{y + r * s:.0f} '
        px, py = x + r * 0.58 * c, y + r * 0.58 * s
        for b in (a + 0.8, a - 0.8):
            d += f'M{px:.0f},{py:.0f} L{px + r * 0.32 * math.cos(b):.0f},{py + r * 0.32 * math.sin(b):.0f} '
    return f'<path d="{d}" fill="none" stroke="{col}" stroke-width="{r * 0.16:.0f}" stroke-linecap="round"/>'


def gift_d(x, y, w, h, col=SANTA, rib=GOLD):
    cx = x + w / 2
    return (f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="24" fill="{col}"/>'
            f'<rect x="{cx - 34}" y="{y}" width="68" height="{h}" fill="{rib}"/>'
            f'<rect x="{x - 30}" y="{y - 24}" width="{w + 60}" height="100" rx="24" fill="#B02A2E"/>'
            f'<rect x="{cx - 34}" y="{y - 24}" width="68" height="100" fill="#E0A800"/>'
            f'<path d="M{cx},{y - 24} C{cx - 140},{y - 200} {cx - 220},{y - 24} {cx},{y - 24} Z M{cx},{y - 24} C{cx + 140},{y - 200} {cx + 220},{y - 24} {cx},{y - 24} Z" fill="{rib}"/>'
            f'<circle cx="{cx}" cy="{y - 28}" r="36" fill="#E0A800"/>')


def ball_d(x, y, r, col):
    return (f'<rect x="{x - r * 0.35:.0f}" y="{y - r - 16:.0f}" width="{r * 0.7:.0f}" height="24" rx="6" fill="#C8B26A"/>'
            f'<circle cx="{x}" cy="{y}" r="{r}" fill="{col}"/>'
            f'<ellipse cx="{x - r * 0.38:.0f}" cy="{y - r * 0.38:.0f}" rx="{r * 0.3:.0f}" ry="{r * 0.18:.0f}" fill="#fff" opacity="0.7" '
            f'transform="rotate(-40 {x - r * 0.38:.0f} {y - r * 0.38:.0f})"/>')


TREE = ('M0,150 L140,370 Q0,400 -140,370 Z', 'M0,70 L108,250 Q0,276 -108,250 Z', 'M0,0 L78,140 Q0,160 -78,140 Z')


def tree_d(x, y, s, balls=()):
    return (f'<g transform="translate({x},{y}) scale({s[0]},{s[1]})"><rect x="-24" y="360" width="48" height="62" rx="6" fill="#8C5E34"/>'
            + ''.join(f'<path d="{d}" fill="{c}"/>' for d, c in zip(TREE, PINES))
            + f'<path d="M-112,318 Q0,352 118,300 M-82,206 Q0,236 86,196" fill="none" stroke="{GOLD}" stroke-width="7" stroke-linecap="round"/>'
            + ''.join(ball_d(bx, by, 14, c) for bx, by, c in balls) + '</g>')


def firework_d(x, y, r, col, n=12):
    d = ''.join(f'M{x + r * 0.4 * math.cos(2 * math.pi * i / n):.0f},{y + r * 0.4 * math.sin(2 * math.pi * i / n):.0f} '
                f'L{x + r * math.cos(2 * math.pi * i / n):.0f},{y + r * math.sin(2 * math.pi * i / n):.0f} ' for i in range(n))
    return (f'<path d="{d}" fill="none" stroke="{col}" stroke-width="{r * 0.12:.0f}" stroke-linecap="round"/>'
            + ''.join(f'<circle cx="{x + r * 1.17 * math.cos(2 * math.pi * (i + .5) / n):.0f}" cy="{y + r * 1.17 * math.sin(2 * math.pi * (i + .5) / n):.0f}" '
                      f'r="{r * 0.08:.0f}" fill="{col}"/>' for i in range(0, n, 2)))


def sparkler_d(x0, y0, x1, y1, r):
    rays = ''.join(f'M{x1 + r * 0.12 * math.cos(2 * math.pi * i / 16):.0f},{y1 + r * 0.12 * math.sin(2 * math.pi * i / 16):.0f} '
                   f'L{x1 + (r if i % 2 == 0 else r * 0.62) * math.cos(2 * math.pi * i / 16):.0f},'
                   f'{y1 + (r if i % 2 == 0 else r * 0.62) * math.sin(2 * math.pi * i / 16):.0f} ' for i in range(16))
    return (f'<path d="M{x0},{y0} L{x1},{y1}" stroke="#9AA3AD" stroke-width="26" stroke-linecap="round"/>'
            f'<path d="{rays}" stroke="{GOLD}" stroke-width="{r * 0.09:.0f}" stroke-linecap="round"/>'
            + star(x1, y1, r * 0.42).replace(f'fill="{L}"', 'fill="#FFE08A"')
            + ''.join(f'<circle cx="{x1 + r * 1.22 * math.cos(a):.0f}" cy="{y1 + r * 1.22 * math.sin(a):.0f}" r="{r * 0.06:.0f}" fill="{GOLD}"/>'
                      for a in (0.4, 1.9, 3.3, 4.6, 5.6)))


EGG = 'M0,-60 C34,-60 50,-12 50,16 C50,46 28,62 0,62 C-28,62 -50,46 -50,16 C-50,-12 -34,-60 0,-60 Z'


def egg_d(x, y, s=1.0, base='#8FD3F4', band=GOLD, dots='#E8789B', rot=0, cid='ec'):
    return (f'<g transform="translate({x},{y}) rotate({rot}) scale({s})">'
            f'<clipPath id="{cid}"><path d="{EGG}"/></clipPath><path d="{EGG}" fill="{base}"/>'
            f'<g clip-path="url(#{cid})">'
            f'<path d="M-60,0 L-40,-14 L-20,0 L0,-14 L20,0 L40,-14 L60,0 L60,14 L40,0 L20,14 L0,0 L-20,14 L-40,0 L-60,14 Z" fill="{band}"/>'
            f'<path d="M-60,36 L60,36" stroke="{dots}" stroke-width="9"/>'
            + ''.join(f'<circle cx="{a}" cy="{b}" r="6" fill="{dots}"/>' for a, b in ((-18, -30), (14, -40), (24, -22), (-4, -46)))
            + '<ellipse cx="-26" cy="-8" rx="7" ry="16" fill="#fff" opacity="0.6" transform="rotate(20 -26 -8)"/></g></g>')


def cake_d(x, y, w, h, candles, ch=150):
    cx, n = x + w / 2, 6
    seg = w / n
    out = f'<ellipse cx="{cx}" cy="{y + h}" rx="{w / 2 + 90}" ry="56" fill="#E6E6E6"/>'
    for i, c in enumerate(candles):
        t = y - ch
        out += (f'<rect x="{c - 28}" y="{t}" width="56" height="{ch + 30}" rx="14" fill="{("#8FD3F4", "#B48BE0", "#7BC67B", "#5BB8E8")[i % 4]}"/>'
                f'<path d="M{c - 28},{t + 50} L{c + 28},{t + 24} M{c - 28},{t + 110} L{c + 28},{t + 84}" stroke="#fff" stroke-width="16"/>'
                f'<path d="M{c},{t} L{c},{t - 24}" stroke="{INK}" stroke-width="12"/>'
                f'<path d="M{c},{t - 150} Q{c + 58},{t - 70} {c},{t - 22} Q{c - 58},{t - 70} {c},{t - 150} Z" fill="#FFE08A"/>'
                f'<path d="M{c},{t - 96} Q{c + 24},{t - 58} {c},{t - 36} Q{c - 24},{t - 58} {c},{t - 96} Z" fill="{PUMPKIN}"/>')
    out += f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="44" fill="#F4A6AE"/>'
    d = f'M{x},{y + 44} Q{x},{y} {x + 44},{y} L{x + w - 44},{y} Q{x + w},{y} {x + w},{y + 44} '
    for i in range(n):
        x1 = x + w - i * seg
        d += f'Q{x1 - seg / 2:.0f},{y + 44 + (190 if i % 2 == 0 else 110)} {x1 - seg:.0f},{y + 44} '
    out += f'<path d="{d}Z" fill="#FFF6E8"/>'
    out += ''.join(f'<rect x="{x + w * fx - 12:.0f}" y="{y + h * 0.74 - 26:.0f}" width="24" height="52" rx="12" fill="{c}" '
                   f'transform="rotate({r} {x + w * fx:.0f} {y + h * 0.74:.0f})"/>'
                   for fx, c, r in ((0.1, GOLD, 30), (0.26, '#5BB8E8', -40), (0.42, '#fff', 60), (0.58, GOLD, -20), (0.74, '#5BB8E8', 45), (0.9, '#fff', -50)))
    return out


def pumpkin_d(x, y, s=1.0):
    return (f'<g transform="translate({x},{y}) scale({s})">'
            '<path d="M-8,-80 Q-6,-118 22,-132 L36,-114 Q14,-106 14,-78 Z" fill="#6B8E23"/>'
            f'<ellipse cx="-62" cy="0" rx="72" ry="86" fill="{PUMPKIND}"/><ellipse cx="62" cy="0" rx="72" ry="86" fill="{PUMPKIND}"/>'
            f'<ellipse cx="0" cy="0" rx="74" ry="92" fill="{PUMPKIN}"/>'
            f'<path d="M-66,-22 L-30,-48 L-22,-6 Z M66,-22 L30,-48 L22,-6 Z" fill="{INK}"/>'
            f'<path d="M-74,18 L-48,30 L-32,16 L-16,34 L0,20 L16,34 L32,16 L48,30 L74,18 Q54,76 0,76 Q-54,76 -74,18 Z" fill="{INK}"/></g>')


def bat_d(x, y, s=1.0):
    return (f'<g transform="translate({x},{y}) scale({s})">'
            '<path d="M0,-14 L-8,-26 L-12,-10 Q-30,-30 -70,-22 Q-56,-8 -58,10 Q-44,0 -32,14 Q-22,2 -12,14 Q-6,6 0,10 Q6,6 12,14 Q22,2 32,14 Q44,0 58,10 '
            'Q56,-8 70,-22 Q30,-30 12,-10 L8,-26 Z" fill="#4A3F5C"/>'
            '<circle cx="-5" cy="-6" r="3.5" fill="#fff"/><circle cx="5" cy="-6" r="3.5" fill="#fff"/></g>')


def grass_d(y0, y1, col, x0=-260, x1=1260, step=50):
    pts = ' '.join(f'{x},{y0 if i % 2 else y0 + 70}' for i, x in enumerate(range(x0, x1 + 1, step)))
    return f'<polygon points="{x0},{y1} {pts} {x1},{y1}" fill="{col}" stroke="{col}" stroke-width="20" stroke-linejoin="round"/>'


face = lambda x, y, s, e='happy', m='open': f'<g transform="translate({x},{y}) scale({s})">{eyes(e)}{mouth(m)}</g>'

# Frohe Weihnachten: Santa hat, gift
dhat = (f'<path d="M190,60 Q240,-290 600,-330 Q900,-350 1060,-130 Q1110,-50 1100,60 Q1040,-80 960,-100 Q880,-110 830,60 Z" fill="{SANTA}"/>'
        f'<rect x="130" y="-30" width="740" height="140" rx="70" fill="#F4F4F2" stroke="#D9D9D8" stroke-width="16"/>'
        f'<circle cx="1100" cy="90" r="92" fill="#F4F4F2" stroke="#D9D9D8" stroke-width="16"/>')
S['weihnachten'] = (snow_d(-180, -130, 130) + snow_d(-260, 420, 80) + snow_d(1300, -230, 90) + snow_d(1330, 330, 70)
                    + gift_d(960, 650, 350, 280) + arm([(930, 600), (1050, 760)], w=80)
                    + signet() + eyes('happy') + mouth('open') + dhat + text(500, 1230, 'Frohe Weihnachten', 170))

# signet as the star on top of a little tree
rays = ''.join(f'<path d="M{500 + 290 * math.cos(a):.0f},{-155 + 290 * math.sin(a):.0f} L{500 + 380 * math.cos(a):.0f},{-155 + 380 * math.sin(a):.0f}" '
               f'stroke="{L}" stroke-width="44" stroke-linecap="round"/>' for a in (math.pi * (k / 6) for k in range(-5, 0)))
S['weihnachtsbaum'] = (rays + tree_d(500, 80, (3.4, 2.8), ((-74, 336, SANTA), (66, 342, G), (-40, 226, L), (36, 210, D), (-6, 112, SANTA), (92, 372, D), (-20, 300, GOLD)))
                       + signet(225, -430, 0.55) + face(225, -430, 0.55),
                       '-420 -560 1860 1900')

# Guten Rutsch: fireworks, party hat
S['guten_rutsch'] = (firework_d(-140, -150, 200, GOLD) + firework_d(1150, -140, 220, '#5BB8E8') + firework_d(1260, 480, 120, '#E8789B')
                     + firework_d(-260, 460, 120, '#B48BE0')
                     + signet() + eyes('happy') + mouth('open') + phat + text(500, 1230, 'Guten Rutsch!', 200))

# Frohes neues Jahr: sparkler, 2027
S['neujahr'] = (sparkler_d(1110, 410, 1220, 60, 190) + arm([(930, 560), (1110, 410)], w=80)
                + signet() + eyes('happy') + mouth('open') + text(110, -150, '2027', 250, L, rot=-8)
                + star(-220, 420, 70) + text(500, 1230, 'Frohes neues Jahr!', 160))

# Frohe Ostern: eggs in the grass
S['ostern'] = (signet() + eyes('happy') + mouth('open') + grass_d(840, 1040, '#57BF5F')
               + egg_d(-60, 860, 2.6, '#8FD3F4', GOLD, '#E8789B', -14, 'e1') + egg_d(1080, 850, 2.8, '#B48BE0', GOLD, '#fff', 12, 'e2')
               + egg_d(520, 960, 1.9, '#E8789B', '#fff', GOLD, 4, 'e3')
               + grass_d(930, 1060, '#7BC67B', step=40) + star(-180, 60, 70) + star(1200, 120, 80)
               + text(500, 1280, 'Frohe Ostern', 210))

# holds up a painted egg
S['osterei'] = (arm([(930, 580), (1060, 470)], w=80) + egg_d(1200, 290, 4.4, '#8FD3F4', GOLD, '#E8789B', 8, 'e1')
                + f'<circle cx="1060" cy="470" r="72" fill="{G}"/>'
                + signet() + eyes('dot', 34, -14) + mouth('open')
                + star(-200, 80, 80) + star(1330, -120, 70) + star(-150, 700, 50))

# Alles Gute: cake with candles
S['geburtstag'] = (conf + signet() + eyes('happy') + mouth('open')
                   + cake_d(60, 730, 880, 300, (180, 300, 690, 810))
                   + text(500, 1340, 'Alles Gute!', 230))

# Buh!: with a pumpkin
S['halloween'] = (bat_d(-140, -160, 2.8) + bat_d(1170, -200, 2.2) + bat_d(1260, 240, 1.4)
                  + signet() + eyes('dot', 22, 26) + mouth('o')
                  + pumpkin_d(1060, 880, 2.4)
                  + text(500, 1360, 'Buh!', 320))


# ---------------------------------------------------------------- developer everyday: tickets, PRs, CI, breaks
BEFORE_DEV = set(S)
GR, BL, PU = '#2E9E5B', '#2F6FDE', '#7C5CE0'
base = lambda e='happy', m='open', dx=0, dy=0: signet() + eyes(e, dx, dy) + mouth(m)
cap = lambda s, c=G, size=190, y=1240: text(500, y, s, size, c)
RA = arm([(930, 560), (1100, 500), (1160, 400)], w=80)
def card(x, y, rot, c, extra=''): return (f'<g transform="translate({x},{y}) rotate({rot})"><rect x="-210" y="-270" width="420" height="540" rx="40" fill="#fff" stroke="{G}" stroke-width="26"/>'
    f'<rect x="-210" y="-270" width="420" height="120" rx="40" fill="{c}"/><path d="M-130,-60 L130,-60 M-130,40 L130,40 M-130,140 L30,140" stroke="#B9B9B8" stroke-width="30" stroke-linecap="round"/>{extra}</g>')

S['ticket_angelegt'] = card(1170, 130, 10, BL) + arm([(930, 560), (1050, 500), (1090, 390)], w=80) + base() + f'<circle cx="1330" cy="-140" r="110" fill="{GR}" stroke="#fff" stroke-width="24"/><path d="M1330,-195 L1330,-85 M1275,-140 L1385,-140" stroke="#fff" stroke-width="36" stroke-linecap="round"/>' + cap('Ticket angelegt', size=165)
lap = ('<path d="M110,700 L890,700 L930,1010 L70,1010 Z" fill="#8A939C"/><path d="M170,750 L830,750 L855,960 L145,960 Z" fill="#B8C0C8"/>' + CH_L.join(['<g transform="translate(400,800) scale(5)">', '</g>']) + CH_R.join(['<g transform="translate(530,800) scale(5)">', '</g>'])
       + '<rect x="-20" y="1005" width="1040" height="56" rx="28" fill="#686867"/>')
gear = lambda x, y, r, c: ''.join(f'<rect x="{x-r*.2}" y="{y-r*1.3}" width="{r*.4}" height="{r*.6}" rx="{r*.1}" fill="{c}" transform="rotate({a} {x} {y})"/>' for a in range(0, 360, 45)) + f'<circle cx="{x}" cy="{y}" r="{r}" fill="{c}"/><circle cx="{x}" cy="{y}" r="{r*.42}" fill="#fff"/>'
S['in_progress'] = gear(1190, 130, 150, BL) + gear(1350, 390, 100, L) + signet() + eyes('dot', 0, 34) + lap + cap('In Progress', y=1260)
barrier = ('<rect x="-80" y="780" width="70" height="300" fill="#8A939C"/><rect x="1010" y="780" width="70" height="300" fill="#8A939C"/><clipPath id="b"><rect x="-240" y="730" width="1480" height="200" rx="40"/></clipPath><g clip-path="url(#b)"><rect x="-240" y="730" width="1480" height="200" fill="#fff"/>'
           + ''.join(f'<path d="M{x},730 L{x+150},730 L{x+50},930 L{x-100},930 Z" fill="{RED}"/>' for x in range(-250, 1300, 300)) + f'</g><rect x="-240" y="730" width="1480" height="200" rx="40" fill="none" stroke="{RED}" stroke-width="22"/>')
S['blockiert'] = signet() + sad_face() + barrier + cap('Blockiert', RED, 210, 1290)
branch = lambda c: f'<g fill="none" stroke="{c}" stroke-width="46" stroke-linecap="round"><path d="M1130,-60 L1130,250 M1370,250 L1370,70 Q1370,-110 1250,-110"/></g><path d="M1270,-210 L1160,-110 L1270,-10 Z" fill="{c}"/>' + ''.join(f'<circle cx="{x}" cy="{y}" r="62" fill="#fff" stroke="{c}" stroke-width="40"/>' for x, y in ((1130, -110), (1130, 310), (1370, 310)))
S['pr_offen'] = f'<rect x="990" y="-270" width="520" height="700" rx="70" fill="#fff" stroke="{GR}" stroke-width="26"/>' + branch(GR).replace('M1270,-210 L1160,-110 L1270,-10 Z', 'M1290,-190 L1205,-110 L1290,-30 Z') + arm([(930, 600), (1060, 560), (1130, 470)], w=80) + base('dot', 'open', 26, -10) + cap('PR ist offen', GR)
stamp = f'<g transform="rotate(-10 500 860)"><rect x="-120" y="720" width="1240" height="300" rx="50" fill="#fff" stroke="{GR}" stroke-width="40"/>' + text(500, 932, 'APPROVED', 182, GR) + '</g>'
S['approved'] = signet(0, -120) + face(0, -120, 1) + stamp
arrows = f'<g fill="none" stroke-width="80" stroke-linecap="round"><path d="M-420,480 L-120,480" stroke="{BL}"/><path d="M1420,480 L1120,480" stroke="{PU}"/></g><path d="M-170,350 L0,480 L-170,610 Z" fill="{BL}"/><path d="M1170,350 L1000,480 L1170,610 Z" fill="{PU}"/>'
bolt = f'<path d="M540,-380 L350,-70 L480,-70 L420,190 L670,-160 L530,-160 L620,-380 Z" fill="{GOLD}" stroke="#fff" stroke-width="20" stroke-linejoin="round"/>'
S['merge_konflikt'] = arrows + signet() + eyes('panic') + mouth('o') + bolt + cap('Merge-Konflikt', RED, 180)
pipe = lambda cs: f'<path d="M0,1080 L1000,1080" stroke="{G}" stroke-width="34"/>' + ''.join(f'<circle cx="{x}" cy="1080" r="95" fill="{c}" stroke="#fff" stroke-width="22"/><path d="{("M%d,1080 l30,32 l58,-64"%(x-42)) if c==GR else ("M%d,1045 l70,70 m0,-70 l-70,70"%(x-35))}" fill="none" stroke="#fff" stroke-width="30" stroke-linecap="round" stroke-linejoin="round"/>' for x, c in zip((0, 333, 667, 1000), cs))
S['ci_gruen'] = arm([(70, 560), (-130, 380), (-170, 220)], w=80) + arm([(930, 560), (1130, 380), (1170, 220)], w=80) + base() + pipe([GR]*4) + cap('CI ist grün', GR, 200, 1390)
S['ci_rot'] = signet() + sad_face() + pipe([GR, GR, RED, RED]) + cap('CI ist rot', RED, 200, 1390)
bug = ('<g transform="translate(1110,760) rotate(-14)">' + f'<path d="M-120,-70 L-230,-130 M-130,20 L-250,20 M-110,100 L-220,180 M120,-70 L230,-130 M130,20 L250,20 M110,100 L220,180 M-50,-170 L-100,-260 M50,-170 L100,-260" stroke="{INK}" stroke-width="28" stroke-linecap="round"/>'
       f'<circle cx="0" cy="-130" r="84" fill="{INK}"/><ellipse cx="0" cy="40" rx="150" ry="180" fill="{RED}"/><path d="M0,-135 L0,220" stroke="{INK}" stroke-width="20"/>' + ''.join(f'<circle cx="{x}" cy="{y}" r="28" fill="{INK}"/>' for x, y in ((-75,-30),(75,-30),(-80,80),(80,80))) + '<circle cx="-32" cy="-150" r="20" fill="#fff"/><circle cx="32" cy="-150" r="20" fill="#fff"/></g>')
S['bug_gefunden'] = signet() + eyes('dot', 30, 34) + mouth('o') + bug + cap('Bug gefunden', RED, 185, 1290)
shrug = arm([(70, 600), (-130, 640), (-230, 470)], w=80) + arm([(930, 600), (1130, 640), (1230, 470)], w=80)
S['bei_mir_gehts'] = shrug + base('dot', 'smile', 0, -34) + cap('Bei mir geht’s', size=185)
S['rollback'] = (f'<path d="M1180,760 A640,640 0 1,0 -100,740" fill="none" stroke="{BL}" stroke-width="80" stroke-linecap="round"/><path d="M-290,700 L90,700 L-110,930 Z" fill="{BL}"/>' + signet(80, 90, .84) + face(80, 90, .84, 'panic', 'flat') + cap('Rollback!', BL, 220))
bub = lambda x, y, w, c, f=1: f'<rect x="{x}" y="{y}" width="{w}" height="230" rx="100" fill="{c}"/><path d="M{x+w*(.3 if f>0 else .7)},{y+200} l{-60*f},120 l{150*f},-110 Z" fill="{c}"/>' + ''.join(f'<circle cx="{x+w/2+d}" cy="{y+115}" r="28" fill="#fff"/>' for d in (-90, 0, 90))
S['daily'] = bub(-330, -110, 440, BL, 1) + bub(890, -110, 440, GR, -1) + signet(220, -60, .56) + face(220, -60, .56) + signet(-330, 250, .56) + face(-330, 250, .56, 'dot', 'open') + signet(770, 250, .56) + face(770, 250, .56, 'dot', 'smile') + cap('Daily', size=270, y=1060)
hp = f'<path d="M40,330 Q20,-190 500,-200 Q980,-190 960,330" fill="none" stroke="{INK}" stroke-width="70" stroke-linecap="round"/><rect x="-70" y="250" width="180" height="330" rx="80" fill="{PU}"/><rect x="890" y="250" width="180" height="330" rx="80" fill="{PU}"/>'
S['fokuszeit'] = signet() + eyes('closed') + mouth('smile') + hp + ''.join(f'<g transform="translate({x},{y})"><ellipse cx="0" cy="0" rx="46" ry="36" fill="{PU}"/><path d="M40,0 L40,-170 L110,-130" fill="none" stroke="{PU}" stroke-width="24" stroke-linecap="round"/></g>' for x, y in ((1200, 60), (-260, 100))) + cap('Fokuszeit', PU, 210)
pizza = f'<g transform="translate(1180,300) rotate(14)"><path d="M-220,-210 Q0,-320 220,-210 L0,300 Z" fill="{GOLD}"/><path d="M-230,-190 Q0,-310 230,-190" fill="none" stroke="#C98B55" stroke-width="80" stroke-linecap="round"/><circle cx="-70" cy="-90" r="46" fill="{RED}"/><circle cx="80" cy="-70" r="46" fill="{RED}"/><circle cx="5" cy="70" r="42" fill="{RED}"/></g>'
S['mittag'] = pizza + arm([(930, 620), (1080, 640), (1150, 540)], w=80) + base('happy', 'open') + cap('Mittagspause', size=185)
S['rueckfrage'] = text(1180, 180, '?', 560, BL, rot=12) + text(-190, 100, '?', 340, L, rot=-14) + arm([(930, 620), (1060, 760), (800, 800)], w=80) + base('dot', 'flat', 24, -34) + cap('Rückfrage', BL, 210)
S['schau_ich_an'] = (signet() + ''.join(f'<circle cx="{x}" cy="230" r="170" fill="#fff" stroke="{INK}" stroke-width="44"/><circle cx="{x+30}" cy="250" r="70" fill="{INK}"/><circle cx="{x+56}" cy="222" r="22" fill="#fff"/>' for x in (264, 736)) + f'<path d="M434,220 L566,220" stroke="{INK}" stroke-width="44"/>' + mouth('smile') + cap('Schau ich mir an', size=165))

for k in set(S) - BEFORE_DEV:   # wider props, so a larger canvas
    S[k] = (S[k], '-560 -620 2200 2200')


if __name__ == '__main__':
    for k, v in S.items():
        inner, vb = v if isinstance(v, tuple) else (v, '-420 -420 1860 1920')
        with open(os.path.join(HERE, f'{k}.svg'), 'w') as f:
            f.write(svg(inner, vb))
    print(' '.join(S))
