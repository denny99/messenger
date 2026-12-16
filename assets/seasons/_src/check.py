#!/usr/bin/env python3
"""Prüft die Saison-Szenen unter assets/seasons/<id>/ und baut auf Wunsch Vorschauen.

  python3 check.py [season ...]                    prüft scene.json, Dateien, Querflüge und Ruhelagen
  python3 check.py --preview <dir> [season ...]    dazu Kontaktbogen und Ebenenbögen in <dir>

Geprüft wird: jede scene.json ist gültig, jede genannte Datei existiert und passt im Seitenverhältnis zu ihrem
Rechteck, jedes cross beginnt und endet außerhalb der Szene (eine Seite links, die andere rechts), keine Ebene ragt im
Ruhezustand aus der Szene (außer um die Weite ihres drift).

Die Vorschau setzt Hintergrund und Ebenen zu Zeitpunkten zusammen, wie die App sie zeigt: phase in Sekunden zieht den
Zyklus vor, glow beginnt bei t = 0 auf min, blink ist am Anfang des Zyklus an, hop ist ein Sprung je seconds, cross darf
über das Ende der Periode laufen. Braucht rsvg-convert und ImageMagick 7 (magick).
"""
import base64
import functools
import json
import math
import os
import random
import struct
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SEASONS = ['newyear', 'winter', 'spring', 'easter', 'summer', 'autumn', 'halloween', 'christmas']
MODES = ('light', 'dark')
SIZES = {'portrait': (390, 844), 'landscape': (1280, 800)}
KINDS = {'snow', 'leaves', 'petals', 'none'}
FONT = next((['-font', f] for f in ('/System/Library/Fonts/Geneva.ttf', '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf')
             if os.path.isfile(f)), [])
MOTION = {
    'cross': ('period', 'active', 'delay', 'from', 'to'),
    'bob': ('amp', 'seconds', 'phase'),
    'hop': ('height', 'seconds', 'phase'),
    'sway': ('deg', 'seconds', 'phase'),
    'drift': ('dx', 'seconds', 'phase'),
    'glow': ('min', 'max', 'seconds', 'phase'),
    'blink': ('seconds', 'on', 'phase'),
    'rise': ('dy', 'seconds', 'phase'),
    'burst': ('period', 'delay', 'rocket', 'bloom', 'from'),
}


def webp_size(path):
    with open(path, 'rb') as fh:
        head = fh.read(30)
    if head[:4] != b'RIFF' or head[8:12] != b'WEBP':
        raise ValueError('kein WebP')
    kind = head[12:16]
    if kind == b'VP8X':
        w = int.from_bytes(head[24:27], 'little') + 1
        h = int.from_bytes(head[27:30], 'little') + 1
    elif kind == b'VP8L':
        b = int.from_bytes(head[21:25], 'little')
        w, h = (b & 0x3FFF) + 1, ((b >> 14) & 0x3FFF) + 1
    else:
        w, h = struct.unpack('<HH', head[26:30])
        w, h = w & 0x3FFF, h & 0x3FFF
    return w, h


def num(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool)


