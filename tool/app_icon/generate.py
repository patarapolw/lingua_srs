"""Generates the app icon (design K: a 文 card and a 가 card) for every
platform: Android, iOS, macOS, Windows and the web demo.

Run from the repo root, with network access (it fetches the two glyphs from
Google Fonts) and Node with Playwright (for the PNGs):

    pip install fonttools brotli skia-pathops pillow
    python3 tool/app_icon/generate.py

It writes the glyphs as outlines, so no output depends on an installed font:

- tool/app_icon/app_icon.svg: the icon on the 108-unit adaptive-icon grid, for
  reference and for other platforms later.
- Android: an adaptive icon (vector foreground, solid background, and a
  monochrome layer for themed icons on Android 13+), plus the bitmap
  ic_launcher.png for launchers older than Android 8.
- web/: the PWA icons (plain and maskable) and favicon.png.
- iOS: every size in AppIcon.appiconset, square and opaque (iOS rounds the
  corners itself).
- macOS: every size in AppIcon.appiconset, a rounded square with a margin
  and a shadow, as on Apple's icon grid.
- Windows: app_icon.ico, with a rounded square at each size it holds.

Linux has no icon to replace: the Flutter runner sets none.

The glyphs come from Noto Sans SC and Noto Sans KR Bold (SIL Open Font
License 1.1).
"""

import io
import json
import os
import subprocess
import tempfile
import urllib.parse
import urllib.request

import pathops
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.misc.transform import Transform
from fontTools.ttLib import TTFont
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))

BACKGROUND = '#3F51B5'  # The app's seed colour (lib/main.dart).
CARD = '#FFFFFF'
ACCENT = '#FFC107'
INK = '#1A1C2E'

# (glyph, font family, card x, y, rotation in degrees, card fill, glyph fill)
CARD_W, CARD_H, CARD_R = 26, 36, 6
GLYPH_SIZE = 19
CARDS = [
    ('文', 'Noto Sans SC', 30, 32, -7, CARD, BACKGROUND),
    ('가', 'Noto Sans KR', 52, 40, 7, ACCENT, INK),
]
# The 가 card's outline, in the background colour, keeps the cards apart.
OUTLINE = 1.5

_UA = ('Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
       '(KHTML, like Gecko) Chrome/120 Safari/537.36')


def _fetch(url):
    request = urllib.request.Request(url, headers={'User-Agent': _UA})
    with urllib.request.urlopen(request) as response:
        return response.read()


def _font(family, text):
    """The bold font of [family], cut down to [text]."""
    css = _fetch('https://fonts.googleapis.com/css2?family=' +
                 urllib.parse.quote(family) + ':wght@700&text=' +
                 urllib.parse.quote(text)).decode()
    url = css.split('url(')[1].split(')')[0]
    return TTFont(io.BytesIO(_fetch(url)))


def _rounded_rect(pen, x, y, w, h, r):
    k = r * 0.5523
    pen.moveTo((x + r, y))
    pen.lineTo((x + w - r, y))
    pen.curveTo((x + w - r + k, y), (x + w, y + r - k), (x + w, y + r))
    pen.lineTo((x + w, y + h - r))
    pen.curveTo((x + w, y + h - r + k), (x + w - r + k, y + h), (x + w - r, y + h))
    pen.lineTo((x + r, y + h))
    pen.curveTo((x + r - k, y + h), (x, y + h - r + k), (x, y + h - r))
    pen.lineTo((x, y + r))
    pen.curveTo((x, y + r - k), (x + r - k, y), (x + r, y))
    pen.closePath()


def _rotation(degrees, cx, cy):
    import math
    return Transform().translate(cx, cy).rotate(math.radians(degrees)).translate(-cx, -cy)


