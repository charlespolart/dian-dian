"""The store screenshots (Charles, 2026-12-11: « refais les captures des
stores, fais-les belles, que ça donne envie »).

Raw screens come from the simulators, taken by the real app signed in to a
local store account (marketing/shots/run-shots.zsh runs
flutter_app/integration_test/store_shots_app_test.dart, one run per language
on an iPhone and an iPad). Images 1 to 3 are one scene, a notebook page of
pieces cut out of the screens and taped down; images 4 to 8 lay one screen
each on the app's dotted paper under its caption, in a drawn device frame.

    python3 marketing/store_screens.py <raw dir> <out dir> [--only en] [--set iphone|iphone-medium|ipad|play]

writes <out dir>/<set>/<store language>/01.png to 08.png (see LOCALES).

<raw dir> holds iphone-<lang>/<lang>-<shot>.png and ipad-<lang>/<lang>-<shot>.png
as the test names them; the home screen with the widgets is taken by hand
(iphone-<lang>/<lang>-05-widgets.png: Color without opening, The month and
Today, My trackers, in the app's language). Sizes: App Store iPhone
1206x2622 (medium display, the required one) and 1320x2868 (large display),
App Store iPad 13" 2064x2752, Google Play phone 1080x1920 (the
iPhone screens with an Android status bar; the Android widgets look the same).
"""
import argparse
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import FONT_CJK  # noqa: E402

LANGS = ['en', 'fr', 'zhCN', 'zhTW']

# The app's default theme (flutter_app/lib/theme/app_theme.dart) and midnight.
PAPER, PAPER_DOT = '#F4EFD0', '#B8C0D8'
INK, SOFT, ACCENT = '#5C5C80', '#8C8AA8', '#7E7EB8'
NIGHT, NIGHT_DOT, NIGHT_INK, NIGHT_SOFT = '#1E1E38', '#2A2A48', '#E8E6F5', '#A9A7CC'
BODY, RIM = '#23232C', '#4A4A58'
MOOD_DOTS = ['#FFEC99', '#FFD43B', '#8CE99A', '#74C0FC', '#E599F7']

# Images 4 to 8, after the scene (images 1 to 3): the raw shot, whether it
# is Premium, and its caption (title, line under it) in each language.
SLIDES = [
    ('03-stats', True, {
        'en': ('Stats that speak', 'Averages, streaks and trends, in plain words'),
        'fr': ('Des stats qui parlent', 'Moyennes, séries et tendances, en toutes lettres'),
        'zhCN': ('会说话的统计', '平均值、连续天数和趋势，一目了然'),
        'zhTW': ('會說話的統計', '平均值、連續天數和趨勢，一目了然'),
    }),
    ('04-links', True, {
        'en': ('See what lifts your mood', 'Links between your trackers, found for you'),
        'fr': ('Ce qui vous fait du bien', 'Les liens entre vos trackers, trouvés pour vous'),
        'zhCN': ('看看什么让你心情更好', '自动发现追踪器之间的关联'),
        'zhTW': ('看看什麼讓你心情更好', '自動發現追蹤器之間的關聯'),
    }),
    ('06-week', False, {
        'en': ('From the year to the week', 'Pinch to zoom into any month or week'),
        'fr': ('De l\'année à la semaine', 'Pincez pour zoomer sur un mois ou une semaine'),
        'zhCN': ('从一年到一周', '双指缩放，查看任意一个月或一周'),
        'zhTW': ('從一年到一週', '雙指縮放，查看任何一個月或一週'),
    }),
    ('07-templates', False, {
        'en': ('Track anything', 'Mood, sleep, sport, reading, cycle, study…'),
        'fr': ('Suivez ce que vous voulez', 'Humeur, sommeil, sport, lecture, cycle, études…'),
        'zhCN': ('想记录什么都行', '心情、睡眠、运动、阅读、生理期、学习……'),
        'zhTW': ('想記錄什麼都行', '心情、睡眠、運動、閱讀、生理期、學習……'),
    }),
    ('08-dark', True, {
        'en': ('Make it yours', '7 themes · No ads · No account needed'),
        'fr': ('À votre image', '7 thèmes · Sans pub · Sans compte'),
        'zhCN': ('随你喜欢', '7 种主题 · 无广告 · 无需账户'),
        'zhTW': ('隨你喜歡', '7 種主題 · 無廣告 · 無需帳戶'),
    }),]

# One folder per store language, as the consoles name them.
LOCALES = {
    'iphone': {'en': 'en-US', 'fr': 'fr-FR', 'zhCN': 'zh-Hans', 'zhTW': 'zh-Hant'},
    'iphone-medium': {'en': 'en-US', 'fr': 'fr-FR', 'zhCN': 'zh-Hans', 'zhTW': 'zh-Hant'},
    'ipad': {'en': 'en-US', 'fr': 'fr-FR', 'zhCN': 'zh-Hans', 'zhTW': 'zh-Hant'},
    'duo-inner': {'en': 'en-US', 'fr': 'fr-FR', 'zhCN': 'zh-Hans', 'zhTW': 'zh-Hant'},
    'duo-outer': {'en': 'en-US', 'fr': 'fr-FR', 'zhCN': 'zh-Hans', 'zhTW': 'zh-Hant'},
    'play': {'en': 'en-US', 'fr': 'fr-FR', 'zhCN': 'zh-CN', 'zhTW': 'zh-TW'},
    'play-tablet': {'en': 'en-US', 'fr': 'fr-FR', 'zhCN': 'zh-CN', 'zhTW': 'zh-TW'},
}