def check_season(season):
    errs = []
    folder = os.path.join(ROOT, season)
    path = os.path.join(folder, 'scene.json')
    try:
        scene = json.load(open(path))
    except (OSError, ValueError) as e:
        return [f'{season}: scene.json nicht lesbar: {e}'], None

    def err(msg):
        errs.append(f'{season}: {msg}')

    def need_file(name, where):
        if not isinstance(name, str) or not os.path.isfile(os.path.join(folder, name)):
            err(f'{where}: Datei fehlt: {name}')
            return None
        return webp_size(os.path.join(folder, name))

    if scene.get('season') != season:
        err(f'season ist {scene.get("season")!r}')
    pa = scene.get('particles', {'kind': 'none'})
    if pa.get('kind') not in KINDS:
        err(f'particles.kind {pa.get("kind")!r}')
    elif pa['kind'] != 'none':
        if not (isinstance(pa.get('count'), int) and pa['count'] > 0):
            err('particles.count')
        for key in ('size', 'fallSeconds'):
            v = pa.get(key)
            if not (isinstance(v, list) and len(v) == 2 and all(num(x) and x > 0 for x in v) and v[0] <= v[1]):
                err(f'particles.{key}: {v}')
        sp = pa.get('sprites', {})
        if not sp or any(m not in MODES or not isinstance(l, list) or not l for m, l in sp.items()):
            err('particles.sprites')
        for m, l in sp.items():
            for f in l:
                need_file(f, f'particles.{m}')
    ors = scene.get('orientations', {})
    if set(ors) != set(SIZES):
        err(f'orientations: {sorted(ors)}')
    for fmt, o in ors.items():
        W, H = SIZES.get(fmt, (0, 0))
        if o.get('size') != [W, H]:
            err(f'{fmt}.size {o.get("size")}')
        bg = o.get('background', {})
        for m in MODES:
            s = need_file(bg.get(m), f'{fmt}.background.{m}')
            if s and abs(s[0] / s[1] - W / H) > 0.01:
                err(f'{fmt}.background.{m}: Seitenverhältnis {s}')
        ids = set()
        for l in o.get('layers', []):
            lid = l.get('id')
            where = f'{fmt}/{lid}'
            if not isinstance(lid, str) or lid in ids:
                err(f'{where}: id fehlt oder doppelt')
            ids.add(lid)
            modes = l.get('modes', list(MODES))
            if not modes or any(m not in MODES for m in modes):
                err(f'{where}: modes {modes}')
            rect = l.get('rect')
            if not (isinstance(rect, list) and len(rect) == 4 and all(num(v) for v in rect) and rect[2] > 0 and rect[3] > 0):
                err(f'{where}: rect {rect}')
                continue
            x, y, w, h = rect
            anchor = l.get('anchor', [0.5, 0.5])
            if not (isinstance(anchor, list) and len(anchor) == 2 and all(num(v) and -0.01 <= v <= 1.01 for v in anchor)):
                err(f'{where}: anchor {anchor}')
            frames = l.get('frames', {})
            if set(frames) != set(modes):
                err(f'{where}: frames für {sorted(frames)}, modes {modes}')
            for m, lst in frames.items():
                if not isinstance(lst, list) or not lst:
                    err(f'{where}: frames.{m} leer')
                    continue
                if len(lst) > 1 and not (num(l.get('frameSeconds')) and l['frameSeconds'] > 0):
                    err(f'{where}: frameSeconds fehlt')
                for f in lst:
                    s = need_file(f, where)
                    if s and abs(s[0] / s[1] - w / h) > 0.02 * (w / h) + 0.5 / min(s):
                        err(f'{where}: {f} {s[0]}x{s[1]} passt nicht zu {w}x{h}')
            motion = l.get('motion', [])
            if not isinstance(motion, list):
                err(f'{where}: motion')
                continue
            types = [mo.get('type') for mo in motion]
            for mo in motion:
                t = mo.get('type')
                if t not in MOTION:
                    err(f'{where}: Bewegung {t!r} unbekannt')
                    continue
                for key in MOTION[t]:
                    v = mo.get(key, 0 if key == 'phase' else None)
                    if key in ('from', 'to'):
                        if not (isinstance(v, list) and len(v) == 2 and all(num(q) for q in v)):
                            err(f'{where}: {t}.{key}')
                    elif not num(v):
                        err(f'{where}: {t}.{key} fehlt')
                if t == 'cross':
                    fx, tx = mo['from'][0], mo['to'][0]
                    out_l = lambda px: px + w <= 0
                    out_r = lambda px: px >= W
                    if not ((out_l(fx) and out_r(tx)) or (out_r(fx) and out_l(tx))):
                        err(f'{where}: cross beginnt oder endet in der Szene ({fx} → {tx})')
                    if [x, y] != mo['from']:
                        err(f'{where}: rect steht nicht am Start des cross')
                if t == 'blink' and not 0 < mo['on'] < 1:
                    err(f'{where}: blink.on {mo["on"]}')
                if t == 'glow' and not 0 <= mo['min'] <= mo['max'] <= 1:
                    err(f'{where}: glow min/max')
            if 'cross' in types:
                continue
            # Am Rand stehende Teile sind auf die Szene plus 6 Einheiten beschnitten, damit beim Wiegen keine Lücke
            # aufgeht; Wolken und Nebel dürfen um die Weite ihres drift hinausreichen.
            slack = 9 + max([abs(mo['dx']) for mo in motion if mo.get('type') == 'drift'] or [0])
            if x < -slack or x + w > W + slack or y < -9 or y + h > H + 9:
                err(f'{where}: ragt aus der Szene: {rect}')
    return errs, scene


# ---------------------------------------------------------------- Vorschau

def wave01(t, mo):
    sec = mo['seconds']
    return ((t + mo.get('phase', 0)) % sec) / sec