def _shapes():
    """For each card, its outline and its glyph's, as simplified paths."""
    shapes = []
    for glyph, family, x, y, degrees, card_fill, glyph_fill in CARDS:
        rotate = _rotation(degrees, x + CARD_W / 2, y + CARD_H / 2)

        card = pathops.Path()
        _rounded_rect(TransformPen(card.getPen(), rotate), x, y, CARD_W, CARD_H, CARD_R)

        font = _font(family, glyph)
        name = font.getBestCmap()[ord(glyph)]
        glyph_set = font.getGlyphSet()
        scale = GLYPH_SIZE / font['head'].unitsPerEm
        advance = glyph_set[name].width * scale
        # Centred on the card; the baseline sits as text-anchor="middle" with
        # a baseline 7 units below the card's centre put it in the design.
        place = Transform(scale, 0, 0, -scale,
                          x + CARD_W / 2 - advance / 2, y + CARD_H / 2 + 7)
        text = pathops.Path()
        glyph_set[name].draw(TransformPen(text.getPen(), rotate.transform(place)))
        text.simplify()
        shapes.append((card, card_fill, text, glyph_fill))
    return shapes


def _d(path):
    pen = SVGPathPen(None, ntos=lambda v: ('%.2f' % v).rstrip('0').rstrip('.'))
    path.draw(pen)
    return pen.getCommands()


def _outlined(path, width):
    """[path] grown by [width] on every side."""
    stroke = pathops.Path()
    stroke.addPath(path)
    stroke.stroke(width * 2, pathops.LineCap.BUTT_CAP, pathops.LineJoin.ROUND_JOIN, 4)
    return pathops.op(path, stroke, pathops.PathOp.UNION)


def _monochrome(shapes):
    """The icon in one colour: each card with its glyph cut out, and the cards
    kept apart by a gap where the foreground has the 가 card's outline."""
    (card1, _, text1, _), (card2, _, text2, _) = shapes
    first = pathops.op(card1, text1, pathops.PathOp.DIFFERENCE)
    first = pathops.op(first, _outlined(card2, OUTLINE), pathops.PathOp.DIFFERENCE)
    second = pathops.op(card2, text2, pathops.PathOp.DIFFERENCE)
    return pathops.op(first, second, pathops.PathOp.UNION)


def _svg(shapes, background=True):
    parts = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 108 108">']
    if background:
        parts.append(f'<rect width="108" height="108" fill="{BACKGROUND}"/>')
    for i, (card, card_fill, text, glyph_fill) in enumerate(shapes):
        outline = (f' stroke="{BACKGROUND}" stroke-width="{OUTLINE}"' if i == 1 else '')
        parts.append(f'<path d="{_d(card)}" fill="{card_fill}"{outline}/>')
        parts.append(f'<path d="{_d(text)}" fill="{glyph_fill}"/>')
    parts.append('</svg>')
    return '\n'.join(parts) + '\n'


def _vector(paths):
    lines = ['<?xml version="1.0" encoding="utf-8"?>',
             '<!-- Generated by tool/app_icon/generate.py: edit that, not this. -->',
             '<vector xmlns:android="http://schemas.android.com/apk/res/android"',
             '    android:width="108dp"', '    android:height="108dp"',
             '    android:viewportWidth="108"', '    android:viewportHeight="108">']
    for d, fill, stroke in paths:
        lines.append('    <path')
        lines.append(f'        android:fillColor="{fill}"')
        if stroke:
            lines.append(f'        android:strokeColor="{stroke}"')
            lines.append(f'        android:strokeWidth="{OUTLINE}"')
        lines.append(f'        android:pathData="{d}" />')
    lines.append('</vector>')
    return '\n'.join(lines) + '\n'