PREMIUM = {'en': 'Premium', 'fr': 'Premium', 'zhCN': '高级版', 'zhTW': '進階版'}

# Canvas sizes, the largest device width, and the caption's sizes.
SETS = {
    'iphone': dict(size=(1320, 2868), device='phone', width=1090, title=112, sub=54),
    # The size App Store Connect requires (iPhone with Dynamic Island, medium
    # display): the large one above is accepted, not required.
    'iphone-medium': dict(size=(1206, 2622), device='phone', width=996, title=102, sub=49),
    'ipad': dict(size=(2064, 2752), device='tablet', width=1700, title=132, sub=64),
    # The iPhone Duo (Charles, 2026-12-11): its inner screen, unfolded and
    # held upright, and its outer screen, folded. Optional on the App Store
    # until April 2027; with them, the app's page shows the Duo badge.
    'duo-inner': dict(size=(2007, 2853), device='fold', width=1640, title=128, sub=62),
    'duo-outer': dict(size=(1398, 2034), device='cover', width=1000, title=100, sub=48),
    'play': dict(size=(1080, 1920), device='android', width=760, title=80, sub=40),
    # Google Play's tablet slots, 7-inch and 10-inch: both want 16:9 or 9:16,
    # the 7-inch sides between 320 and 3840 px, the 10-inch between 1080 and
    # 7680 px, so one 9:16 set fills both. The iPad's shots (the same Flutter
    # layout an Android tablet gets) with an Android status bar.
    'play-tablet': dict(size=(1440, 2560), device='atablet', width=1240, title=100, sub=48),
}

# Where each set's raw shots are: <raw dir>/<source>-<lang>/.
SOURCE = {'ipad': 'ipad', 'duo-inner': 'duo-inner', 'duo-outer': 'duo-outer', 'play-tablet': 'ipad'}

TITLE_INK = '#4A3F6B'

# PingFang (a system asset on macOS) for Chinese: DotGothic16 lacks most of
# its characters; Noto Sans SC when PingFang is missing.
_PINGFANG = '/System/Library/AssetsV2/com_apple_MobileAsset_Font8/86ba2c91f017a3749571a82f2c6d890ac7ffb2fb.asset/AssetData/PingFang.ttc'
_NOTO_SC = os.path.expanduser('~/Library/Fonts/NotoSansSC-VariableFont_wght.ttf')


def font(lang, size, bold):
    """(font, stroke): the app's DotGothic16 for English and French, thickened
    by a stroke; PingFang Semibold or Medium for Chinese."""
    if lang in ('zhCN', 'zhTW'):
        if os.path.exists(_PINGFANG):
            index = {('zhCN', True): 11, ('zhCN', False): 7, ('zhTW', True): 10, ('zhTW', False): 6}[(lang, bold)]
            return ImageFont.truetype(_PINGFANG, size, index=index), 0
        f = ImageFont.truetype(_NOTO_SC, size)
        f.set_variation_by_name('Bold' if bold else 'Medium')
        return f, 0
    return ImageFont.truetype(FONT_CJK, size), max(1, round(size * (0.027 if bold else 0.012)))


def width_of(d, text, f, stroke):
    return d.textlength(text, font=f) + 2 * stroke


def split_two(text):
    """`text` in two lines of near equal length: at a space, or for Chinese
    after a comma or in the middle."""
    if ' ' in text:
        words = text.split(' ')
        best = min(range(1, len(words)), key=lambda i: abs(len(' '.join(words[:i])) - len(' '.join(words[i:]))))
        return [' '.join(words[:best]), ' '.join(words[best:])]
    for mark in '，、':
        if mark in text:
            i = text.index(mark) + 1
            if 0.25 < i / len(text) < 0.75:
                return [text[:i], text[i:]]
    i = len(text) // 2
    return [text[:i], text[i:]]


def fit(d, text, lang, size, bold, max_w):
    """(lines, font, stroke): one line, shrunk down to 80 % if need be, else two lines."""
    for s in range(size, round(size * 0.8) - 1, -2):
        f, k = font(lang, s, bold)
        if width_of(d, text, f, k) <= max_w:
            return [text], f, k
    for s in range(size, round(size * 0.6) - 1, -2):
        f, k = font(lang, s, bold)
        lines = split_two(text)
        if all(width_of(d, l, f, k) <= max_w for l in lines):
            return lines, f, k
    f, k = font(lang, round(size * 0.6), bold)
    return split_two(text), f, k


