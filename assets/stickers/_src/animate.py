#!/usr/bin/env python3
"""Renders animated stickers: a list of SVG frames -> one looping, 512x512, transparent animated WebP.

Same look as render.py (white sticker border, soft shadow, trimmed and fitted into 480 px on a 512 canvas), but the
crop box and the scale are computed once for all frames of a sticker (union bounding box), so nothing jitters.
Needs rsvg-convert, ImageMagick 7 (magick) and img2webp (libwebp) on PATH.

Used by the per-pack anim.py scripts:  python3 _src/<pack>/anim.py [key ...]
"""
import math, os, shutil, subprocess, tempfile
from concurrent.futures import ThreadPoolExecutor

MAX_KB = 300
POOL = ThreadPoolExecutor(max(2, (os.cpu_count() or 4)))


def run(*a):
    subprocess.run(a, check=True)


def out(*a):
    return subprocess.run(a, check=True, capture_output=True, text=True).stdout.strip()


def _trim_box(png):
    """Trim box of one PNG as (x0, y0, x1, y1)."""
    w, h, x, y = map(int, out('magick', png, '-format', '%@', 'info:').replace('x', '+').split('+'))
    return x, y, x + w, y + h


def _union(boxes):
    return min(b[0] for b in boxes), min(b[1] for b in boxes), max(b[2] for b in boxes), max(b[3] for b in boxes)


def _crop(box):
    x0, y0, x1, y1 = box
    return f'{x1 - x0}x{y1 - y0}+{x0}+{y0}'


def _border_shadow(a, crop, d, border=22):
    """render.py's border and shadow steps on one frame, after a fixed crop instead of -trim."""
    p = lambda n: f'{d}.{n}.png'
    run('magick', a, '-crop', crop, '+repage', '-bordercolor', 'none', '-border', '60', p('b'))
    run('magick', p('b'), '-alpha', 'extract', '-threshold', '8%', '-blur', f'0x{border / 2.05:.1f}', '-threshold', '2%',
        '-blur', '0x1.2', p('m'))
    run('magick', p('m'), '-fill', 'white', '-colorize', '100', p('m'), '-alpha', 'off', '-compose', 'CopyOpacity',
        '-composite', p('w'))
    run('magick', p('b'), p('w'), '-compose', 'DstOver', '-composite', '-colorspace', 'sRGB', '-type', 'TrueColorAlpha', p('c'))
    run('magick', p('c'), '(', '+clone', '-background', 'black', '-shadow', '28x7+0+7', ')', '+swap',
        '-background', 'none', '-layers', 'merge', '+repage', d)
    for n in 'bmwc':
        os.remove(p(n))


def render_anim(frames, dst, delay=70, quality=80, keep=None):
    """frames: list of complete SVG documents. Writes the animated WebP to dst; returns (KB, quality used).
    keep: optional directory that receives the final 512x512 PNG frames (f000.png …) for checking."""
    with tempfile.TemporaryDirectory() as t:
        n = len(frames)
        svgs, a, d, f = ([os.path.join(t, f'{k}{i:03d}.{e}') for i in range(n)] for k, e in
                         (('s', 'svg'), ('a', 'png'), ('d', 'png'), ('f', 'png')))
        for path, s in zip(svgs, frames):
            with open(path, 'w') as fh:
                fh.write(s)
        list(POOL.map(lambda i: run('rsvg-convert', '-w', '1024', '-h', '1024', '-b', 'none', svgs[i], '-o', a[i]), range(n)))
        crop = _crop(_union(list(POOL.map(_trim_box, a))))           # one crop box for all frames
        list(POOL.map(lambda i: _border_shadow(a[i], crop, d[i]), range(n)))
        crop2 = _crop(_union(list(POOL.map(_trim_box, d))))           # one trim box after border + shadow
        list(POOL.map(lambda i: run('magick', d[i], '-crop', crop2, '+repage', '-filter', 'Lanczos', '-resize', '480x480',
                                    '-background', 'none', '-gravity', 'center', '-extent', '512x512', f'PNG32:{f[i]}'), range(n)))
        q, how = quality, 'img2webp'
        run('img2webp', '-loop', '0', '-lossy', '-q', str(q), '-m', '6', '-d', str(delay), *f, '-o', dst)
        kb = os.path.getsize(dst) / 1024
        while kb > MAX_KB and q > 40:
            # Much motion: whole frames change and the lossless alpha of the soft shadow dominates. Encode every frame
            # with lossy alpha (cwebp -alpha_q) and mux them as full frames (no blending, no disposal).
            how = 'cwebp+webpmux'
            w = [x[:-4] + '.webp' for x in f]
            list(POOL.map(lambda i: run('cwebp', '-quiet', '-m', '6', '-q', str(q), '-alpha_q', '40', f[i], '-o', w[i]), range(n)))
            mux = ['webpmux']
            for x in w:
                mux += ['-frame', x, f'+{delay}+0+0+0-b']
            run(*mux, '-loop', '0', '-bgcolor', '0,0,0,0', '-o', dst)
            kb = os.path.getsize(dst) / 1024
            q -= 10
        q = q + 10 if how != 'img2webp' else q
        if keep:
            os.makedirs(keep, exist_ok=True)
            for i, src in enumerate(f):
                shutil.copy(src, os.path.join(keep, f'f{i:03d}.png'))
        return round(kb), f'{how} q{q}'


