#!/usr/bin/env python3
"""Logo für leere Seiten und Geburtstagshut, im Stil der Sticker (dicke dunkle Kontur, Glanzlichter).

Aus dem App-Logo (assets/logo/vector/logo_standalone.svg, ohne den Kasten) werden drei Gesichter, dazu einzelne Teile, die die App
selbst bewegt (Lupe, ein „Z“ zum Schlafen, Partyhut am Avatar):

  logo_face_awake.png    Logo mit offenen Augen (leer, „noch nichts hier“)
  logo_face_curious.png  Augen schauen nach rechts unten zur Lupe (keine Treffer)
  logo_face_asleep.png   geschlossene Augen (offline)
  logo_magnifier.png     Lupe
  logo_z.png             ein „Z“, die App zeichnet drei davon, die nacheinander aufsteigen
  logo_party_hat.png     Partyhut für das Bild einer Person, die heute Geburtstag hat

Aufruf: python3 gen.py   (schreibt die PNGs in den Ordner darüber; braucht rsvg-convert)
"""
import os
import subprocess
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.dirname(HERE)
LOGO = os.path.join(HERE, '..', '..', 'vector', 'logo_standalone.svg')

INK = '#261386'  # Dunkelviolett aus dem Logo, für Augen und Mund
OUTLINE = '#1C0D4A'  # Kontur der Teile im Sticker-Stil
ORANGE = '#F2A93B'  # Ring des Logos
PURPLE = '#3B25B5'
EDGE = '#FFFFFF'  # weißer Sticker-Rand, damit die Teile auch auf dunklem Grund stehen
PX = 4  # Pixel je Einheit


BOX = '<rect x="4" y="4" width="92" height="92" rx="21" fill="url(#bg)"/>'
RING = '<g transform="rotate(-18 50 47)"><ellipse cx="50" cy="47" rx="40" ry="11" fill="none" stroke="{c}" stroke-width="{w}"/></g>'
BUBBLE = ('<rect x="30" y="33" width="40" height="34" rx="11" fill="{c}" stroke="{c}" stroke-width="{w}" stroke-linejoin="round"/>'
          '<path d="M35 61 L31 76 L46 67 Z" fill="{c}" stroke="{c}" stroke-width="{w}" stroke-linejoin="round"/>')


LINE = 2.2  # Dicke der dunklen Kontur, überall gleich


def silhouette(color, grow):
    """Ring und Blase als eine Fläche, um [grow] Einheiten nach außen gewachsen."""
    return (RING.format(c=color, w=7.2 + 2 * grow) + BUBBLE.format(c=color, w=2 * grow))


def logo_with(face):
    """Das Logo als Figur: ohne den Kasten des App-Symbols, dafür mit dunkler Kontur und weißem
    Sticker-Rand wie die Saison-Figuren, damit es auf hellem und dunklem Grund steht."""
    svg = open(LOGO).read().strip()
    assert svg.endswith('</svg>')
    outline = ('<g transform="translate(50 50) scale(0.97) translate(-50 -50)">'
               + silhouette(EDGE, LINE * 2) + silhouette(OUTLINE, LINE) + '</g>')
    # Die Blase bekommt ihre eigene Kontur über dem hinteren Ring, sonst stößt Weiß ohne Linie an Orange.
    bubble_line = BUBBLE.format(c=OUTLINE, w=2 * LINE)
    # Statt der Lücke, die das Logo um den vorderen Ring in die Blase schneidet, läuft der Ring mit einer
    # Kontur so dick wie außen über die Blase.
    front = '<path d="M10 47 A40 11 0 0 0 90 47" fill="none" stroke="#F2A93B" stroke-width="7.2"></path>'
    # Nur im Mittelteil: an den Ringenden ergäbe der Rand der Linie eine Naht quer über dem Orange.
    front_line = ('<clipPath id="mid"><rect x="16" y="0" width="68" height="100"/></clipPath>'
                  f'<path d="M10 47 A40 11 0 0 0 90 47" fill="none" stroke="{OUTLINE}" '
                  f'stroke-width="{7.2 + 2 * LINE}" clip-path="url(#mid)"/>')
    bubble = '<rect x="30" y="33" width="40" height="34" rx="11" fill="#FFFFFF"></rect>'
    for part, replacement in ((BOX, outline), ('<g mask="url(#k)">', '<g>'), (bubble, bubble_line + bubble),
                              (front, front_line + front)):
        assert svg.count(part) == 1, part
        svg = svg.replace(part, replacement)
    return svg[:-len('</svg>')] + face + '</svg>'


def eye_open(cx, cy, dx=0.0, dy=0.0):
    return (f'<ellipse cx="{cx + dx}" cy="{cy + dy}" rx="3.1" ry="3.9" fill="{INK}"/>'
            f'<circle cx="{cx + dx - 1.0}" cy="{cy + dy - 1.4}" r="1.15" fill="#FFFFFF"/>'
            f'<circle cx="{cx + dx + 1.0}" cy="{cy + dy + 1.3}" r="0.5" fill="#FFFFFF"/>')


def eye_closed(cx, cy):
    return (f'<path d="M{cx - 3.2},{cy - 0.6} Q{cx},{cy + 2.6} {cx + 3.2},{cy - 0.6}" fill="none" '
            f'stroke="{INK}" stroke-width="1.6" stroke-linecap="round"/>')


def blush(cx, cy):
    return f'<ellipse cx="{cx}" cy="{cy}" rx="2.6" ry="1.5" fill="#FF8FB1" fill-opacity="0.55"/>'