def dots(im, top, dark):
    """The app's dotted paper, over the whole image, on the same grid for
    every image (Charles, 2026-12-11: no paper without dots above the
    phone, no row missing from one image to the next)."""
    d = ImageDraw.Draw(im)
    w, h = im.size
    step, r = 48, 4
    for y in range(step // 2, h, step):
        if y < top:
            continue
        for x in range(step // 2, w, step):
            d.ellipse((x - r, y - r, x + r, y + r), fill=NIGHT_DOT if dark else PAPER_DOT)


# The iPhone's status bar, 62 pt at 3x, and the paper's period, 16 pt at 3x.
IOS_STATUS, PERIOD = 186, 48
ANDROID_STATUS = 120


def android_screen(shot):
    """The iPhone screen as the same Flutter app shows it on Android: the
    iOS status bar (time, Dynamic Island, icons) gives way to an Android one,
    40 dp high, on the same dotted paper. The paper repeats every 48 px, so
    the new bar is rebuilt from the screen's first rows (paper only, the
    island's columns taken one period further left)."""
    shot = shot.convert('RGB')
    w, h = shot.size
    out = Image.new('RGB', (w, h - IOS_STATUS + ANDROID_STATUS))
    out.paste(shot.crop((0, IOS_STATUS, w, h)), (0, ANDROID_STATUS))
    island = (w // 2 - 200, w // 2 + 200)
    src, dst = shot.load(), out.load()
    for r in range(ANDROID_STATUS):
        sy = (IOS_STATUS - ANDROID_STATUS + r) % PERIOD
        for x in range(w):
            sx = x - 8 * PERIOD if island[0] <= x < island[1] else x
            dst[x, r] = src[sx, sy]
    # Light paper or dark: the icons in the opposite tone.
    px = [dst[x, 20] for x in range(0, w, 7)]
    light = sum(sum(p) for p in px) / len(px) / 3 > 128
    ink = (28, 27, 31) if light else (240, 240, 245)
    d = ImageDraw.Draw(out)
    cy = ANDROID_STATUS / 2 + 6
    f = ImageFont.truetype('/System/Library/Fonts/HelveticaNeue.ttc', 40, index=0)
    d.text((118, cy), '9:41', font=f, fill=ink, anchor='lm')
    # Battery, Wi-Fi, signal, from the right edge.
    x = w - 118
    d.rounded_rectangle((x - 21, cy - 18, x, cy + 20), 5, fill=ink)
    d.rectangle((x - 15, cy - 23, x - 6, cy - 18), fill=ink)
    x -= 46
    d.pieslice((x - 48, cy - 20, x, cy + 30), 225, 315, fill=ink)
    x -= 66
    d.polygon([(x, cy + 20), (x, cy - 18), (x - 38, cy + 20)], fill=ink)
    return out


# The iPad's status bar (2x): its text sits in the first 48 px, on the left
# (time, date, app name) and on the right (icons), with nothing between.
# The paper repeats every 32 px.
IPAD_STATUS, IPAD_PERIOD = 56, 32
IPAD_TEXT = ((0, 520), (1800, 2064))


def android_tablet_screen(shot):
    """The iPad screen as the same Flutter app shows it on an Android
    tablet: the iOS status bar (time, date, icons) gives way to an Android
    one on the same dotted paper. Where the iOS text was, the paper is taken
    from the same rows twenty periods towards the middle, where the bar is
    empty on every screen. The height does not change."""
    shot = shot.convert('RGB')
    w, h = shot.size
    out = shot.copy()
    src, dst = shot.load(), out.load()
    shift = 20 * IPAD_PERIOD
    for y in range(IPAD_STATUS):
        for x0, x1 in IPAD_TEXT:
            for x in range(x0, min(x1, w)):
                dst[x, y] = src[x + shift if x < w / 2 else x - shift, y]
    px = [dst[x, 10] for x in range(0, w, 7)]
    light = sum(sum(p) for p in px) / len(px) / 3 > 128
    ink = (28, 27, 31) if light else (240, 240, 245)
    d = ImageDraw.Draw(out)
    cy = 30
    f = ImageFont.truetype('/System/Library/Fonts/HelveticaNeue.ttc', 28, index=0)
    d.text((48, cy), '9:41', font=f, fill=ink, anchor='lm')
    x = w - 48
    d.rounded_rectangle((x - 14, cy - 12, x, cy + 13), 3, fill=ink)
    d.rectangle((x - 10, cy - 15, x - 4, cy - 12), fill=ink)
    x -= 30
    d.pieslice((x - 32, cy - 13, x, cy + 20), 225, 315, fill=ink)
    return out


# Per frame: the bezel and the outer corner, as shares of the frame's width.
# The iPhone Duo's inner screen has the same corner all round; its outer
# screen a tight one on the hinge side (left) and a wide one on the other,
# as the simulator's screen masks show (21 px and 196 px of 1398).
BEZEL = {'phone': 0.024, 'android': 0.022, 'tablet': 0.020, 'atablet': 0.024, 'fold': 0.020, 'cover': 0.026}
CORNERS = {'phone': (0.16, 0.16), 'android': (0.10, 0.10), 'tablet': (0.05, 0.05), 'atablet': (0.05, 0.05), 'fold': (0.105, 0.105),
           'cover': (0.04, 0.16)}


def blob(w, h, left, right):
    """A w x h mask, its left corners rounded by `left`, its right ones by `right`."""
    k = 4
    a = Image.new('L', (w * k, h * k), 0)
    ImageDraw.Draw(a).rounded_rectangle((0, 0, w * k - 1, h * k - 1), right * k, fill=255, corners=(False, True, True, False))
    b = Image.new('L', (w * k, h * k), 0)
    ImageDraw.Draw(b).rounded_rectangle((0, 0, w * k - 1, h * k - 1), left * k, fill=255, corners=(True, False, False, True))
    return ImageChops.multiply(a, b).resize((w, h), Image.LANCZOS)


def device(shot, width, kind):
    """The screen in a drawn frame, with its soft shadow: an RGBA image and its padding."""
    sw, sh = shot.size
    bezel = round(width * BEZEL[kind])
    inner_w = width - 2 * bezel
    inner_h = round(sh * inner_w / sw)
    h = inner_h + 2 * bezel
    rl, rr = (round(width * c) for c in CORNERS[kind])
    pad = 90
    im = Image.new('RGBA', (width + 2 * pad, h + 2 * pad), (0, 0, 0, 0))
    shadow = Image.new('RGBA', im.size, (0, 0, 0, 0))
    shadow.paste((40, 30, 60, 90), (pad, pad + 26), blob(width, h, rl, rr))
    im = Image.alpha_composite(im, shadow.filter(ImageFilter.GaussianBlur(36)))

    def layer(color, w, h_, left, right, at):
        part = Image.new('RGBA', (w, h_), color)
        part.putalpha(blob(w, h_, left, right))
        im.alpha_composite(part, at)
    layer(RIM, width, h, rl, rr, (pad, pad))
    layer(BODY, width - 6, h - 6, rl - 3, rr - 3, (pad + 3, pad + 3))
    screen = shot.convert('RGBA').resize((inner_w, inner_h), Image.LANCZOS)
    screen.putalpha(blob(inner_w, inner_h, max(1, rl - bezel), max(1, rr - bezel)))
    im.alpha_composite(screen, (pad + bezel, pad + bezel))
    d = ImageDraw.Draw(im)
    if kind == 'phone':
        # The Dynamic Island: 125 x 37 pt, 11 pt under the top of a 402 pt wide screen.
        k = inner_w / 402
        iw, ih, top = 125 * k, 37 * k, 11 * k
        cx = pad + width / 2
        d.rounded_rectangle((cx - iw / 2, pad + bezel + top, cx + iw / 2, pad + bezel + top + ih), ih / 2, fill='#050507')
    elif kind == 'android':
        # The camera hole, centred in the status bar.
        k = inner_w / sw
        r = 16 * k
        cx, cy = pad + width / 2, pad + bezel + ANDROID_STATUS / 2 * k
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill='#050507')
    elif kind == 'atablet':
        # The front camera, in the middle of the top bezel.
        r = max(4, round(bezel * 0.18))
        cx, cy = pad + width / 2, pad + bezel / 2
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill='#2A2733')
    elif kind == 'cover':
        # The camera, at the top of the right-hand column the outer screen
        # keeps for it and the time (where the shot shows a plain pill).
        k = inner_w / sw
        r = 50 * k
        cx, cy = pad + bezel + (sw - 150) * k, pad + bezel + 140 * k
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill='#050507')
    elif kind == 'fold':
        # The hinge, across the middle of the unfolded device held upright:
        # a seam through the frame on each side.
        t = max(3, round(width * 0.004))
        cy = round(pad + h / 2)
        for x0, x1 in ((pad, pad + bezel), (pad + width - bezel, pad + width)):
            d.rectangle((x0, cy - t // 2, x1, cy + t - t // 2), fill='#050507')
    return im, pad


def height_for(shot, width, kind):
    sw, sh = shot.size
    bezel = round(width * BEZEL[kind])
    return round(sh * (width - 2 * bezel) / sw) + 2 * bezel


def caption(d, lang, premium, text, spec, W, dark, mark=True):
    """Draws the caption on `d` (or only measures it when `d` is None):
    the mark (the week of mood dots, or the Premium badge, in the same
    place), the title, the line under it. Returns where it ends."""
    H = spec['size'][1]
    ink, soft = (NIGHT_INK, NIGHT_SOFT) if dark else (TITLE_INK, SOFT)
    paper = NIGHT if dark else PAPER
    m = d or ImageDraw.Draw(Image.new('RGB', (8, 8)))

    def write(y, line, f, k, fill):
        # A halo of paper first: no dot touches a letter.
        halo = k + max(6, round(f.size * 0.09))
        d.text((W / 2, y), line, font=f, fill=paper, anchor='ma', stroke_width=halo, stroke_fill=paper)
        d.text((W / 2, y), line, font=f, fill=fill, anchor='ma', stroke_width=k, stroke_fill=fill)
    title, sub = text
    margin = round(W * 0.07)
    slot = round(spec['sub'] * 1.2)
    y = round(H * 0.04)
    if d is not None and premium:
        label = '★ ' + PREMIUM[lang]
        fp, kp = font(lang, round(spec['sub'] * 0.74), False)
        tw = width_of(d, label, fp, kp)
        px = (W - tw) / 2 - slot * 0.55
        d.rounded_rectangle((px, y, px + tw + slot * 1.1, y + slot), slot / 2, fill=ACCENT)
        d.text((W / 2, y + slot / 2), label, font=fp, fill='#FFFFFF', anchor='mm', stroke_width=kp, stroke_fill='#FFFFFF')
    elif d is not None and mark:
        # The week of mood dots, the last one still empty: the app's mark.
        dot = round(slot * 0.36)
        gap = round(dot * 0.9)
        n = 5
        x0 = (W - (n * dot * 2 + (n - 1) * gap)) / 2
        cy = y + slot / 2
        for i in range(n):
            cx = x0 + dot + i * (2 * dot + gap)
            box = (cx - dot, cy - dot, cx + dot, cy + dot)
            if i < n - 1:
                d.ellipse(box, fill=MOOD_DOTS[i])
            else:
                d.ellipse(box, outline=soft, width=max(3, dot // 4))
    y += slot + round(spec['title'] * 0.35)
    lines, ft, kt = fit(m, title, lang, spec['title'], True, W - 2 * margin)
    for line in lines:
        if d is not None:
            write(y, line, ft, kt, ink)
        y += round(ft.size * 1.2)
    y += round(spec['sub'] * 0.2)
    lines, fs, ks = fit(m, sub, lang, spec['sub'], False, W - 2 * margin)
    for line in lines:
        if d is not None:
            write(y, line, fs, ks, soft)
        y += round(fs.size * 1.35)
    return y + round(spec['sub'] * 0.6)


def slide(raw, lang, name, premium, text, spec, reserve):
    """One screenshot: the caption, then the device under `reserve` (the
    lowest caption of the set, so every device sits at the same place)."""
    dark = name == '08-dark'
    W, H = spec['size']
    im = Image.new('RGBA', (W, H), NIGHT if dark else PAPER)
    dots(im, 0, dark)
    caption(ImageDraw.Draw(im), lang, premium, text, spec, W, dark)
    shot = Image.open(raw)
    if spec['device'] == 'android':
        shot = android_screen(shot)
    elif spec['device'] == 'atablet':
        shot = android_tablet_screen(shot)
    bottom = round(H * 0.025)
    width = spec['width']
    while height_for(shot, width, spec['device']) > H - reserve - bottom and width > 400:
        width -= 10
    dev, pad = device(shot, width, spec['device'])
    top = reserve + max(0, (H - reserve - bottom - height_for(shot, width, spec['device'])) // 2)
    im.alpha_composite(dev, (round((W - dev.width) / 2), top - pad))
    return im.convert('RGB')


# The first three iPhone images as one scene (Charles, 2026-12-11: « les 3
# premières images ... comme 3 images continues, une illustration »; of the
# sketches, « on garde c »): a notebook page where pieces of the app are cut
# out and taped down, each by one strip of tape. The App Store shows the
# three side by side in search results. No piece crosses from one image to
# the next: the store puts a gap between them and shows them one by one on
# the app's page. No trail of dots along the bottom (Charles: « j'aime pas »).
SCENE = [
    {'en': 'All your trackers', 'fr': 'Tous vos trackers', 'zhCN': '你的所有追踪器', 'zhTW': '你的所有追蹤器'},
    {'en': 'A color, a note', 'fr': 'Une couleur, une note', 'zhCN': '一个颜色，一句备注', 'zhTW': '一個顏色，一句備註'},
    {'en': 'On your home screen', 'fr': 'Sur votre écran d\'accueil', 'zhCN': '就在主屏幕上', 'zhTW': '就在主畫面上'},
]

# The pieces, cut out of the raw shots (iPhone 18 Pro, 3x), border included:
# the six tracker cards of the home screen (Mood, Sleep, Exercise / Reading,
# Meditate, Cycle), the color dialog with its note, and days 3 to 11 of the
# Mood month, one color and sometimes a note each (not the month's average:
# the Stats image shows it).
CARDS = [(24, 380, 385, 1183), (422, 380, 783, 1183), (820, 380, 1181, 1183),
         (24, 1220, 385, 2023), (422, 1220, 783, 2023), (820, 1220, 1181, 2023)]
CARD_RADIUS = 26
# The iPad (iPad Pro 13-inch, 2x) shows its cards five to a row, at the
# iPhone's resolution: its first ten cards (Mood, Sleep, Exercise, Reading,
# Meditate / Cycle, Study, Spending, Emotions, Migraine), for the iPad scene.
IPAD_CARDS = [(x0, y0, x1, y1) for y0, y1 in ((193, 1052), (1078, 1936))
              for x0, x1 in ((16, 402), (427, 813), (839, 1224), (1250, 1636), (1661, 2047))]
IPAD_CARD_RADIUS = 18
# The dialog's height changes a little with the language (Chinese: 4 px
# taller): its box is found on the shot, from its border.
DIALOG_RADIUS = 30
MONTH = (311, 521, 1164, 1136)
PIECE_FILL, PIECE_BORDER = (253, 251, 245), (216, 205, 181)

# Where the widgets sit in the widgets shot, rim excluded: Color without
# opening, The month, Today, My trackers, as placed on the home screen.
WIDGETS = [(82, 273, 1124, 759), (82, 875, 568, 1361), (638, 875, 1124, 1361), (82, 1477, 1124, 1963)]
# The widgets' continuous corner, as measured on the shot: how far in the
# edge starts, row by row from the top (or bottom) row.
CORNER = [107, 78, 67, 60, 56, 52, 49, 46, 43, 41, 39, 37, 35, 33, 32, 30, 29, 27, 26, 25, 24, 23, 22, 20, 19,
          18, 17, 17, 16, 15, 14, 13, 12, 12, 11, 10, 9, 9, 8, 7, 7, 6, 6, 5, 5, 4, 4, 3, 3, 2, 2, 2, 1, 1, 1, 0]
WIDGET_RIM = 3

# Washi tape: the mood colors, see-through.
TAPES = [(229, 153, 247), (116, 192, 252), (255, 212, 59), (140, 233, 154)]

# The layout, per set, in units of a 300-wide image, per image and row by
# row: what, which piece, left, width, tilt (degrees, clockwise), a nudge
# down, tape color, tape width. The rows are spread evenly down the image,
# from the title to the bottom edge (Charles: « répartis mieux les
# éléments »). The iPhone layout is the one Charles validated; Google Play
# is shorter (9:16), the iPad wider (3:4): same pieces, laid out to fit.
SCRAPBOOK = {
    'iphone': [
        [[('card', 0, 14, 88, -3, 0, 0, 54), ('card', 1, 106, 88, 2, 6, 1, 54), ('card', 2, 198, 88, -2, 0, 2, 54)],
         [('card', 3, 14, 88, 2, 6, 3, 54), ('card', 4, 106, 88, -2, 0, 0, 54), ('card', 5, 198, 88, 3, 6, 1, 54)]],
        [[('dialog', 0, 25, 250, 2, 0, 2, 64)],
         [('month', 0, 32, 236, -2, 0, 0, 60)]],
        [[('widget', 0, 18, 264, -2, 0, 1, 60)],
         [('widget', 1, 20, 124, 2.5, 0, 3, 54), ('widget', 2, 156, 124, -2, 4, 0, 54)],
         [('widget', 3, 18, 264, 1.5, 0, 2, 60)]],
    ],
    'iphone-medium': None,  # the iPhone layout, set below
    'play': [
        [[('card', 0, 16, 82, -3, 0, 0, 50), ('card', 1, 109, 82, 2, 5, 1, 50), ('card', 2, 202, 82, -2, 0, 2, 50)],
         [('card', 3, 16, 82, 2, 5, 3, 50), ('card', 4, 109, 82, -2, 0, 0, 50), ('card', 5, 202, 82, 3, 5, 1, 50)]],
        [[('dialog', 0, 45, 210, 2, 0, 2, 58)],
         [('month', 0, 50, 200, -2, 0, 0, 54)]],
        [[('widget', 0, 25, 250, -2, 0, 1, 58)],
         [('widget', 1, 28, 118, 2.5, 0, 3, 50), ('widget', 2, 154, 118, -2, 4, 0, 50)],
         [('widget', 3, 25, 250, 1.5, 0, 2, 58)]],
    ],
    'ipad': [
        [[('ipadcard', 0, 12, 60, -3, 0, 0, 38), ('ipadcard', 1, 84, 60, 2, 5, 1, 38),
          ('ipadcard', 2, 156, 60, -2, 0, 2, 38), ('ipadcard', 3, 228, 60, 2.5, 5, 3, 38)],
         [('ipadcard', 4, 12, 60, 2, 5, 3, 38), ('ipadcard', 5, 84, 60, -2, 0, 0, 38),
          ('ipadcard', 6, 156, 60, 3, 5, 1, 38), ('ipadcard', 8, 228, 60, -2.5, 0, 2, 38)]],
        # The dialog, the month pinned over its lower right corner.
        [[('dialog', 0, 10, 192, 2, 0, 2, 60), ('month', 0, 152, 140, -2.5, 160, 0, 48)]],
        [[('widget', 0, 10, 184, -2, 0, 1, 58), ('widget', 2, 204, 86, 2.5, 4, 3, 40)],
         [('widget', 1, 10, 86, -2, 4, 0, 40), ('widget', 3, 106, 184, 1.5, 0, 2, 58)]],
    ],
}
SCRAPBOOK['iphone-medium'] = SCRAPBOOK['iphone']
# Google Play's tablets: the same 9:16 page as the Play phones, the cards
# cut from the iPad's home screen (they have the iPhone's shape and size).
SCRAPBOOK['play-tablet'] = [[[('ipadcard',) + piece[1:] if piece[0] == 'card' else piece for piece in row]
                             for row in panel] for panel in SCRAPBOOK['play']]
# The iPhone Duo: unfolded, about the iPad's shape (the iPad's pieces and
# layout); folded, a short screen: three smaller cards a row, the dialog
# with the month pinned over its corner, the widgets two a row.
SCRAPBOOK['duo-inner'] = SCRAPBOOK['ipad']
SCRAPBOOK['duo-outer'] = [
    [[('card', 0, 40, 64, -3, 0, 0, 40), ('card', 1, 118, 64, 2, 5, 1, 40), ('card', 2, 196, 64, -2, 0, 2, 40)],
     [('card', 3, 40, 64, 2, 5, 3, 40), ('card', 4, 118, 64, -2, 0, 0, 40), ('card', 5, 196, 64, 3, 5, 1, 40)]],
    # The month pinned under the dialog's buttons, so it leaves OK in sight.
    [[('dialog', 0, 12, 196, 2, 0, 2, 60), ('month', 0, 142, 150, -2.5, 222, 0, 48)]],
    [[('widget', 0, 10, 184, -2, 0, 1, 58), ('widget', 2, 204, 86, 2.5, 4, 3, 40)],
     [('widget', 1, 10, 86, -2, 4, 0, 40), ('widget', 3, 106, 184, 1.5, 0, 2, 58)]],
]
TAPE_H = 18


def rounded(im, radius):
    """`im` with its corners cut round (supersampled): RGBA."""
    im = im.convert('RGBA')
    k = 4
    mask = Image.new('L', (im.width * k, im.height * k), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, im.width * k - 1, im.height * k - 1), radius * k, fill=255)
    im.putalpha(mask.resize(im.size, Image.LANCZOS))
    return im


def dialog_box(shot):
    """The color dialog's box on the today shot: its border, found from the
    middle of each side."""
    near = lambda c: all(abs(a - b) <= 10 for a, b in zip(c, PIECE_BORDER))
    W, H = shot.size
    x = W // 2
    top = next(y for y in range(H // 5, H) if near(shot.getpixel((x, y))))
    bottom = next(y for y in range(H * 4 // 5, 0, -1) if near(shot.getpixel((x, y))))
    y = top + 50
    left = next(x for x in range(W // 30, W) if near(shot.getpixel((x, y))))
    right = next(x for x in range(W - W // 30, 0, -1) if near(shot.getpixel((x, y))))
    return left, top, right, bottom


def framed(im, pad, radius):
    """A piece of a screen on a card of its own: the app's card fill and
    border around it, its corners round."""
    w, h = im.width + 2 * pad, im.height + 2 * pad
    card = Image.new('RGB', (w, h), PIECE_FILL)
    card.paste(im, (pad, pad))
    ImageDraw.Draw(card).rounded_rectangle((1, 1, w - 2, h - 2), radius, outline=PIECE_BORDER, width=3)
    return rounded(card, radius)


def widget_cut(shot, box):
    """One widget out of the home screen shot, with its corners: RGBA."""
    x0, y0, x1, y1 = box
    im = shot.convert('RGB').crop((x0, y0, x1 + 1, y1 + 1)).convert('RGBA')
    w, h = im.size
    k = 4
    mask = Image.new('L', (w * k, h * k), 0)
    md = ImageDraw.Draw(mask)
    for r in range(h * k):
        dy = min(r, h * k - 1 - r) / k
        i = int(dy)
        # The profile was measured on the rim; the cut stays 3 px inside it.
        j = i + WIDGET_RIM
        off = (CORNER[j] + (CORNER[j + 1] - CORNER[j]) * (dy - i) if j + 1 < len(CORNER) else 0) + WIDGET_RIM
        md.line((off * k, r, (w - off) * k - 1, r), fill=255)
    im.putalpha(mask.resize((w, h), Image.LANCZOS))
    return im


def floating(im, blur=30, drop=22, alpha=70):
    """`im` (RGBA) with a soft shadow under it, and the padding added."""
    pad = blur * 3
    out = Image.new('RGBA', (im.width + 2 * pad, im.height + 2 * pad), (0, 0, 0, 0))
    shadow = Image.new('RGBA', out.size, (0, 0, 0, 0))
    a = im.getchannel('A').point(lambda v: v * alpha // 255)
    shadow.paste((40, 30, 60, 255), (pad, pad + drop), a)
    out = Image.alpha_composite(out, shadow.filter(ImageFilter.GaussianBlur(blur)))
    out.alpha_composite(im, (pad, pad))
    return out, pad


def tape(w, h, color, seed):
    """A strip of washi tape, w x h, its two ends torn: RGBA."""
    import random
    rng = random.Random(seed)
    tooth = max(4, h // 7)
    left = [(rng.uniform(0, tooth), y) for y in range(0, h + 1, tooth)]
    right = [(w - rng.uniform(0, tooth), y) for y in range(h, -1, -tooth)]
    im = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(im).polygon(left + right, fill=color + (150,))
    return im


def scrapbook(raw, lang, set_name, spec):
    """The first three images: the notebook page. The pieces come from the
    iPhone shots (3x, the sharpest), the iPad's cards from its own."""
    import math
    W, H = spec['size']
    u = W / 300
    shot = lambda device, name: Image.open(os.path.join(raw, f'{device}-{lang}', f'{lang}-{name}.png')).convert('RGB')
    home, today, month, widgets = (shot('iphone', n) for n in ('01-home', '02-today', 'x-month', '05-widgets'))
    pieces = {
        'card': [rounded(home.crop((x0, y0, x1 + 1, y1 + 1)), CARD_RADIUS) for x0, y0, x1, y1 in CARDS],
        'dialog': [rounded(today.crop(tuple(v + (k > 1) for k, v in enumerate(dialog_box(today)))), DIALOG_RADIUS)],
        'month': [framed(month.crop((MONTH[0], MONTH[1], MONTH[2] + 1, MONTH[3] + 1)), 24, CARD_RADIUS)],
        'widget': [widget_cut(widgets, b) for b in WIDGETS],
    }
    if set_name in ('ipad', 'duo-inner', 'play-tablet'):
        ipad_home = shot('ipad', '01-home')
        pieces['ipadcard'] = [rounded(ipad_home.crop((x0, y0, x1 + 1, y1 + 1)), IPAD_CARD_RADIUS)
                              for x0, y0, x1, y1 in IPAD_CARDS]
    panels = []
    for i in range(3):
        im = Image.new('RGBA', (W, H), PAPER)
        dots(im, 0, False)
        panels.append(im)
    # The three titles read as one series: one size for the three, the
    # size the longest needs (if all three fit on one line).
    margin = round(W * 0.07)
    m = ImageDraw.Draw(panels[0])
    fitted = [fit(m, SCENE[i][lang], lang, spec['title'], True, W - 2 * margin) for i in range(3)]
    if all(len(lines) == 1 for lines, _, _ in fitted):
        f, k = font(lang, min(f.size for _, f, _ in fitted), True)
        fitted = [([SCENE[i][lang]], f, k) for i in range(3)]
    for i, im in enumerate(panels):
        d = ImageDraw.Draw(im)
        lines, f, k = fitted[i]
        y = round(H * 0.045)
        for line in lines:
            halo = k + max(6, round(f.size * 0.09))
            d.text((W / 2, y), line, font=f, fill=PAPER, anchor='ma', stroke_width=halo, stroke_fill=PAPER)
            d.text((W / 2, y), line, font=f, fill=TITLE_INK, anchor='ma', stroke_width=k, stroke_fill=TITLE_INK)
            y += round(f.size * 1.2)
        # Each row's height (its tallest piece and the tape over it), then
        # equal gaps: under the title, between the rows, above the bottom.
        rows = SCRAPBOOK[set_name][i]
        heights = [max((nudge + w * pieces[kind][idx].height / pieces[kind][idx].width) * u
                       for kind, idx, x, w, tilt, nudge, *_ in row) + TAPE_H / 2 * u for row in rows]
        gap = (H - y - sum(heights)) / (len(rows) + 1)
        top = y + gap
        n = 0
        for row, h in zip(rows, heights):
            for kind, idx, x, w, tilt, nudge, tcol, tw in row:
                piece = pieces[kind][idx]
                pw = round(w * u)
                ph = round(piece.height * pw / piece.width)
                piece = piece.resize((pw, ph), Image.LANCZOS)
                f_, pad = floating(piece, blur=26, drop=18, alpha=60)
                rot = f_.rotate(-tilt, resample=Image.BICUBIC, expand=True)
                cx, cy = x * u + pw / 2, top + TAPE_H / 2 * u + nudge * u + ph / 2
                im.alpha_composite(rot, (round(cx - rot.width / 2), round(cy - rot.height / 2)))
                # The tape, across the middle of the piece's top edge.
                t = math.radians(tilt)
                tx, ty = cx + ph / 2 * math.sin(t), cy - ph / 2 * math.cos(t)
                strip = tape(round(tw * u), round(TAPE_H * u), TAPES[tcol], seed=100 * i + n)
                strip = strip.rotate(-tilt * 1.6, resample=Image.BICUBIC, expand=True)
                im.alpha_composite(strip, (round(tx - strip.width / 2), round(ty - strip.height / 2)))
                n += 1
            top += h + gap
    return [p.convert('RGB') for p in panels]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('raw')
    ap.add_argument('out')
    ap.add_argument('--only', choices=LANGS)
    ap.add_argument('--set', choices=list(SETS), default='iphone')
    a = ap.parse_args()
    spec = SETS[a.set]
    source = SOURCE.get(a.set, 'iphone')
    for lang in [a.only] if a.only else LANGS:
        W = spec['size'][0]
        out = os.path.join(a.out, a.set, LOCALES[a.set][lang])
        os.makedirs(out, exist_ok=True)
        # The scene stands for the first three slides.
        for i, im in enumerate(scrapbook(a.raw, lang, a.set, spec), 1):
            path = os.path.join(out, f'{i:02d}.png')
            im.save(path)
            print(path)
        slides, first = SLIDES, 4
        reserve = max(caption(None, lang, p, c[lang], spec, W, False) for _, p, c in slides)
        for i, (name, premium, captions) in enumerate(slides, first):
            raw = os.path.join(a.raw, f'{source}-{lang}', f'{lang}-{name}.png')
            if not os.path.exists(raw):
                print('missing', raw)
                continue
            path = os.path.join(out, f'{i:02d}.png')
            slide(raw, lang, name, premium, captions[lang], spec, reserve).save(path)
            print(path)


if __name__ == '__main__':
    main()