# ---------------------------------------------------------------- small motion helpers (t in [0, 1))
def wave(t, k=1, ph=0.0):
    """sin over k full periods per loop, phase ph in loop fractions."""
    return math.sin(2 * math.pi * (k * t - ph))


def ease(u):
    u = min(1.0, max(0.0, u))
    return u * u * (3 - 2 * u)


def pop(t, t0, dur=0.12):
    """0 before t0, overshooting scale-in to 1 over dur."""
    u = (t - t0) / dur
    if u <= 0:
        return 0.0
    if u >= 1:
        return 1.0
    c1 = 1.9   # ease-out-back
    return 1 + (c1 + 1) * (u - 1) ** 3 + c1 * (u - 1) ** 2


def life(u, edge=0.15):
    """Scale factor for a particle with loop phase u: grows in over the first edge, shrinks out over the last."""
    return max(0.0, min(1.0, u / edge, (1 - u) / edge))


def g(inner, tx=0, ty=0, rot=0, cx=0, cy=0, s=1.0, sx=None, sy=None):
    """Wrap SVG in a transform: rotate/scale about (cx, cy), then translate."""
    tr = []
    if tx or ty:
        tr.append(f'translate({tx:.2f},{ty:.2f})')
    if rot:
        tr.append(f'rotate({rot:.2f} {cx:.2f} {cy:.2f})')
    sx = s if sx is None else sx
    sy = s if sy is None else sy
    if sx != 1 or sy != 1:
        tr.append(f'translate({cx:.2f},{cy:.2f}) scale({sx:.4f},{sy:.4f}) translate({-cx:.2f},{-cy:.2f})')
    return f'<g transform="{" ".join(tr)}">{inner}</g>' if tr else inner


def strip(keep, dst, n=6):
    """A filmstrip of n evenly spaced frames from a keep directory."""
    fr = sorted(x for x in os.listdir(keep) if x.endswith('.png'))
    pick = [os.path.join(keep, fr[round(i * len(fr) / n)]) for i in range(n)]
    run('magick', 'montage', *pick, '-tile', f'{n}x1', '-geometry', '256x256+4+4', '-background', '#d8dde3', dst)


def main(A, svg, pack_dir, argv):
    """A: {key: (fn(t) -> inner svg, frames, delay ms, body)}. Renders the keys in argv (default all)."""
    keep_root = os.environ.get('ANIM_KEEP')
    for k in (argv or list(A)):
        fn, n, delay, _ = A[k]
        frames = [svg(fn(i / n)) for i in range(n)]
        keep = os.path.join(keep_root, k) if keep_root else None
        kb, q = render_anim(frames, os.path.join(pack_dir, k + '.webp'), delay, keep=keep)
        if keep:
            strip(keep, os.path.join(keep_root, k + '-strip.png'))
        print(k, n, 'frames', delay, 'ms', kb, 'KB', q, flush=True)