EYES = (43.0, 57.0, 42.5)  # linkes x, rechtes x, y


def face(kind):
    lx, rx, y = EYES
    if kind == 'asleep':
        eyes = eye_closed(lx, y + 1) + eye_closed(rx, y + 1)
        mouth = f'<ellipse cx="50" cy="48.6" rx="1.3" ry="1.1" fill="{INK}"/>'
    elif kind == 'curious':
        eyes = eye_open(lx, y, 0.9, 0.6) + eye_open(rx, y, 0.9, 0.6)
        mouth = (f'<path d="M48.2,48.4 Q50.3,49.8 52.4,48.2" fill="none" stroke="{INK}" stroke-width="1.4" '
                 f'stroke-linecap="round"/>')
    else:
        eyes = eye_open(lx, y) + eye_open(rx, y)
        mouth = (f'<path d="M47.4,47.8 Q50,50.4 52.6,47.8" fill="none" stroke="{INK}" stroke-width="1.5" '
                 f'stroke-linecap="round"/>')
    return f'<g>{eyes}{blush(38.4, 47.4)}{blush(61.2, 46.4)}{mouth}</g>'


def magnifier():
    # Glas links oben, Griff nach rechts unten; Kontur zuerst, darüber die Flächen.
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 60 60">
<path d="M40,40 L49,49" stroke="{EDGE}" stroke-width="18" stroke-linecap="round"/>
<circle cx="22" cy="22" r="18" fill="none" stroke="{EDGE}" stroke-width="5"/>
<path d="M33,33 L49,49" stroke="{OUTLINE}" stroke-width="13" stroke-linecap="round"/>
<path d="M33,33 L49,49" stroke="{ORANGE}" stroke-width="7" stroke-linecap="round"/>
<path d="M42,42 L48,48" stroke="#D88A1C" stroke-width="7" stroke-linecap="round"/>
<circle cx="22" cy="22" r="15" fill="#E4F4FF" fill-opacity="0.45" stroke="{OUTLINE}" stroke-width="5"/>
<circle cx="22" cy="22" r="11.8" fill="none" stroke="{PURPLE}" stroke-width="1.8"/>
<path d="M13.5,18 A9.5,9.5 0 0 1 20,12.4" fill="none" stroke="#FFFFFF" stroke-width="2.6" stroke-linecap="round"/>
<circle cx="14" cy="23.5" r="1.3" fill="#FFFFFF"/>
</svg>'''


def letter_z():
    d = 'M5,6 H19 L5,18 H19'
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">
<path d="{d}" fill="none" stroke="{EDGE}" stroke-width="9.6" stroke-linecap="round" stroke-linejoin="round"/>
<path d="{d}" fill="none" stroke="{OUTLINE}" stroke-width="6.4" stroke-linecap="round" stroke-linejoin="round"/>
<path d="{d}" fill="none" stroke="#CFC6FF" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M6.5,6 H11" stroke="#FFFFFF" stroke-width="1.2" stroke-linecap="round"/>
</svg>'''


def party_hat():
    # Kegel mit Streifen, Bommel oben, gebogener Rand unten. Spitze bei (30,12), Rand bei y≈60.
    cone = 'M30,12 L52,58 Q30,66 8,58 Z'
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 -3 60 75">
<defs><clipPath id="c"><path d="{cone}"/></clipPath></defs>
<path d="{cone}" fill="{EDGE}" stroke="{EDGE}" stroke-width="11" stroke-linejoin="round"/>
<circle cx="30" cy="10" r="10.5" fill="{EDGE}"/>
<path d="{cone}" fill="{OUTLINE}" stroke="{OUTLINE}" stroke-width="7" stroke-linejoin="round"/>
<path d="{cone}" fill="{ORANGE}"/>
<g clip-path="url(#c)">
<path d="M10,30 L50,20 M6,46 L56,34 M4,62 L58,50" stroke="{PURPLE}" stroke-width="6"/>
<circle cx="24" cy="40" r="2" fill="#FFFFFF"/><circle cx="38" cy="52" r="2" fill="#FFFFFF"/>
<circle cx="33" cy="27" r="1.6" fill="#FFFFFF"/>
<path d="M27,20 L18,44" stroke="#FFFFFF" stroke-opacity="0.6" stroke-width="2.4" stroke-linecap="round"/>
</g>
<path d="M8,58 Q30,66 52,58" fill="none" stroke="#FFD86B" stroke-width="4" stroke-linecap="round"/>
<circle cx="30" cy="10" r="8" fill="{OUTLINE}"/>
<circle cx="30" cy="10" r="5.2" fill="#FFD86B"/>
<circle cx="28" cy="8" r="1.6" fill="#FFFFFF"/>
</svg>'''


def render(name, svg, width, height):
    with tempfile.NamedTemporaryFile('w', suffix='.svg', delete=False) as f:
        f.write(svg)
        tmp = f.name
    try:
        subprocess.run(['rsvg-convert', '-w', str(width * PX), '-h', str(height * PX), tmp, '-o',
                        os.path.join(OUT, f'{name}.png')], check=True)
    finally:
        os.unlink(tmp)


def main():
    for kind in ('awake', 'curious', 'asleep'):
        render(f'logo_face_{kind}', logo_with(face(kind)), 100, 100)
    render('logo_magnifier', magnifier(), 60, 60)
    render('logo_z', letter_z(), 24, 24)
    render('logo_party_hat', party_hat(), 60, 75)


if __name__ == '__main__':
    main()
