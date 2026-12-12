"""Google Play FEATURE GRAPHIC: one 1024x500 PNG, the same for every locale.

The App Store header's title (header_page.py, « week » variant) reframed for
Play: 点点 over "Dian Dian" on the app's dotted background, one row of mood
dots under it, the last one still empty. Drawn at 4x and shrunk, so the
pixel font stays sharp. Everything sits in the centre: Play may crop the
edges or lay a play button over the middle only when a video is attached
(there is none).

Run (needs Pillow):
    python3 marketing/feature_graphic.py "/path/to/output/dir"
"""
import os, sys
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import BG, TITLE, SUBTITLE, EMPTY, DOT_BORDER, PALETTES, dotted_background  # noqa: E402
from header_page import title_block  # noqa: E402

S = 4
W, H = 1024 * S, 500 * S


def render(out):
    img = Image.new('RGBA', (W, H), BG)
    dotted_background(img, step=150, radius=9, scale=0.9)
    d = ImageDraw.Draw(img)
    f_cjk, f_lat, cjk, lat, gap, cw, ch, lw, lh = title_block(size=600)
    r, step, row_gap = 34, 108, 130
    block_h = ch + gap + lh + row_gap + r
    top = (H - block_h) / 2
    d.text((W / 2 - cw / 2 - cjk[0], top - cjk[1]), '点点', font=f_cjk, fill=TITLE)
    d.text((W / 2 - lw / 2 - lat[0], top + ch + gap - lat[1]), 'Dian Dian', font=f_lat, fill=SUBTITLE)
    # seven days of mood under the title, today still to fill
    pal = PALETTES['MOOD']
    colors = [pal[3], pal[2], pal[1], pal[1], pal[4], pal[2], None]
    y = top + ch + gap + lh + row_gap
    sx = W / 2 - step * 3
    for i, c in enumerate(colors):
        x = sx + i * step
        if c:
            d.ellipse([x - r, y - r, x + r, y + r], fill=c)
        else:
            d.ellipse([x - r, y - r, x + r, y + r], fill=EMPTY, outline=DOT_BORDER, width=5)
    img = img.convert('RGB').resize((1024, 500), Image.LANCZOS)
    img.save(out, 'PNG', optimize=True)
    print(out, img.size)
    return img


if __name__ == '__main__':
    out_dir = sys.argv[1]
    os.makedirs(out_dir, exist_ok=True)
    render(f'{out_dir}/feature-1024x500.png')
