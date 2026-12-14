"""The website's images (backend/public/shots/2), cut out of the real app.

The landing page (backend/src/lib/landingPage.ts) shows the app as the store
screenshots do: pieces of real screens taped on the dotted paper, and whole
screens in a drawn phone. Everything here comes from the same raw shots as
the store screenshots (marketing/store_screens.py), in the four languages,
plus one screen recording for the phone at the top of the page.

    python3 marketing/site_assets.py [--raw marketing/out/store/raw] [--clips marketing/out/social/raw]
                                     [--out backend/public/shots/2] [--only en]

<raw> holds iphone-<lang>/<lang>-<shot>.png (see store_screens.py); <clips>
holds <lang>-week-year-home.mov, the recording of a week being colored and
the year it belongs to (English and French only: the Chinese pages show a
still of the year instead). --only takes a site language: en, fr, zh-CN or
zh-TW. Per language, <out>/<site language>/ gets:

    card-1..6.webp   the six tracker cards of the home screen
    dialog.webp      the color dialog with its note
    widget-1..4.webp the four home-screen widgets
    home year month week stats links dark sakura .webp   whole screens
    hero.mp4, hero.webp   the recording and its first frame (en, fr)

and, for every language, <out>/og.jpg, the image of a shared link
(1200x630), and <out>/icon.webp, the app's own icon (the cat's face) as the
stores show it, taken from the iOS icon set.

A file is written beside its place and moved there once whole: a run that
fails leaves the folder as it was, never a cut recording that would be served.

Needs Pillow with WebP, and ffmpeg with libx264 for the recordings.
"""
import argparse
import os
import subprocess
import sys
import tempfile

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
from common import BG, DOT_BORDER, EMPTY, PALETTES, SUBTITLE, TITLE, dotted_background  # noqa: E402
from header_page import title_block  # noqa: E402
from store_screens import CARDS, CARD_RADIUS, DIALOG_RADIUS, WIDGETS, dialog_box, rounded, widget_cut  # noqa: E402

# The app's icon as the stores show it, and its width on the site: three
# times the 88 points of the page's last section.
APP_ICON = os.path.join(ROOT, 'flutter_app/ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png')
ICON_W = 264

# The site's language codes, and the raw shots' own.
LANGS = {'en': 'en', 'fr': 'fr', 'zh-CN': 'zhCN', 'zh-TW': 'zhTW'}
# The site languages whose page plays a recording: the same list as RECORDED
# in backend/src/lib/landingPage.ts, which names hero.mp4 and hero.webp there.
RECORDED = ('en', 'fr')

# Whole screens: the site's name, the raw shot.
SCREENS = [('home', '01-home'), ('year', 'x-mood-year'), ('month', 'x-month'), ('week', '06-week'),
           ('stats', '03-stats'), ('links', '04-links'), ('dark', '08-dark'), ('sakura', 'x-sakura')]
# Widths in pixels, twice what the page shows at its largest.
SCREEN_W, DIALOG_W, WIDGET_SCALE = 540, 640, 2 / 3

# The recording: the week is colored from 0.9 s, the year is in place at
# 10.3 s and left at 12.4 s. The loop opens on the year (a full first frame
# for whoever sees no motion), then the empty week fades in.
YEAR_FROM, YEAR_TO, WEEK_FROM, FADE = 10.3, 12.4, 0.9, 0.35


def webp(im, path, quality=84):
    whole = path + '.part'
    im.save(whole, 'WEBP', quality=quality, method=6, alpha_quality=100)
    os.replace(whole, path)
    return os.path.getsize(path)


def fit_width(im, width):
    return im.resize((width, round(im.height * width / im.width)), Image.LANCZOS)


def pieces(raw, out, site, lang):
    shot = lambda name: Image.open(os.path.join(raw, f'iphone-{lang}', f'{lang}-{name}.png')).convert('RGB')
    total = 0
    home = shot('01-home')
    for i, box in enumerate(CARDS, 1):
        total += webp(rounded(home.crop(box), CARD_RADIUS), f'{out}/{site}/card-{i}.webp', 88)
    today = shot('02-today')
    dialog = rounded(today.crop(dialog_box(today)), DIALOG_RADIUS)
    total += webp(fit_width(dialog, DIALOG_W), f'{out}/{site}/dialog.webp', 88)
    widgets = shot('05-widgets')
    for i, box in enumerate(WIDGETS, 1):
        cut = widget_cut(widgets, box)
        total += webp(fit_width(cut, round(cut.width * WIDGET_SCALE)), f'{out}/{site}/widget-{i}.webp', 88)
    for name, source in SCREENS:
        total += webp(fit_width(shot(source), SCREEN_W), f'{out}/{site}/{name}.webp')
    return total


