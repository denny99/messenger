#!/usr/bin/env python3
"""Renders hand-made sticker SVGs to 512x512 WebP stickers with a white sticker border and a soft shadow.

Usage:  python3 render.py <svg_dir> <out_dir> [key ...]
Needs rsvg-convert and ImageMagick 7 (magick) on PATH.
"""
import os, subprocess, sys, tempfile


def run(*a):
    subprocess.run(a, check=True)


def render(svg, out, border=22, quality=86):
    with tempfile.TemporaryDirectory() as t:
        p = lambda n: os.path.join(t, n)
        run('rsvg-convert', '-w', '1024', '-h', '1024', '-b', 'none', svg, '-o', p('a.png'))
        run('magick', p('a.png'), '-trim', '+repage', '-bordercolor', 'none', '-border', '60', p('b.png'))
        run('magick', p('b.png'), '-alpha', 'extract', '-threshold', '8%', '-blur', f'0x{border / 2.05:.1f}', '-threshold', '2%',
            '-blur', '0x1.2', p('m.png'))
        run('magick', p('m.png'), '-fill', 'white', '-colorize', '100', p('m.png'), '-alpha', 'off', '-compose', 'CopyOpacity',
            '-composite', p('w.png'))
        run('magick', p('b.png'), p('w.png'), '-compose', 'DstOver', '-composite', '-colorspace', 'sRGB', '-type', 'TrueColorAlpha', p('c.png'))
        run('magick', p('c.png'), '(', '+clone', '-background', 'black', '-shadow', '28x7+0+7', ')', '+swap',
            '-background', 'none', '-layers', 'merge', '+repage', p('d.png'))
        run('magick', p('d.png'), '-trim', '+repage', '-filter', 'Lanczos', '-resize', '480x480', '-background', 'none',
            '-gravity', 'center', '-extent', '512x512', '-define', 'webp:method=6', '-define', 'webp:alpha-quality=95',
            '-quality', str(quality), out)


if __name__ == '__main__':
    src, dst = sys.argv[1], sys.argv[2]
    os.makedirs(dst, exist_ok=True)
    keys = sys.argv[3:] or sorted(f[:-4] for f in os.listdir(src) if f.endswith('.svg'))
    for k in keys:
        out = os.path.join(dst, k + '.webp')
        render(os.path.join(src, k + '.svg'), out)
        print(k, os.path.getsize(out) // 1024, 'KB')
