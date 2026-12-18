"""The slideshows: still pictures of the real app on its paper, a line of
text over each, a title first and the end card last.

    python3 -m marketing.video.slides d1 [--lang en] --out <dir> [--raw <dir>]

A slideshow is made in two formats, the same slides laid out again for each
(nothing is cropped through a text): `tall`, 1080x1920, for TikTok's photo
mode and Pinterest; `feed`, 1080x1350, for an Instagram carousel. The tall
slides also make a video (2.5 s a slide, the app's small bubble at each
change) for YouTube, which has no photo mode.

The stills are captures of the app (the scene `stills` of
flutter_app/integration_test/promo_clips_app_test.dart), never drawn.
"""
import argparse
import functools
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

from . import draw, render, source
from .draw import PALETTES, TEXT, TITLE
from .specs import LANGS

CUT = 170                   # the screen is shown from this line down: under the status bar
SLIDE, FADE = 2.5, 0.25     # the video: seconds a slide, and its crossfade into the next
HEAD_SIZES = (96, 88, 80, 72, 64, 56, 48)

# `safe`: where a text may be. `text`: the line a caption starts at (its
# top: one line or two, the screen under it stays where it is). `screen`:
# the line of the image where the screen's cut line sits, and its scale —
# the tracker's card is whole in both formats. `cover`: the scale of the
# capture under a title or a list, which runs off the bottom of the slide.
# It is cut in the middle of what it shows, as a close-up: in the tall
# format at 0.6 the cut fell five lines before the end of a year's grid and
# read as a mistake (Charles, 2026-12-18: « comme si c'était coupé »), so
# the screen is larger there; in the feed format 0.6 already cuts mid-grid.
FORMATS = {
    'tall': {'size': (draw.W, draw.H), 'safe': draw.SAFE, 'text': 280, 'screen': 480, 'scale': 0.6, 'cover': 0.8},
    'feed': {'size': (1080, 1350), 'safe': (60, 50, 1020, 1300), 'text': 60, 'screen': 250, 'scale': 0.46, 'cover': 0.6},
}
LIST_SIZES = (64, 56, 48)
CARD_END = 2510                # the line of the screen where a tracker's card ends (measured on the stills: 2507)
PAPER_FROM = 'mood-year'       # a still whose corner shows the paper, for those whose corner does not

TEMPLATES = {
    'mood': {'en': 'Mood', 'fr': 'Humeur'},
    'sleep': {'en': 'Sleep', 'fr': 'Sommeil'},
    'exercise': {'en': 'Exercise', 'fr': 'Sport'},
    'reading': {'en': 'Reading', 'fr': 'Lecture'},
    'habits': {'en': 'One habit', 'fr': 'Une habitude'},
    'cycle': {'en': 'Cycle', 'fr': 'Cycle'},
    'study': {'en': 'Study', 'fr': 'Études'},
    'spending': {'en': 'Spending', 'fr': 'Dépenses'},
    'emotions': {'en': 'Emotions', 'fr': 'Émotions'},
}


def _numbered(ids):
    return [{'still': f'{t}-year', 'text': {lang: f'{i}. {name}' for lang, name in TEMPLATES[t].items()}} for i, t in enumerate(ids, 1)]