def state(l, t):
    """Lage einer Ebene zum Zeitpunkt t: None, wenn unsichtbar."""
    x, y, w, h = l['rect']
    st = dict(dx=0.0, dy=0.0, rot=0.0, scale=1.0, op=1.0, spark=None)
    for mo in l.get('motion', []):
        typ = mo['type']
        if typ == 'cross':
            p = mo['period']
            local = (t - mo['delay']) % p
            if local >= mo['active']:
                return None
            f = local / mo['active']
            st['dx'] += mo['from'][0] + (mo['to'][0] - mo['from'][0]) * f - x
            st['dy'] += mo['from'][1] + (mo['to'][1] - mo['from'][1]) * f - y
        elif typ == 'burst':
            local = (t - mo['delay']) % mo['period']
            cx, cy = x + w / 2, y + h / 2
            if local < mo['rocket']:
                f = local / mo['rocket']
                fx, fy = mo['from']
                st['spark'] = (fx + (cx - fx) * f, fy + (cy - fy) * f)
                st['op'] = 0
            elif local < mo['rocket'] + mo['bloom']:
                f = (local - mo['rocket']) / mo['bloom']
                st['scale'] = 0.2 + 0.8 * min(1, f / 0.45)
                st['op'] *= 1 if f < 0.6 else max(0, 1 - (f - 0.6) / 0.4)
            else:
                return None
        elif typ == 'bob':
            st['dy'] += mo['amp'] * math.sin(2 * math.pi * wave01(t, mo))
        elif typ == 'hop':
            st['dy'] -= mo['height'] * abs(math.sin(math.pi * wave01(t, mo)))
        elif typ == 'sway':
            st['rot'] += mo['deg'] * math.sin(2 * math.pi * wave01(t, mo))
        elif typ == 'drift':
            st['dx'] += mo['dx'] * math.sin(2 * math.pi * wave01(t, mo))
        elif typ == 'glow':
            f = 0.5 - 0.5 * math.cos(2 * math.pi * wave01(t, mo))
            st['op'] *= mo['min'] + (mo['max'] - mo['min']) * f
        elif typ == 'blink':
            st['op'] *= 1 if wave01(t, mo) < mo['on'] else 0
        elif typ == 'rise':
            f = wave01(t, mo)
            st['dy'] += mo['dy'] * f
            st['op'] *= 1 - f
    return st


def frame_at(l, mode, t):
    lst = l['frames'][mode]
    if len(lst) == 1:
        return lst[0]
    return lst[int(t / l['frameSeconds']) % len(lst)]


@functools.cache
def data_uri(path):
    """Bild als data-URI: rsvg-convert lädt Dateien nur aus dem Ordner der SVG-Datei."""
    return 'data:image/webp;base64,' + base64.b64encode(open(path, 'rb').read()).decode()


def compose(season, scene, fmt, mode, t, zoom, out, particles=True):
    folder = os.path.join(ROOT, season)
    o = scene['orientations'][fmt]
    W, H = o['size']
    parts = [f'<image href="{data_uri(f'{folder}/{o["background"][mode]}')}" width="{W}" height="{H}"/>']
    for l in o['layers']:
        if mode not in l['modes']:
            continue
        st = state(l, t)
        if st is None:
            continue
        x, y, w, h = l['rect']
        if st['spark']:
            sx, sy = st['spark']
            parts.append(f'<circle cx="{sx:.1f}" cy="{sy:.1f}" r="3" fill="#FFF3C4"/>'
                         f'<circle cx="{sx:.1f}" cy="{sy + 8:.1f}" r="1.8" fill="#FFF3C4" opacity="0.6"/>')
        if st['op'] <= 0.01:
            continue
        ax, ay = x + w * l['anchor'][0], y + h * l['anchor'][1]
        tr = f'translate({st["dx"]:.2f} {st["dy"]:.2f})'
        if st['rot']:
            tr += f' rotate({st["rot"]:.3f} {ax:.2f} {ay:.2f})'
        if st['scale'] != 1:
            cx, cy = x + w / 2, y + h / 2
            tr += f' translate({cx:.2f} {cy:.2f}) scale({st["scale"]:.3f}) translate({-cx:.2f} {-cy:.2f})'
        parts.append(f'<g transform="{tr}" opacity="{st["op"]:.3f}"><image href="{data_uri(f'{folder}/{frame_at(l, mode, t)}')}" '
                     f'x="{x}" y="{y}" width="{w}" height="{h}" preserveAspectRatio="none"/></g>')
    pa = scene.get('particles', {})
    if particles and pa.get('kind', 'none') != 'none' and mode in pa['sprites']:
        r = random.Random(f'{season}{fmt}{t}')
        sp = pa['sprites'][mode]
        for i in range(pa['count']):
            f = sp[i % len(sp)]
            sw, sh = webp_size(os.path.join(folder, f))
            size = r.uniform(*pa['size'])
            w, h = (size, size * sh / sw) if sw >= sh else (size * sw / sh, size)
            px, py = r.uniform(0, W), r.uniform(0, H)
            parts.append(f'<image href="{data_uri(f'{folder}/{f}')}" x="{px - w / 2:.1f}" y="{py - h / 2:.1f}" width="{w:.1f}" height="{h:.1f}" '
                         f'transform="rotate({r.uniform(-40, 40):.0f} {px:.1f} {py:.1f})"/>')
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W * zoom:.0f}" height="{H * zoom:.0f}">'
           + ''.join(parts) + '</svg>')
    with tempfile.NamedTemporaryFile('w', suffix='.svg', delete=False) as fh:
        fh.write(svg)
    subprocess.run(['rsvg-convert', fh.name, '-o', out], check=True)
    os.unlink(fh.name)


