"""The publication folders of a lot: one per post, with the files to upload
and the words to paste on each network, and the lot's index.

    python3 -m marketing.video.publish [--only v1,v4] [--lang en] [--out marketing/out/social] [--words]

Each post of `lot.POSTS` gets `<out>/<date>-<piece>-<name>/`: its video (or
its slides) rendered from the raw recordings, its cover, and one text file
per network. English goes to the four networks; another language goes to
its Pinterest board only. `<out>/index.csv` lists the lot with a column per
network to tick; what is ticked there is kept when the lot is rebuilt, and
a post moved to another day keeps its folder's files under its new name.
`--words` rewrites the texts and the index without rendering anything.

A piece is made aside and moved into its folder once it is whole and
checked: a render that fails leaves the folder as it was. What a piece made
before and no longer makes (a slide taken out) is removed from it.
"""
import argparse
import csv
import glob
import os
import sys
import tempfile

# The landing page's own address (backend/src/lib/siteHosts.ts). A link to the
# app's address, as the posts published before 2026-12-22 carry, is sent on to it.
LANDING = 'https://diandiantracker.com/'
CAMPAIGN = 'videos'
TAGS = 5                    # hashtags at most, on every network (Instagram's own advice, 2025-12-18)
LIMITS = {'tiktok': 2200, 'instagram': 2200, 'youtube title': 100, 'pinterest title': 100, 'pinterest description': 500,
          'pinterest alt': 500}
# « iOS », not « iPhone »: the app runs on the iPad too (Charles, 2026-12-22).
STORE = {'en': 'Dian Dian is free on iOS and Android.', 'fr': 'Dian Dian est gratuite sur iOS et Android.'}
BIO = {'en': 'Link in bio.', 'fr': 'Lien dans la bio.'}
# The boards' names as the Pinterest profile shows them (read there 2026-12-22).
BOARD = {'en': 'Year in Pixels', 'fr': "Suivi d'humeur & habitudes"}
# Pinterest's « Thèmes étiquetés » for a pin, by the English board of its post.
# The names are the entries the pin builder's selector lists on this account,
# read there 2026-12-22: it lists them in French and finds nothing for an
# English name (« Bullet Journal » gives no result, « Journal à Bulles » is the
# entry), so the English names of marketing/pinterest/PLAN.md's first table
# could not be tagged. Readers never see them; they are chosen when a pin is
# created and cannot be added to a published pin, whose edit panel has no field
# for them (the first two pins went out without and were published again:
# Charles, « pas d'etiquette ?? »).
TOPICS = {
    'Year in Pixels': ('Journal à Bulles', 'Idées de Journal', 'Planificateur Personnel', 'Papeterie'),
    'Mood Tracker Ideas': ('Journal à Bulles', 'Idées de Journal', 'Développement Personnel', 'Développement Émotionnel'),
    'Habit Tracker': ('Journal à Bulles', 'Planificateur Personnel', 'Gestion du Temps', 'Développement Personnel'),
    'Sleep Tracker': ('Rituel de Sommeil', 'Dormir', 'Routine de Nuit', 'Journal à Bulles'),
}
# A pin's alternative text: what the pin is, its title, what one sees in it
# (the plan asks for a descriptive one; the same day: « texte alternatif est
# vide aussi »).
ALT = {
    'en': {'video': 'Screen recording of the Dian Dian app.', 'slides': 'Slideshow about the Dian Dian app.',
           'seen': 'One colored dot per day on a year-in-pixels grid, pixel-art style.'},
    'fr': {'video': "Capture vidéo de l'app Dian Dian.", 'slides': "Diaporama sur l'app Dian Dian.",
           'seen': 'Un point coloré par jour sur une grille year in pixels, style pixel-art.'},
}
TICKS = ('tiktok', 'instagram', 'youtube', 'pinterest', 'pinterest_fr')
COLUMNS = ('date', 'piece', 'kind', 'folder', 'note') + TICKS


def link(network, lang='en'):
    """The site's page with where the visitor comes from: one campaign per
    network and language, not per post (the App Store shows a campaign from
    five downloads only)."""
    return f'{LANDING}?utm_source={network}&utm_medium=social&utm_campaign={CAMPAIGN}-{lang}'


def folder(post):
    return f"{post['date']}-{post['piece']}-{post['name']}"