END = {'end': True}
SLIDESHOWS = {
    'd1': [
        {'title': {'en': '5 things\nworth\ntracking\nin 2027', 'fr': '5 choses\nà suivre\nen 2027'}, 'cover': 'mood-year'},
        *_numbered(['mood', 'sleep', 'reading', 'exercise', 'habits']),
        END,
    ],
    'd2': [
        {'title': {'en': 'How a year\nin pixels\nworks', 'fr': 'Une année\nen pixels,\nmode\nd\'emploi'}, 'cover': 'mood-week'},
        {'still': 'mood-editor', 'text': {'en': 'One day,\none color.', 'fr': 'Un jour,\nune couleur.'}},
        {'still': 'mood-week-note', 'text': {'en': 'A week is\nseven dots.', 'fr': 'Une semaine,\nsept points.'}},
        {'still': 'mood-year', 'text': {'en': 'A year\nis 365.', 'fr': 'Une année,\n365.'}},
        END,
    ],
    'd3': [
        {'title': {'en': '9 tracker\nideas\nfor 2027', 'fr': '9 idées\nde trackers\npour 2027'}, 'cover': 'emotions-year'},
        *_numbered(list(TEMPLATES)),
        END,
    ],
    'd4': [
        {'title': {'en': 'One app,\nthree ways\nto fill\na year', 'fr': 'Une app,\ntrois façons\nde remplir\nune année'}, 'cover': 'sleep-year'},
        {'still': 'mood-year', 'text': {'en': 'Your mood.', 'fr': 'Votre humeur.'}},
        {'still': 'sleep-year', 'text': {'en': 'Your sleep.', 'fr': 'Votre sommeil.'}},
        {'still': 'reading-year', 'text': {'en': 'Your reading.', 'fr': 'Vos lectures.'}},
        END,
    ],
    'd5': [
        {'title': {'en': 'Your year\nat a glance', 'fr': 'Votre année\nd\'un coup\nd\'œil'}, 'cover': 'mood-month'},
        {'still': 'mood-year', 'text': {'en': 'The year.', 'fr': 'L\'année.'}},
        {'still': 'mood-month', 'text': {'en': 'A month.', 'fr': 'Un mois.'}},
        {'still': 'mood-week', 'text': {'en': 'A week.', 'fr': 'Une semaine.'}},
        {'still': 'mood-editor', 'text': {'en': 'One day,\nand its note.', 'fr': 'Un jour,\net sa note.'}},
        END,
    ],
    'd6': [
        {'title': {'en': 'New Year\nreset\nchecklist', 'fr': 'Nouvelle\nannée :\nla checklist'}, 'cover': 'mood-next-year'},
        {'head': {'en': 'Four steps.', 'fr': 'Quatre étapes.'}, 'under': 'list',
         'list': [{'en': 'Pick one thing\nto track', 'fr': 'Choisir une chose\nà suivre'},
                  {'en': 'Choose\nyour colors', 'fr': 'Choisir\nses couleurs'},
                  {'en': 'Place\nthe first dot', 'fr': 'Poser\nle premier point'},
                  {'en': 'Come back\ntomorrow', 'fr': 'Revenir\ndemain'}]},
        {'still': 'mood-year', 'text': {'en': 'Then let\nthe year fill in.', 'fr': 'Puis laisser\nl\'année se remplir.'}},
        END,
    ],
}


@functools.lru_cache(maxsize=None)
def still(name, lang, raw_dir=render.RAW):
    """A capture of the app, as an (H, W, 3) array (kept: one is read once)."""
    path = os.path.join(raw_dir, f'{lang}-still-{name}.png')
    if not os.path.exists(path):
        raise ValueError(f'no still {path}: capture it first (the scene « stills »)')
    shot = np.asarray(Image.open(path).convert('RGB'))
    if (shot.shape[1], shot.shape[0]) != source.SIZE:
        raise ValueError(f'{path} is {shot.shape[1]}x{shot.shape[0]}, the slides are laid out for {source.SIZE[0]}x{source.SIZE[1]}')
    return shot


def staged(shot, fmt, at=None, scale=None, paper=None):
    """The still on the app's paper: the screen from its cut line down,
    centred, its cut line on the line `at` of the image (the format's own
    by default) at `scale` (the format's); the paper goes on around it in
    the screen's own phase, so no seam shows, and a band across the screen
    (the list's header) goes on to the slide's sides, as in the videos.

    The paper is cut from the still's own corner (dimmed with it under a
    dialog) — or, where that corner shows something else (the list of
    trackers: a card), from `paper`, a screen that shows it."""
    size, scale, at = fmt['size'], scale or fmt['scale'], fmt['screen'] if at is None else at
    w, h = round(size[0] / scale), round(size[1] / scale)
    if w < shot.shape[1]:
        raise ValueError(f'a scale of {scale} would cut the sides of the screen')
    x0, y0 = (shot.shape[1] - w) // 2, CUT - round(at / scale)
    own = paper is None or render.is_paper(render.paper_tile(shot), render.paper_tile(paper))
    canvas = render.paper_around(shot if own else paper, (x0, y0, w, h)).copy()
    canvas[CUT - y0:] = render.laid(shot, canvas[CUT - y0:], (x0, CUT, w, h - (CUT - y0)))
    return Image.fromarray(canvas).resize(size, Image.LANCZOS)


