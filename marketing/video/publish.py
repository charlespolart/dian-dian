"""The publication folders of a lot: one per post, with the files to upload
and the words to paste on each network, and the lot's index.

    python3 -m marketing.video.publish [--only v1,v4] [--lang en] [--out marketing/out/social] [--words]

Each post of `lot.POSTS` gets `<out>/<date>-<piece>-<name>/`: its video (or
its slides) rendered there from the raw recordings, its cover, and one text
file per network. English goes to the four networks; another language goes
to its Pinterest board only. `<out>/index.csv` lists the lot with a column
per network to tick; what is ticked there is kept when the lot is rebuilt.
`--words` rewrites the texts and the index without rendering anything.
"""
import argparse
import csv
import os
import sys

LANDING = 'https://diandian.overridedev.com/'
CAMPAIGN = 'videos'
NETWORKS = ('tiktok', 'instagram', 'youtube', 'pinterest')
TAGS = 5                    # hashtags at most, on every network (Instagram's own advice, 2025-12-18)
LIMITS = {'tiktok': 2200, 'instagram': 2200, 'youtube title': 100, 'pinterest title': 100, 'pinterest description': 500}
STORE = {'en': 'Dian Dian is free on iPhone and Android.', 'fr': 'Dian Dian est gratuite sur iPhone et Android.'}
BIO = {'en': 'Link in bio.', 'fr': 'Lien dans la bio.'}
BOARD = {'en': 'Year in Pixels', 'fr': "Suivi d'humeur & habitudes (FR)"}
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
        'tiktok': f"{w['line']}\n\n{tags}\n",
        'instagram': f"{w['line']}\n\n{w['more']}\n\n{STORE[lang]} {BIO[lang]}\n\n{tags}\n",
        'youtube title': w['title'],
        'youtube description': f"{w['line']}\n{w['more']}\n\n{STORE[lang]}\n{link('youtube', lang)}\n",
        'pinterest title': w['title'],
        'pinterest description': f"{w['line']} {w['more']} {STORE[lang]}",
    }
    for name, limit in LIMITS.items():
        if len(out[name]) > limit:
            raise ValueError(f'{who}: {name} is {len(out[name])} characters, {limit} at most')
    board = post.get('board', BOARD['en']) if lang == 'en' else BOARD[lang]
    pinterest = (f"TITLE\n{out['pinterest title']}\n\nDESCRIPTION\n{out['pinterest description']}\n\n"
                 f"LINK\n{link('pinterest', lang)}\n\nBOARD\n{board}\n")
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
Pinterest (video pin); the .jpg beside it is its cover.
A slideshow (d…): the numbered .jpg go to TikTok (photo mode) and to
Pinterest; those under instagram/ to an Instagram carousel; the .mp4 to
YouTube, which has no photo mode.

The words to paste are in tiktok.txt, instagram.txt, youtube.txt and
pinterest.txt (pinterest-fr.txt: the French board, with the -fr files).
The link in the bio of TikTok and Instagram:
  {tiktok}
  {instagram}

index.csv lists the lot; put an x in a network's column once the post is
out there. Rebuilding the lot keeps what is ticked.
"""


def index(posts, out_dir):
    """Writes `<out>/index.csv`: one line per post, in the order of their
    dates. The ticks already in the file are kept."""
    with open(os.path.join(out_dir, 'README.txt'), 'w', encoding='utf-8') as f:
        f.write(README.format(tiktok=link('tiktok'), instagram=link('instagram')))
    path = os.path.join(out_dir, 'index.csv')
    ticked = {}
    if os.path.exists(path):
        with open(path, newline='', encoding='utf-8') as f:
            ticked = {row['folder']: row for row in csv.DictReader(f)}
    with open(path, 'w', newline='', encoding='utf-8') as f:
        w = csv.DictWriter(f, fieldnames=COLUMNS)
        w.writeheader()
        for post in sorted(posts, key=lambda p: (p['date'], p['piece'])):
            row = {'date': post['date'], 'piece': post['piece'], 'kind': post['kind'], 'folder': folder(post), 'note': post.get('note', '')}
            row.update({t: ticked.get(folder(post), {}).get(t, '') for t in TICKS})
            w.writerow(row)
    return path


def build(posts, out_dir, lang, make=None, lot=None):
    """Builds each post's folder for `lang`: `make(post, lang, directory)`
    renders the files to upload there and returns their names (None: the
    words alone); a post it makes nothing for is an error, not an empty
    folder. Then the texts, then the index — of `lot` when `posts` is only a
    part of it. Returns the folders."""
    for post in posts:                       # every text is checked before anything is rendered
        texts(post, lang)
    done = []
    for post in posts:
        directory = os.path.join(out_dir, folder(post))
        os.makedirs(directory, exist_ok=True)
        if make is not None:
            made = make(post, lang, directory)
            missing = [name for name in made or [] if not os.path.exists(os.path.join(directory, name))]
            if not made or missing:
                raise ValueError(f"{folder(post)} ({lang}): nothing to upload was made" + (f" ({', '.join(missing)} missing)" if missing else ''))
        for name, text in texts(post, lang).items():
            with open(os.path.join(directory, name), 'w', encoding='utf-8') as f:
                f.write(text)
        done.append(directory)
    index(lot or posts, out_dir)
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
    return slides.publish(post['piece'], lang, directory, feed=lang == 'en')      # Instagram is English alone


def main():
    from .lot import POSTS
    root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
    p = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    p.add_argument('--only', help='pieces, comma-separated (default: the whole lot)')
    p.add_argument('--lang', default='en')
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
