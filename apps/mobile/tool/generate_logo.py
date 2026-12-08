#!/usr/bin/env python3
"""Generates the ClipperCut logo files (SVG + PNG) into assets/.

    pip install cairosvg fonttools
    python3 tool/generate_logo.py

The mark is a play button that has been cut in two by a diagonal slash. The wordmark text is
converted to outlines (Poppins Bold), so the SVG renders the same everywhere without the font.
"""
import os
import sys

import cairosvg
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LOGO_DIR = os.path.join(ROOT, "assets", "logo")
ICON_DIR = os.path.join(ROOT, "assets", "icon")
FONT_CANDIDATES = [
    "/usr/share/fonts/truetype/google-fonts/Poppins-Bold.ttf",
    "/usr/share/fonts/opentype/inter/Inter-Bold.otf",
]

BG_TOP, BG_BOTTOM = "#1B1B2F", "#0B0B12"
CYAN_1, CYAN_2 = "#6DF0FF", "#18C8DA"
PURPLE_1, PURPLE_2 = "#9A80FF", "#6C4DF6"

# Slash line through the play triangle, and how far each half slides along / away from it.
TRIANGLE = "392,312 392,712 742,512"
LINE_A, LINE_B = (731.4, 0.0), (292.6, 1024.0)
LEFT_CLIP = "0,0 731.4,0 292.6,1024 0,1024"
RIGHT_CLIP = "731.4,0 1024,0 1024,1024 292.6,1024"
SHIFT_LEFT = (-5, -24)
SHIFT_RIGHT = (5, 24)

DEFS = f"""
    <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="{BG_TOP}"/><stop offset="1" stop-color="{BG_BOTTOM}"/>
    </linearGradient>
    <linearGradient id="cyan" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="{CYAN_1}"/><stop offset="1" stop-color="{CYAN_2}"/>
    </linearGradient>
    <linearGradient id="purple" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="{PURPLE_1}"/><stop offset="1" stop-color="{PURPLE_2}"/>
    </linearGradient>
    <clipPath id="clipLeft"><polygon points="{LEFT_CLIP}"/></clipPath>
    <clipPath id="clipRight"><polygon points="{RIGHT_CLIP}"/></clipPath>
"""


def mark():
    """The cut play button, drawn in a 1024x1024 space."""
    tri = lambda g: (
        f'<polygon points="{TRIANGLE}" fill="url(#{g})" stroke="url(#{g})" '
        f'stroke-width="44" stroke-linejoin="round"/>'
    )
    return f"""
    <g transform="translate({SHIFT_LEFT[0]} {SHIFT_LEFT[1]})"><g clip-path="url(#clipLeft)">{tri('cyan')}</g></g>
    <g transform="translate({SHIFT_RIGHT[0]} {SHIFT_RIGHT[1]})"><g clip-path="url(#clipRight)">{tri('purple')}</g></g>
"""


def svg(width, height, view_box, body):
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" '
        f'viewBox="{view_box}">\n  <defs>{DEFS}  </defs>\n{body}\n</svg>\n'
    )


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
    print("wrote", os.path.relpath(path, ROOT))


def png(svg_text, path, size):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    cairosvg.svg2png(bytestring=svg_text.encode(), write_to=path, output_width=size, output_height=size)
    print("wrote", os.path.relpath(path, ROOT))


def text_outline(font, text, x, y, size, fill):
    """Text as a single SVG <path> (outlines), baseline at y, left edge at x."""
    glyphs = font.getGlyphSet()
    cmap = font.getBestCmap()
    scale = size / font["head"].unitsPerEm
    kern_x = x
    parts = []
    for ch in text:
        name = cmap[ord(ch)]
        pen = SVGPathPen(glyphs)
        glyphs[name].draw(TransformPen(pen, (scale, 0, 0, -scale, kern_x, y)))
        parts.append(pen.getCommands())
        kern_x += glyphs[name].width * scale
    return f'<path d="{" ".join(parts)}" fill="{fill}"/>', kern_x


def main():
    # 1) App icon, rounded (for display / store listing)
    rounded = svg(
        1024, 1024, "0 0 1024 1024",
        f'  <rect width="1024" height="1024" rx="228" fill="url(#bg)"/>{mark()}',
    )
    write(os.path.join(LOGO_DIR, "clippercut_icon.svg"), rounded)
    png(rounded, os.path.join(LOGO_DIR, "clippercut_icon.png"), 512)

    # 2) Full-bleed square icon (launcher icon source: Android/iOS apply their own mask)
    square = svg(1024, 1024, "0 0 1024 1024", f'  <rect width="1024" height="1024" fill="url(#bg)"/>{mark()}')
    write(os.path.join(ICON_DIR, "app_icon.svg"), square)
    png(square, os.path.join(ICON_DIR, "app_icon.png"), 1024)

    # 3) Adaptive icon foreground: transparent, mark scaled into the safe zone (inner ~60%)
    s = 0.60
    off = (1024 - 1024 * s) / 2
    fg = svg(
        1024, 1024, "0 0 1024 1024",
        f'  <g transform="translate({off} {off}) scale({s})">{mark()}</g>',
    )
    write(os.path.join(ICON_DIR, "app_icon_foreground.svg"), fg)
    png(fg, os.path.join(ICON_DIR, "app_icon_foreground.png"), 1024)

    # 4) Horizontal logo with outlined wordmark
    font_path = next((p for p in FONT_CANDIDATES if os.path.exists(p)), None)
    if not font_path:
        sys.exit("No font found for the wordmark; edit FONT_CANDIDATES")
    font = TTFont(font_path)
    size = 150
    base_y = 258
    clipper, x_end = text_outline(font, "Clipper", 330, base_y, size, "#FFFFFF")
    cut, x_end = text_outline(font, "Cut", x_end, base_y, size, CYAN_2)
    width = int(x_end + 90)
    body = (
        f'  <rect width="{width}" height="360" rx="56" fill="url(#bg)"/>\n'
        f'  <g transform="translate(-86 -56) scale(0.5)">{mark()}</g>\n'
        f"  {clipper}\n  {cut}"
    )
    write(os.path.join(LOGO_DIR, "clippercut_logo.svg"), svg(width, 360, f"0 0 {width} 360", body))
    with open(os.path.join(LOGO_DIR, "clippercut_logo.svg"), encoding="utf-8") as f:
        cairosvg.svg2png(bytestring=f.read().encode(), write_to=os.path.join(LOGO_DIR, "clippercut_logo_preview.png"), output_width=width)
    print("wrote assets/logo/clippercut_logo_preview.png")


if __name__ == "__main__":
    main()