@functools.lru_cache(maxsize=None)
def _paper(size):
    return draw.paper(size)


@functools.lru_cache(maxsize=None)
def _end(size):
    """The end card's last picture, in a format: its block is centred in the
    tall format's safe box, and the feed's picture is cut around it."""
    card = draw.end_card(60.0, _paper((draw.W, draw.H)))
    if size == card.size:
        return card
    top = (draw.SAFE[1] + draw.SAFE[3]) // 2 - size[1] // 2
    return card.crop((0, top, size[0], top + size[1]))


def _width(fmt, x=None):
    """The widest a text centred on `x` (the middle by default) may be."""
    x = fmt['size'][0] // 2 if x is None else x
    return 2 * min(x - fmt['safe'][0], fmt['safe'][2] - x)


def _caption(text, fmt):
    """A caption sticker as wide as the format lets one centred in it be,
    its box's padding counted."""
    return draw.sticker(text, _width(fmt) - 2 * 40)


def _paste(image, piece, top, fmt, what):
    """Pastes `piece` centred in the width, its top on the line `top`, and
    returns its box. A piece that leaves the format's safe box is refused."""
    box = (fmt['size'][0] // 2 - piece.width // 2, top)
    box += (box[0] + piece.width, box[1] + piece.height)
    safe = fmt['safe']
    if box[0] < safe[0] or box[1] < safe[1] or box[2] > safe[2] or box[3] > safe[3]:
        raise ValueError(f'{what}: at {box}, outside the safe box {safe}')
    image.alpha_composite(piece, box[:2])
    return box


def _week(image, mid, y):
    """The week of dots of the end card."""
    d = ImageDraw.Draw(image)
    for i, colour in enumerate(draw.END_MOODS):
        x, r = mid + (i - 3) * draw.DOT_STEP, draw.DOT_R
        d.ellipse([x - r, y - r, x + r, y + r], fill=PALETTES['MOOD'][colour])


def _title(slide, lang, fmt, stage, what):
    """A title: large, the week of dots under it, and under them a capture
    of the app running off the bottom of the slide — or, without one, the
    title in the middle of the safe box. `stage(name, at, scale)` gives a
    capture staged on its paper."""
    size, safe, mid = fmt['size'], fmt['safe'], fmt['size'][0] // 2
    head = draw.fit_text(slide['title'][lang], _width(fmt), HEAD_SIZES, TITLE)
    block = head.height + 70 + 2 * draw.DOT_R
    if 'cover' not in slide:
        image = _paper(size).convert('RGBA')
        top = (safe[1] + safe[3]) // 2 - block // 2
    else:
        top = safe[1] + 20
        image = stage(slide['cover'], top + block + 90, fmt['cover']).convert('RGBA')
    box = _paste(image, head, top, fmt, what)
    _week(image, mid, box[3] + 70 + draw.DOT_R)
    return image.convert('RGB'), [box]


def _list(slide, lang, fmt, stage, what):
    """A list: its heading as a caption, then a dot and a line for each
    entry, at the largest size at which the whole fits the safe box; under
    it, when the slide names one (`under`), a capture of the app running off
    the bottom, as under a title."""
    size, safe = fmt['size'], fmt['safe']
    head = _caption(slide['head'][lang], fmt)
    top = fmt['text'] + head.height + 80
    for px in LIST_SIZES:
        entries = [draw.text_image(entry[lang], px, TEXT, align='left') for entry in slide['list']]
        bullet, gap, cap = px, px, draw.text_image('H', px, TEXT).height
        heights = [e.height - e.info['rise'] - e.info['drop'] for e in entries]      # of the capitals
        wide = bullet * 2 + max(e.width for e in entries)
        if wide <= safe[2] - safe[0] and top + sum(heights) + gap * (len(entries) - 1) + entries[-1].info['drop'] <= safe[3]:
            break
    else:
        raise ValueError(f'{what}: the list does not fit the safe box, even at {LIST_SIZES[-1]} px')
    left = (safe[0] + safe[2]) // 2 - wide // 2 + bullet * 2      # in the middle of the safe box, which is not the slide's
    bottom = top + sum(heights) + gap * (len(entries) - 1) + entries[-1].info['drop']
    image = (stage(slide['under'], bottom + 110, fmt['cover']) if 'under' in slide else _paper(size)).convert('RGBA')
    boxes = [_paste(image, head, fmt['text'], fmt, what)]
    d = ImageDraw.Draw(image)
    y = top
    for i, (entry, height) in enumerate(zip(entries, heights)):
        r = bullet * 0.42
        cx, cy = left - bullet * 1.25, y + cap / 2
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=PALETTES['MOOD'][i % len(PALETTES['MOOD'])])
        image.alpha_composite(entry, (left, y - entry.info['rise']))
        boxes.append((left, y - entry.info['rise'], left + entry.width, y + height + entry.info['drop']))
        y += height + gap
    return image.convert('RGB'), boxes