def _write(path, text):
    full = os.path.join(ROOT, path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    with open(full, 'w', encoding='utf-8') as f:
        f.write(text)


def main():
    shapes = _shapes()
    _write('tool/app_icon/app_icon.svg', _svg(shapes))

    res = 'android/app/src/main/res/'
    foreground = []
    for i, (card, card_fill, text, glyph_fill) in enumerate(shapes):
        foreground.append((_d(card), card_fill, BACKGROUND if i == 1 else None))
        foreground.append((_d(text), glyph_fill, None))
    _write(res + 'drawable/ic_launcher_foreground.xml', _vector(foreground))
    _write(res + 'drawable/ic_launcher_monochrome.xml',
           _vector([(_d(_monochrome(shapes)), '#FF000000', None)]))
    _write(res + 'values/ic_launcher_background.xml',
           '<?xml version="1.0" encoding="utf-8"?>\n'
           '<!-- Generated by tool/app_icon/generate.py: edit that, not this. -->\n'
           '<resources>\n'
           f'    <color name="ic_launcher_background">{BACKGROUND}</color>\n'
           '</resources>\n')
    _write(res + 'mipmap-anydpi-v26/ic_launcher.xml',
           '<?xml version="1.0" encoding="utf-8"?>\n'
           '<!-- Generated by tool/app_icon/generate.py: edit that, not this. -->\n'
           '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
           '    <background android:drawable="@color/ic_launcher_background" />\n'
           '    <foreground android:drawable="@drawable/ic_launcher_foreground" />\n'
           '    <monochrome android:drawable="@drawable/ic_launcher_monochrome" />\n'
           '</adaptive-icon>\n')

    # Bitmaps. "circle" and "rounded" show the 72-unit middle that adaptive
    # icons show; "maskable" shows enough of the grid that the cards sit in
    # the web's maskable safe zone (a circle of 40% of the width).
    densities = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}
    jobs = [(res + f'mipmap-{name}/ic_launcher.png', size, 'circle')
            for name, size in densities.items()]
    jobs += [('web/icons/Icon-192.png', 192, 'rounded'),
             ('web/icons/Icon-512.png', 512, 'rounded'),
             ('web/icons/Icon-maskable-192.png', 192, 'maskable'),
             ('web/icons/Icon-maskable-512.png', 512, 'maskable'),
             ('web/favicon.png', 32, 'rounded')]

    ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset/'
    ios_files = _asset_catalog(ios)
    jobs += [(ios + name, size, 'square') for name, size in ios_files.items()]
    macos = 'macos/Runner/Assets.xcassets/AppIcon.appiconset/'
    jobs += [(macos + name, size, 'macos')
             for name, size in _asset_catalog(macos).items()]

    with tempfile.TemporaryDirectory() as tmp:
        ico_sizes = [16, 24, 32, 48, 64, 128, 256]
        ico_parts = [os.path.join(tmp, f'{size}.png') for size in ico_sizes]
        spec = {'svg': _svg(shapes),
                'jobs': [{'out': os.path.join(ROOT, out), 'size': size, 'shape': shape}
                         for out, size, shape in jobs] +
                        [{'out': out, 'size': size, 'shape': 'rounded'}
                         for out, size in zip(ico_parts, ico_sizes)]}
        subprocess.run(['node', os.path.join(HERE, 'render.js')],
                       input=json.dumps(spec).encode(), check=True)

        images = [Image.open(part) for part in ico_parts]
        images[-1].save(os.path.join(ROOT, 'windows/runner/resources/app_icon.ico'),
                        sizes=[(s, s) for s in ico_sizes], append_images=images[:-1])

    # The App Store refuses an icon with an alpha channel.
    for name in ios_files:
        path = os.path.join(ROOT, ios + name)
        Image.open(path).convert('RGB').save(path)


def _asset_catalog(folder):
    """Each file an Xcode AppIcon.appiconset lists, with its size in pixels."""
    with open(os.path.join(ROOT, folder, 'Contents.json'), encoding='utf-8') as f:
        images = json.load(f)['images']
    return {image['filename']:
            round(float(image['size'].split('x')[0]) * int(image['scale'][:-1]))
            for image in images if 'filename' in image}


if __name__ == '__main__':
    main()