def pick_times(scene, fmt):
    """t0: nichts zieht vorbei (oder so wenig wie möglich); t1: mitten im ersten cross bzw. burst."""
    layers = scene['orientations'][fmt]['layers']
    events = [(l, mo) for l in layers for mo in l.get('motion', []) if mo['type'] in ('cross', 'burst')]
    if not events:
        return 0.0, 6.0
    l, mo = events[0]
    if mo['type'] == 'cross':
        t1 = (mo['delay'] + mo['active'] * 0.5) % mo['period']
    else:
        t1 = mo['delay'] + mo['rocket'] + mo['bloom'] * 0.4
    best = None
    for i in range(0, 240):
        t = i * 0.5
        vis = sum(1 for l, mo in events if (s := state(l, t)) is not None and (s['op'] > 0.05 or s['spark']))
        if best is None or vis < best[0]:
            best = (vis, t)
    return best[1], t1


def preview(seasons, scenes, outdir):
    tmp = tempfile.mkdtemp(prefix='season-preview-')
    os.makedirs(outdir, exist_ok=True)
    rows = []
    for season in seasons:
        scene = scenes[season]
        cells = []
        for fmt, zoom in (('portrait', 0.4), ('landscape', 0.3)):
            t0, t1 = pick_times(scene, fmt)
            for mode in MODES:
                for tag, t in (('a', t0), ('b', t1)):
                    png = os.path.join(outdir, 'szenen', f'{season}_{fmt}_{mode}_{tag}.png')
                    os.makedirs(os.path.dirname(png), exist_ok=True)
                    compose(season, scene, fmt, mode, t, 1 if fmt == 'portrait' else 0.75, png)
                    small = os.path.join(tmp, f'{season}_{fmt}_{mode}_{tag}.png')
                    subprocess.run(['magick', png, '-resize', f'{int((390 if fmt == "portrait" else 1280) * zoom)}x',
                                    '-bordercolor', 'white', '-border', '3', small], check=True)
                    cells.append(small)
        row = os.path.join(tmp, f'row_{season}.png')
        subprocess.run(['magick', *cells, '-background', 'white', '-gravity', 'center', '+append',
                        '-gravity', 'west', '-splice', '110x0', *FONT, '-pointsize', '20',
                        '-annotate', '+8+0', season, row], check=True)
        rows.append(row)
        # Ebenenbogen: alle Teile einzeln auf Schachbrett.
        folder = os.path.join(ROOT, season)
        parts = sorted(f for f in os.listdir(folder) if f.endswith('.webp') and not f.startswith('bg_'))
        subprocess.run(['magick', 'montage', *FONT, '-label', '%t', *[os.path.join(folder, f) for f in parts],
                        '-texture', 'pattern:checkerboard', '-background', '#DDDDDD', '-geometry', '180x120>+6+6',
                        '-tile', '8x', '-pointsize', '11', os.path.join(outdir, f'teile_{season}.png')], check=True)
    head = os.path.join(tmp, 'head.png')
    subprocess.run(['magick', '-size', '2200x34', 'xc:white', *FONT, '-pointsize', '18', '-gravity', 'west',
                    '-annotate', '+120+0', 'Hochformat: hell ruhig, hell Querflug, dunkel ruhig, dunkel Querflug  |  '
                    'Querformat: dasselbe', head], check=True)
    subprocess.run(['magick', head, *rows, '-background', 'white', '-gravity', 'west', '-append', '+repage',
                    os.path.join(outdir, 'kontaktbogen.png')], check=True)


def main():
    args = sys.argv[1:]
    out = None
    if args[:1] == ['--preview']:
        out, args = args[1], args[2:]
    seasons = args or SEASONS
    errs, scenes = [], {}
    for s in seasons:
        e, scene = check_season(s)
        errs += e
        scenes[s] = scene
    flat = [f for f in os.listdir(ROOT) if f.endswith('.webp')]
    if flat:
        errs.append(f'alte flache Dateien unter assets/seasons/: {", ".join(sorted(flat)[:4])} …')
    total = sum(os.path.getsize(os.path.join(ROOT, s, f)) for s in seasons if os.path.isdir(os.path.join(ROOT, s))
                for f in os.listdir(os.path.join(ROOT, s)))
    for e in errs:
        print(e)
    print(f'{len(seasons)} Szenen, {total / 1024 / 1024:.2f} MB, {len(errs)} Fehler')
    if out and all(scenes.values()):
        preview(seasons, scenes, out)
        print(f'Vorschau: {out}')
    sys.exit(1 if errs else 0)


if __name__ == '__main__':
    main()