def compose(piece, lang, kind='tall', load=still):
    """The slides of a slideshow in a format, as (image, boxes of its texts)."""
    fmt = FORMATS[kind]

    def stage(name, at=None, scale=None):
        return staged(load(name, lang), fmt, at, scale, load(PAPER_FROM, lang))

    out = []
    for n, slide in enumerate(SLIDESHOWS[piece], 1):
        what = f'{piece} slide {n} ({lang}, {kind})'
        if 'end' in slide:
            out.append((_end(fmt['size']), []))
        elif 'still' in slide:
            image = stage(slide['still']).convert('RGBA')
            box = _paste(image, _caption(slide['text'][lang], fmt), fmt['text'], fmt, what)
            out.append((image.convert('RGB'), [box]))
        elif 'title' in slide:
            out.append(_title(slide, lang, fmt, stage, what))
        else:
            out.append(_list(slide, lang, fmt, stage, what))
    return out


def video(images, path, seconds=SLIDE):
    """The tall slides as a video: each for `seconds`, fading into the next,
    the app's small bubble at each change; the master's encoding."""
    per, fade = int(round(seconds * render.FPS)), int(round(FADE * render.FPS))

    def frames():
        for i, image in enumerate(images):
            for k in range(per):
                yield Image.blend(images[i - 1], image, (k + 1) / fade) if i and k < fade - 1 else image

    sound = render.mix([(i * seconds, 'press') for i in range(1, len(images))], len(images) * seconds)
    return render.encode(frames(), sound, path)


def publish(piece, lang, directory, load=still, photos=True):
    """Writes a slideshow's files into `directory` and returns their names.
    With `photos`: the tall slides (`<piece>-<lang>-01.jpg` …, for a photo
    post), the feed ones under `instagram/` (a carousel), and the video of
    the tall ones. Without (a language that goes to Pinterest alone, where
    a carousel holds five images at most): the video and its cover, the
    first slide."""
    names = []
    tall = [image for image, _ in compose(piece, lang, 'tall', load)]
    if photos:
        os.makedirs(os.path.join(directory, 'instagram'), exist_ok=True)
        for sub, images in (('', tall), ('instagram', [image for image, _ in compose(piece, lang, 'feed', load)])):
            for n, image in enumerate(images, 1):
                name = os.path.join(sub, f'{piece}-{lang}-{n:02d}.jpg')
                image.save(os.path.join(directory, name), quality=93, subsampling=0)
                names.append(name)
    name = f'{piece}-{lang}.mp4'
    video(tall, os.path.join(directory, name))
    names.append(name)
    if not photos:
        tall[0].save(os.path.join(directory, f'{piece}-{lang}.jpg'), quality=93, subsampling=0)
        names.append(f'{piece}-{lang}.jpg')
    return names


def main():
    p = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    p.add_argument('piece', choices=sorted(SLIDESHOWS))
    p.add_argument('--lang', default='en', choices=LANGS)
    p.add_argument('--out', required=True)
    p.add_argument('--raw', default=render.RAW)
    a = p.parse_args()
    os.makedirs(a.out, exist_ok=True)
    for name in publish(a.piece, a.lang, a.out, lambda n, l: still(n, l, a.raw)):
        print(os.path.join(a.out, name))


if __name__ == '__main__':
    sys.exit(main())