def texts(post, lang):
    """The words to paste, as {file name: text}. English: one file per
    network. Another language: its Pinterest file alone. A text over its
    network's limit, or more than five hashtags, is refused with the post's
    name."""
    w = post['words'][lang]
    who = f"{folder(post)} ({lang})"
    if len(w['tags']) > TAGS:
        raise ValueError(f"{who}: {len(w['tags'])} hashtags, {TAGS} at most")
    tags = ' '.join('#' + t for t in w['tags'])
    out = {
        # The app's name, not an address: a caption's address is not a link
        # there, and the name is what one types in a store.
        'tiktok': f"{w['line']}\n\n{STORE[lang]}\n\n{tags}\n",
        'instagram': f"{w['line']}\n\n{w['more']}\n\n{STORE[lang]} {BIO[lang]}\n\n{tags}\n",
        'youtube title': w['title'],
        'youtube description': f"{w['line']}\n{w['more']}\n\n{STORE[lang]}\n{link('youtube', lang)}\n",
        'pinterest title': w['title'],
        'pinterest description': f"{w['line']} {w['more']} {STORE[lang]}",
        'pinterest alt': f"{ALT[lang][post['kind']]} {w['title'] if w['title'][-1] in '.!?' else w['title'] + '.'} {ALT[lang]['seen']}",
    }
    for name, limit in LIMITS.items():
        if len(out[name]) > limit:
            raise ValueError(f'{who}: {name} is {len(out[name])} characters, {limit} at most')
    english_board = post.get('board', BOARD['en'])
    if english_board not in TOPICS:
        raise ValueError(f'{who}: no topics for the board « {english_board} »')
    board = english_board if lang == 'en' else BOARD[lang]
    pinterest = (f"TITLE\n{out['pinterest title']}\n\nDESCRIPTION\n{out['pinterest description']}\n\n"
                 f"LINK\n{link('pinterest', lang)}\n\nBOARD\n{board}\n\n"
                 f"TOPICS\n{', '.join(TOPICS[english_board])}\n\nALT\n{out['pinterest alt']}\n")
    if lang != 'en':
        return {f'pinterest-{lang}.txt': pinterest}
    return {
        'tiktok.txt': out['tiktok'],
        'instagram.txt': out['instagram'],
        'youtube.txt': f"TITLE\n{out['youtube title']}\n\nDESCRIPTION\n{out['youtube description']}",
        'pinterest.txt': pinterest,
    }


README = """The lot's posts, one folder a day: <date>-<piece>-<name>.

A video (v…): the .mp4 goes to TikTok, Instagram (Reel), YouTube (Short) and
Pinterest (video pin); the .jpg beside it is its cover. Upload that .jpg as
the cover rather than keep the frame the network picks: on v3, v7 and v9 the
first frame's caption stops on a comma the video goes on from, the cover's
does not.
A slideshow (d…): the numbered .jpg go to TikTok (photo mode); those under
instagram/ to an Instagram carousel; the .mp4 to YouTube, which has no
photo mode, and to Pinterest (a video pin: a carousel there holds five
images at most), with the first slide as its cover.

The words to paste are in tiktok.txt, instagram.txt, youtube.txt and
pinterest.txt. The -fr files go to the French Pinterest board alone, with
the words of pinterest-fr.txt: a .mp4 and its cover .jpg for each post.
A Pinterest text also gives the TOPICS to tag (the pin builder's « Thèmes
étiquetés ») and the ALT text (« Plus d'options » → « Texte alternatif »).
The topics are spelled as the selector lists them on this account, in French,
for the English pins too: type a name, wait for the list, pick the entry; an
English name finds nothing. Tag them before publishing: topics cannot be
added to a published pin.
The link in the bio of TikTok and Instagram:
  {tiktok}
  {instagram}

index.csv lists the lot; put an x in a network's column once the post is
out there. Rebuilding the lot keeps what is ticked.
"""


def _listed(path):
    """The index's lines by piece, as they are in the file — also one saved
    back by a spreadsheet with semicolons. A file that is not the lot's
    index is refused."""
    if not os.path.exists(path):
        return {}
    with open(path, newline='', encoding='utf-8-sig') as f:
        head = f.readline()
        f.seek(0)
        reader = csv.DictReader(f, delimiter=';' if head.count(';') > head.count(',') else ',')
        rows = list(reader)
    if not set(COLUMNS) <= set(reader.fieldnames or []):
        raise ValueError(f"{path} is not the lot's index (its first line should name: {', '.join(COLUMNS)}): move it away or repair it")
    return {row['piece']: row for row in rows}


