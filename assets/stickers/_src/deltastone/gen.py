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


if __name__ == '__main__':
    for k, v in S.items():
        inner, vb = v if isinstance(v, tuple) else (v, '-420 -420 1860 1920')
        with open(os.path.join(HERE, f'{k}.svg'), 'w') as f:
            f.write(svg(inner, vb))
    print(' '.join(S))
