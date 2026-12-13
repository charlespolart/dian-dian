"""What the videos add to the recordings: the caption stickers, the paper
around the screen and the end card. Nothing here imitates the app's screen.
"""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from common import BG, DOT_BG, CARD, CARD_BORDER, TITLE, SUBTITLE, TEXT, EMPTY, DOT_BORDER, ACCENT, PALETTES, FONT_PIXEL, FONT_PIXEL_R, FONT_CJK, ICON  # noqa: E402

W, H = 1080, 1920
# Where text is clear of every platform's buttons and captions (TikTok,
# Reels, Shorts, Pinterest), from the tools research.
SAFE = (65, 270, 885, 1130)
# The widest a line centred in the frame may be and stay inside SAFE.
TEXT_WIDTH = 2 * (SAFE[2] - W // 2)


def text_image(text, px, fill, font=FONT_PIXEL):
    """`text` (lines split on \\n, centred) in the pixel font at `px`, on a
    transparent image cut to the ink. Silkscreen is drawn on an 8-unit grid:
    any size but a multiple of 8 blurs its pixels, so it is refused."""
    if px % 8:
        raise ValueError(f'{px} px: the pixel font is drawn at multiples of 8')
    f = ImageFont.truetype(font, px)
    lines = text.split('\n')
    boxes = [f.getbbox(line) for line in lines]
    cap = f.getbbox('H')
    cap_h, pitch = cap[3] - cap[1], px
    width = max(b[2] - b[0] for b in boxes)
    img = Image.new('RGBA', (width, pitch * (len(lines) - 1) + cap_h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for i, (line, b) in enumerate(zip(lines, boxes)):
        d.text(((width - (b[2] - b[0])) // 2 - b[0], i * pitch - cap[1]), line, font=f, fill=fill)
    return img


def fit_text(text, max_width=TEXT_WIDTH, sizes=(64, 56, 48, 40), fill=CARD, font=FONT_PIXEL):
    """`text` at the largest of `sizes` whose widest line fits `max_width`.
    None fits: ValueError with the text (shorten it or break the line), never
    a smaller or a cut text."""
    for px in sizes:
        img = text_image(text, px, fill, font)
        if img.width <= max_width:
            return img
    raise ValueError(f'too wide for {max_width} px at {sizes[-1]} px: {text!r}')


def sticker(text, max_width=TEXT_WIDTH, size=None):
    """A caption: the text, cream on the app's ink colour, in a rounded box.
    The text takes the largest size that fits `max_width`, or `size` when one
    is asked (a small label: « time-lapse »), refused if it does not fit.
    The box's side padding is kept in `info['pad']`."""
    if size is None:
        ink = fit_text(text, max_width)
    else:
        ink = text_image(text, size, CARD)
        if ink.width > max_width:
            raise ValueError(f'too wide for {max_width} px at {size} px: {text!r}')
    pad_x, pad_y, radius = (40, 26, 22) if size is None or size >= 40 else (size * 5 // 8, size * 3 // 8, size // 3)
    img = Image.new('RGBA', (ink.width + 2 * pad_x, ink.height + 2 * pad_y), (0, 0, 0, 0))
    ImageDraw.Draw(img).rounded_rectangle([0, 0, img.width - 1, img.height - 1], radius=radius, fill=TEXT)
    img.alpha_composite(ink, (pad_x, pad_y))
    img.info['pad'] = pad_x
    return img


def paper(size=(W, H), step=36, radius=3.6, phase=(19.9, 10.9)):
    """The app's dotted paper, drawn (for the end card when no recording
    gives its own): the screen's 16 pt grid at the videos' usual 0.75 scale."""
    s = 4
    big = Image.new('RGB', (size[0] * s, size[1] * s), BG)
    d = ImageDraw.Draw(big)
    y = phase[1] - step
    while y < size[1] + step:
        x = phase[0] - step
        while x < size[0] + step:
            d.ellipse([(x - radius) * s, (y - radius) * s, (x + radius) * s, (y + radius) * s], fill=DOT_BG)
            x += step
        y += step
    return big.resize(size, Image.LANCZOS)


# --- the end card --------------------------------------------------------
# The title Charles approved for the App Store header (marketing/
# header_page.py, « week »): 点点 over « Dian Dian », a row of seven mood
# dots under it. Here the row fills dot by dot, the last one last, and the
# app's icon sits under it, small, so the app is recognised in the store.

END_MOODS = [3, 2, 1, 1, 4, 2, 0]      # the header's row, its last dot filled
END_TITLE_AT, END_FADE = 0.0, 0.25     # the title fades in over the crossfade
END_DOTS_AT, END_DOT_EVERY, END_DOT_POP = 0.30, 0.07, 0.16
END_SOUND_AT = END_DOTS_AT             # the app's « tracker created » cue starts with the first dot
_CJK_PX, _LAT_PX = 308, 120       # « Dian Dian » as wide as the safe box lets a centred line be
_DOT_R, _DOT_STEP = 24, 72
END_RING = _DOT_R + 5                  # the last dot's ring: today, as the app rings it
_ICON = 120


def _end_layout():
    f_cjk, f_lat = ImageFont.truetype(FONT_CJK, _CJK_PX), ImageFont.truetype(FONT_PIXEL_R, _LAT_PX)
    cjk, lat = f_cjk.getbbox('点点'), f_lat.getbbox('Dian Dian')
    ch, lh = cjk[3] - cjk[1], lat[3] - lat[1]
    gap = int(_CJK_PX * 0.16)
    block = ch + gap + lh + 84 + _DOT_R + 70 + _ICON
    top = (SAFE[1] + SAFE[3]) // 2 - block // 2
    dots_y = top + ch + gap + lh + 84
    return f_cjk, f_lat, cjk, lat, top, top + ch + gap, dots_y, dots_y + _DOT_R + 70


def end_dot_centres():
    """Where the seven dots of the end card sit (x, y), Monday first."""
    dots_y = _end_layout()[6]
    return [(W // 2 + (i - 3) * _DOT_STEP, dots_y) for i in range(7)]


def _ease(v):
    return 1 - (1 - min(1.0, max(0.0, v))) ** 3


def end_card(t, base=None):
    """The end card `t` seconds after it starts, on `base` (the paper of the
    video; drawn when None)."""
    img = (base or paper()).convert('RGBA')
    f_cjk, f_lat, cjk, lat, top, lat_top, _, icon_top = _end_layout()
    layer = Image.new('RGBA', img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.text((W / 2 - (cjk[2] - cjk[0]) / 2 - cjk[0], top - cjk[1]), '点点', font=f_cjk, fill=TITLE)
    d.text((W / 2 - (lat[2] - lat[0]) / 2 - lat[0], lat_top - lat[1]), 'Dian Dian', font=f_lat, fill=SUBTITLE)
    for x, y in end_dot_centres():
        d.ellipse([x - _DOT_R, y - _DOT_R, x + _DOT_R, y + _DOT_R], fill=EMPTY, outline=DOT_BORDER, width=3)
    icon = Image.open(ICON).convert('RGBA').resize((_ICON, _ICON), Image.LANCZOS)
    mask = Image.new('L', (_ICON * 4, _ICON * 4), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, _ICON * 4 - 1, _ICON * 4 - 1], radius=int(_ICON * 4 * 0.225), fill=255)
    icon.putalpha(mask.resize((_ICON, _ICON), Image.LANCZOS))
    # A hairline around the icon: its cream ground would melt into the paper.
    rim = Image.new('RGBA', ((_ICON + 6) * 4, (_ICON + 6) * 4), (0, 0, 0, 0))
    ImageDraw.Draw(rim).rounded_rectangle([0, 0, rim.width - 1, rim.height - 1], radius=int(rim.width * 0.225), fill=CARD_BORDER)
    layer.alpha_composite(rim.resize((_ICON + 6, _ICON + 6), Image.LANCZOS), (W // 2 - _ICON // 2 - 3, icon_top - 3))
    layer.alpha_composite(icon, (W // 2 - _ICON // 2, icon_top))
    fade = _ease((t - END_TITLE_AT) / END_FADE)
    if fade < 1:
        layer.putalpha(layer.getchannel('A').point(lambda a: int(a * fade)))
    img.alpha_composite(layer)
    # The dots, each popping a little over its size before it settles.
    s = 4
    for i, (x, y) in enumerate(end_dot_centres()):
        v = (t - END_DOTS_AT - i * END_DOT_EVERY) / END_DOT_POP
        if v <= 0:
            continue
        v = min(1.0, v)
        r = _DOT_R * (_ease(v) + 0.18 * math.sin(math.pi * v))
        box = int(2 * (_DOT_R * 1.3)) + 2
        dot = Image.new('RGBA', (box * s, box * s), (0, 0, 0, 0))
        c = box * s / 2
        ImageDraw.Draw(dot).ellipse([c - r * s, c - r * s, c + r * s, c + r * s], fill=PALETTES['MOOD'][END_MOODS[i]])
        dot = dot.resize((box, box), Image.LANCZOS)
        img.alpha_composite(dot, (x - box // 2, y - box // 2))
    # Today's ring around the last dot, over it: the pale yellow it takes
    # would be lost on the paper, and the app rings today the same way.
    x, y = end_dot_centres()[6]
    box = 2 * END_RING + 12
    ring = Image.new('RGBA', (box * s, box * s), (0, 0, 0, 0))
    c, r = box * s / 2, (END_RING + 2) * s
    ImageDraw.Draw(ring).ellipse([c - r, c - r, c + r, c + r], outline=ACCENT, width=5 * s)
    ring = ring.resize((box, box), Image.LANCZOS)
    if fade < 1:
        ring.putalpha(ring.getchannel('A').point(lambda a: int(a * fade)))
    img.alpha_composite(ring, (x - box // 2, y - box // 2))
    return img.convert('RGB')