def index(posts, out_dir):
    """Writes `<out>/index.csv`, one line per post in the order of their
    dates, and README.txt. The ticks already in the file are kept, by piece:
    a post moved to another day or renamed keeps them, and its folder takes
    its new name with what it holds."""
    pieces = [post['piece'] for post in posts]
    twice = sorted({piece for piece in pieces if pieces.count(piece) > 1})
    if twice:
        raise ValueError(f"{', '.join(twice)} is posted twice in the lot: the index and the folders go by piece")
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, 'index.csv')
    listed = _listed(path)
    for post in posts:
        was = listed.get(post['piece'], {}).get('folder')
        old, new = os.path.join(out_dir, was or ''), os.path.join(out_dir, folder(post))
        if was and was != folder(post) and os.path.isdir(old):
            if os.path.exists(new):
                raise ValueError(f"{post['piece']} moved from {was} to {folder(post)}, and both folders exist: keep one")
            os.rename(old, new)
    with open(os.path.join(out_dir, 'README.txt'), 'w', encoding='utf-8') as f:
        f.write(README.format(tiktok=link('tiktok'), instagram=link('instagram')))
    with open(path, 'w', newline='', encoding='utf-8') as f:
        w = csv.DictWriter(f, fieldnames=COLUMNS)
        w.writeheader()
        for post in sorted(posts, key=lambda p: (p['date'], p['piece'])):
            row = {'date': post['date'], 'piece': post['piece'], 'kind': post['kind'], 'folder': folder(post), 'note': post.get('note', '')}
            row.update({t: listed.get(post['piece'], {}).get(t, '') for t in TICKS})
            w.writerow(row)
    return path


def _clear(directory, piece, lang):
    """Removes what `piece` made for `lang` in its folder before."""
    for sub in ('', 'instagram'):
        for old in glob.glob(os.path.join(glob.escape(os.path.join(directory, sub)), f'{piece}-{lang}[.-]*')):
            os.remove(old)


def build(posts, out_dir, lang, make=None, lot=None):
    """Builds each post's folder for `lang`: `make(post, lang, directory)`
    renders the files to upload into a directory of its own and returns
    their names (None: the words alone); they replace the piece's former
    files in the post's folder once all are there. A post it makes nothing
    for, or that fails, is an error and leaves its folder as it was. The
    index — of `lot` when `posts` is only a part of it — is written first,
    then each folder's files and texts. Returns the folders."""
    for post in posts:                       # every text is checked before anything is rendered
        texts(post, lang)
    index(lot or posts, out_dir)
    done = []
    for post in posts:
        directory = os.path.join(out_dir, folder(post))
        if make is not None:
            with tempfile.TemporaryDirectory(prefix='.making-', dir=out_dir) as aside:
                made = make(post, lang, aside)
                missing = [name for name in made or [] if not os.path.exists(os.path.join(aside, name))]
                if not made or missing:
                    raise ValueError(f"{folder(post)} ({lang}): nothing to upload was made" + (f" ({', '.join(missing)} missing)" if missing else ''))
                os.makedirs(directory, exist_ok=True)
                _clear(directory, post['piece'], lang)
                for name in made:
                    os.makedirs(os.path.dirname(os.path.join(directory, name)), exist_ok=True)
                    os.replace(os.path.join(aside, name), os.path.join(directory, name))
        os.makedirs(directory, exist_ok=True)
        for name, text in texts(post, lang).items():
            with open(os.path.join(directory, name), 'w', encoding='utf-8') as f:
                f.write(text)
        done.append(directory)
    return done


def make(post, lang, directory):
    """The real maker: a video rendered from its recording and checked, or a
    slideshow composed from its stills."""
    from . import check, render
    from .specs import VIDEOS
    if post['kind'] == 'video':
        path = os.path.join(directory, f"{post['piece']}-{lang}.mp4")
        render.render(VIDEOS[post['piece']], lang, path)
        problems = check.check(path)
        if problems:
            raise ValueError(f"{path}: {'; '.join(problems)}")
        return [os.path.basename(path), os.path.splitext(os.path.basename(path))[0] + '.jpg']
    from . import slides
    return slides.publish(post['piece'], lang, directory, photos=lang == 'en')     # photo posts and carousels are English alone


def main():
    from .lot import POSTS
    from .specs import LANGS
    root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
    p = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    p.add_argument('--only', help='pieces, comma-separated (default: the whole lot)')
    p.add_argument('--lang', default='en', choices=LANGS)
    p.add_argument('--out', default=os.path.join(root, 'marketing', 'out', 'social'))
    p.add_argument('--words', action='store_true', help='the texts and the index only, nothing rendered')
    a = p.parse_args()
    wanted = a.only.split(',') if a.only else None
    unknown = [w for w in wanted or [] if w not in {post['piece'] for post in POSTS}]
    if unknown:
        raise SystemExit(f"no such piece in the lot: {', '.join(unknown)}")
    posts = [post for post in POSTS if not wanted or post['piece'] in wanted]
    for directory in build(posts, a.out, a.lang, None if a.words else make, POSTS):
        print(directory)


if __name__ == '__main__':
    sys.exit(main())