def recording(clips, out, site, lang):
    """The phone's loop and its first frame, for a language of RECORDED."""
    source = os.path.join(clips, f'{lang}-week-year-home.mov')
    if not os.path.exists(source):
        sys.exit(f'{site}: no recording at {source}, and the page of this language plays one')
    target = f'{out}/{site}/hero.mp4'
    year, week = YEAR_TO - YEAR_FROM, YEAR_FROM - WEEK_FROM
    graph = (f'[0:v]trim=start={YEAR_FROM}:end={YEAR_TO},setpts=PTS-STARTPTS,fps=30,scale={SCREEN_W}:-2[year];'
             f'[0:v]trim=start={WEEK_FROM}:end={YEAR_FROM},setpts=PTS-STARTPTS,fps=30,scale={SCREEN_W}:-2[week];'
             f'[year][week]xfade=transition=fade:duration={FADE}:offset={year - FADE:.2f},format=yuv420p[v]')
    with tempfile.TemporaryDirectory() as work:
        clip, frame = os.path.join(work, 'hero.mp4'), os.path.join(work, 'hero.png')
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', source, '-filter_complex', graph, '-map', '[v]', '-an',
                        '-c:v', 'libx264', '-profile:v', 'main', '-crf', '30', '-preset', 'veryslow',
                        '-t', f'{year + week - FADE:.2f}', '-movflags', '+faststart', clip], check=True)
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', clip, '-frames:v', '1', frame], check=True)
        still = Image.open(frame).convert('RGB')
        # Both are ready: they go to their place together.
        with open(clip, 'rb') as whole, open(target + '.part', 'wb') as part:
            part.write(whole.read())
        os.replace(target + '.part', target)
        webp(still, f'{out}/{site}/hero.webp')
    return os.path.getsize(target)


def shared_link_image(path):
    """点点 over « Dian Dian » and a week of mood dots on the dotted paper,
    as on the Play feature graphic, at the size of a link's preview."""
    S = 4
    W, H = 1200 * S, 630 * S
    img = Image.new('RGBA', (W, H), BG)
    dotted_background(img, step=150, radius=9, scale=0.9)
    d = ImageDraw.Draw(img)
    f_cjk, f_lat, cjk, lat, gap, cw, ch, lw, lh = title_block(size=700)
    r, step, row_gap = 40, 126, 150
    top = (H - (ch + gap + lh + row_gap + r)) / 2
    d.text((W / 2 - cw / 2 - cjk[0], top - cjk[1]), '点点', font=f_cjk, fill=TITLE)
    d.text((W / 2 - lw / 2 - lat[0], top + ch + gap - lat[1]), 'Dian Dian', font=f_lat, fill=SUBTITLE)
    pal = PALETTES['MOOD']
    y = top + ch + gap + lh + row_gap
    for i, c in enumerate([pal[3], pal[2], pal[1], pal[1], pal[4], pal[2], None]):
        x = W / 2 + (i - 3) * step
        if c:
            d.ellipse([x - r, y - r, x + r, y + r], fill=c)
        else:
            d.ellipse([x - r, y - r, x + r, y + r], fill=EMPTY, outline=DOT_BORDER, width=5)
    img.convert('RGB').resize((1200, 630), Image.LANCZOS).save(path, 'JPEG', quality=90, optimize=True)


def app_icon(path):
    """The app's icon, square: the page rounds its corners itself."""
    if not os.path.exists(APP_ICON):
        sys.exit(f'site_assets: the app icon is missing ({APP_ICON})')
    icon = Image.open(APP_ICON).convert('RGB')
    return webp(icon.resize((ICON_W, ICON_W), Image.LANCZOS), path, quality=92)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--raw', default=os.path.join(ROOT, 'marketing/out/store/raw'))
    ap.add_argument('--clips', default=os.path.join(ROOT, 'marketing/out/social/raw'))
    ap.add_argument('--out', default=os.path.join(ROOT, 'backend/public/shots/2'))
    ap.add_argument('--only', choices=list(LANGS), help='one site language')
    a = ap.parse_args()
    for site, lang in LANGS.items():
        if a.only and a.only != site:
            continue
        os.makedirs(f'{a.out}/{site}', exist_ok=True)
        size = pieces(a.raw, a.out, site, lang)
        clip = recording(a.clips, a.out, site, lang) if site in RECORDED else 0
        print(f'{site}: images {size // 1024} KB' + (f', recording {clip // 1024} KB' if clip else ', no recording'))
    shared_link_image(f'{a.out}/og.jpg')
    print('og.jpg', os.path.getsize(f'{a.out}/og.jpg') // 1024, 'KB')
    print('icon.webp', app_icon(f'{a.out}/icon.webp') // 1024, 'KB')


if __name__ == '__main__':
    main()
