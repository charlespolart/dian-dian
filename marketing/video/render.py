"""Renders a video of specs.VIDEOS from its raw recording.

    python3 -m marketing.video.render <id> [--lang en] --out <dir> [--raw <dir>]

The recording is read at 60 frames a second; each frame is framed on the
app's own paper (continued around the screen when the frame is wider or
taller than it), the captions are laid over it, the end card follows. The
app's sounds are laid where the journal's gestures show on screen. Writes
<dir>/<id>-<lang>.mp4 (the master file) and <id>-<lang>.jpg (its cover: the
first frame, a caption's last comma dropped — see `standalone`).
"""
import argparse
import json
import math
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np
from PIL import Image

from . import draw, source
from .specs import LANGS, VIDEOS

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
RAW = os.path.join(ROOT, 'marketing', 'out', 'social', 'raw')
SOUNDS = os.path.join(ROOT, 'flutter_app', 'assets', 'sounds')
FPS = source.FPS
RATE = 44100                # the app's sounds; ffmpeg resamples to 48 kHz
FADE = 0.15                 # a caption's fade, in and out
PAPER = 48                  # the paper's dot grid on the screen, in pixels (16 pt)
USUAL = 0.75                # the scale the end card's paper is drawn at (draw.paper)
VEIL = 1.5                  # levels: a paper that changed by more is under a veil, by less it is the recording's grain


def window(size, frame):
    """The part of the screen a frame shows, in the screen's pixels:
    (x0, y0, width, height). It is centred on the screen, or on the frame's
    `x`. It may reach past the screen's sides and bottom (paper is drawn
    there), never above its top. A recording of another screen than the one
    the framings were chosen on is refused."""
    if tuple(size) != source.SIZE:
        raise ValueError(f'the recording is {size[0]}x{size[1]}, the framings are for {source.SIZE[0]}x{source.SIZE[1]}')
    if frame['top'] < 0:
        raise ValueError(f"a frame above the screen's top: {frame['top']}")
    w, h = round(draw.W / frame['scale']), round(draw.H / frame['scale'])
    return (size[0] - w) // 2 if 'x' not in frame else round(frame['x'] - w / 2), frame['top'], w, h


def camera(frame, marks, length, size=source.SIZE):
    """The window at each instant of the app's part: a function of the
    seconds, giving (x0, y0, width, height) in the screen's pixels. A dict
    is a still frame (`window`). A list is a move: each entry has its instant
    (`at`, an anchor) besides `top`, `scale` and, off the screen's centre,
    `x`; the window eases from an entry to the next and rests before the
    first and after the last."""
    if isinstance(frame, dict):
        still = window(size, frame)
        return lambda t: still
    for k in frame:
        window(size, k)
    keys = [(anchor(k['at'], marks, length), k['scale'], k['top'], k.get('x', size[0] / 2)) for k in frame]
    if any(b[0] < a[0] for a, b in zip(keys, keys[1:])):
        raise ValueError(f"the frame's moves are not in order of time: {', '.join(f'{k[0]:.2f}' for k in keys)} s")

    def at(t):
        j = next((n for n, k in enumerate(keys) if k[0] > t), len(keys))
        a, b = keys[max(0, j - 1)], keys[min(j, len(keys) - 1)]
        u = 0.0 if b[0] <= a[0] else min(1.0, max(0.0, (t - a[0]) / (b[0] - a[0])))
        u = u * u * (3 - 2 * u)
        scale = a[1] * (b[1] / a[1]) ** u          # a zoom is even in ratio, not in pixels
        w, h = draw.W / scale, draw.H / scale
        return a[3] + (b[3] - a[3]) * u - w / 2, a[2] + (b[2] - a[2]) * u, w, h
    return at


def reach(cam, n):
    """The box, in whole pixels of the screen, that holds the window of each
    of the `n` frames: (x0, y0, width, height)."""
    wins = [cam(k / FPS) for k in range(max(1, n))]
    x0, y0 = math.floor(min(w[0] for w in wins)), math.floor(min(w[1] for w in wins))
    return x0, y0, math.ceil(max(w[0] + w[2] for w in wins)) - x0, math.ceil(max(w[1] + w[3] for w in wins)) - y0


def paper_tile(frame):
    """One period of the paper's dot grid, where a screen of the app shows
    paper only: under the card, at the left."""
    ty, tx = frame.shape[0] - 54, PAPER
    return frame[ty:ty + PAPER, tx:tx + PAPER]


def is_paper(tile, first):
    """Whether `tile` still reads as the paper period `first`: as it is, or
    under a veil (a dialog's barrier dims the whole screen, its paper too).
    A flat colour or another content does not."""
    a = first.astype(float) - np.median(first.reshape(-1, 3), axis=0)
    b = tile.astype(float) - np.median(tile.reshape(-1, 3), axis=0)
    norm = np.sqrt((a * a).sum() * (b * b).sum())
    return bool(norm > 0 and (a * b).sum() / norm > 0.95)


def paper_around(first, win):
    """The window filled with the app's paper, cut from the recording itself
    (one period of its dot grid) and repeated in the screen's own phase, so
    the screen pasted on it shows no seam."""
    x0, y0, w, h = win
    ty, tx = first.shape[0] - 54, PAPER
    tile = paper_tile(first)
    ys = (np.arange(y0, y0 + h) - ty) % PAPER
    xs = (np.arange(x0, x0 + w) - tx) % PAPER
    return tile[ys][:, xs]


def laid(frame, ground, win):
    """The frame of the recording laid in its window, at the screen's own
    scale. Beside the screen the paper goes on — except on the lines of a
    band, another colour across the whole screen (the list's header): there
    the band's colour goes on to the window's sides, as it would on a wider
    screen. A band shows the same colour, not paper, at both edges of the
    screen: what passes one edge only (a page sliding in, a card crossing
    it) is none, and the sides stay paper."""
    x0, y0, w, h = win
    canvas = ground.copy()
    sx0, sx1 = max(0, x0), min(frame.shape[1], x0 + w)
    sy1 = min(frame.shape[0], y0 + h)
    rows = sy1 - y0
    canvas[0:rows, sx0 - x0:sx1 - x0] = frame[y0:sy1, sx0:sx1]
    sides = ((slice(0, sx0 - x0), slice(sx0, sx0 + 3)), (slice(sx1 - x0, w), slice(sx1 - 3, sx1)))
    # Both edges of the screen must be in the window: a frame closed in on
    # a part of the screen has no side to fill, or one alone.
    if rows <= 0 or sx0 != 0 or sx1 != frame.shape[1]:
        return canvas
    colours = [frame[y0:sy1, edge].astype(int).mean(axis=1) for _, edge in sides]
    papers = [ground[0:rows, edge.start - x0:edge.stop - x0].astype(int).mean(axis=1) for _, edge in sides]
    band = (np.abs(colours[0] - colours[1]).max(axis=1) <= 6) & (np.abs(colours[0] - papers[0]).max(axis=1) > 6) & (np.abs(colours[1] - papers[1]).max(axis=1) > 6)
    for (side, _), colour in zip(sides, colours):
        if side.stop > side.start:
            canvas[0:rows, side][band] = colour[band].round().astype(np.uint8)[:, None, :]
    return canvas


def view(canvas, box, win):
    """What the window shows of a canvas laid over `box`, as a 1080x1920
    image."""
    if tuple(win) == tuple(box):
        return canvas.resize((draw.W, draw.H), Image.LANCZOS)
    x, y = win[0] - box[0], win[1] - box[1]
    return canvas.resize((draw.W, draw.H), Image.LANCZOS, box=(x, y, x + win[2], y + win[3]))


def instants(marks, start, speed=1):
    """When each mark falls in the video, in seconds: {label: seconds}. A
    recording played `speed` times faster brings its marks that much closer."""
    return {m['label']: (m['t'] - start) / speed for m in marks}


def cut(journal, spec):
    """The part of a recording a video uses: (start, seconds, marks). It
    runs from `lead` seconds before its first mark to `tail` after its last
    one: the recording's own first and last, unless the spec names others
    (`first`, `last`: one recording may serve several videos). The marks
    are those in between."""
    labels = [m['label'] for m in journal]
    for key in ('first', 'last'):
        if spec.get(key) and spec[key] not in labels:
            raise ValueError(f"no mark {spec[key]!r} in the recording's journal ({', '.join(labels)})")
    i = labels.index(spec['first']) if spec.get('first') else 0
    j = labels.index(spec['last']) if spec.get('last') else len(journal) - 1
    if j < i:
        raise ValueError(f"the last mark ({spec['last']}) comes before the first ({spec['first']})")
    kept = labels[i:j + 1]
    twice = sorted({label for label in kept if kept.count(label) > 1})
    if twice:
        # Instants and sounds are kept by name: two of one would pass for one.
        raise ValueError(f"two marks named {', '.join(repr(label) for label in twice)} in the video's part of the recording")
    start = max(0.0, journal[i]['t'] - spec['lead'])
    return start, journal[j]['t'] + spec['tail'] - start, journal[i:j + 1]


def caption(c, lang):
    """A caption's sticker and its centre. Its text is as large as its place
    allows inside the safe box (a caption off the frame's centre has less
    room), or of the `size` it asks for (a small label); a sticker above or
    below the box: ValueError, never a caption under a platform's buttons."""
    x, y = c.get('x', draw.W // 2), c['y']
    image = draw.sticker(c['text'][lang], 2 * min(x - draw.SAFE[0], draw.SAFE[2] - x), c.get('size'))
    top = y - image.height // 2
    if top < draw.SAFE[1] or top + image.height > draw.SAFE[3]:
        raise ValueError(f"outside the safe box ({draw.SAFE[1]}-{draw.SAFE[3]}) at y {y}: {c['text'][lang]!r}")
    return image, x, y


def standalone(text):
    """A caption's words on the cover. In the video a hook may stop on a comma
    that the next caption goes on from (« Your 2027 tracker, » then « ready
    in 10 seconds. »); the cover is a still on a profile's grid, where that
    comma reads as a sentence cut short: it loses it there, and only there."""
    return text[:-1] if text.endswith(',') else text


def stickers(spec, lang, cover=False):
    """Each caption of `spec` as (sticker, x, y). `cover`: as the cover shows
    them — a last comma dropped (`standalone`), at the size the caption has in
    the video: the cover is the first frame less a comma, not a caption laid
    out again (a shorter text would fit a larger size, and a larger sticker)."""
    out = []
    for c in spec['captions']:
        image, x, y = caption(c, lang)
        text = standalone(c['text'][lang])
        if cover and text != c['text'][lang]:
            image, x, y = caption(dict(c, text={lang: text}, size=image.info['px']), lang)
        out.append((image, x, y))
    return out


def anchor(a, marks, length):
    """An anchor of specs.py as seconds into the app's part of the video."""
    if a[0] == 'start':
        return a[1]
    if a[0] == 'end':
        return length + a[1]
    if a[1] not in marks:
        raise ValueError(f"no mark {a[1]!r} in the video's part of the recording ({', '.join(marks)})")
    return marks[a[1]] + a[2]


def opacity(t, start, end, length, fade=FADE):
    """A caption's opacity at `t`: faded in and out — but whole from the
    very first frame (the cover), and whole to the last one of the app's
    part (`length` seconds) when it stays until then: the end card's
    dissolve takes it away with the screen, not before it."""
    if t < start or t >= end:
        return 0.0
    rise = 1.0 if start <= 0 else min(1.0, (t - start) / fade)
    fall = 1.0 if end >= length else (end - t) / fade
    return max(0.0, min(rise, fall))


def watched(journal, spec):
    """The marks that carry a sound, each with the place where its gesture
    shows. That place is the gesture's own unless the video's `watch` names
    another: an arrow keeps its look while the page it turns changes, so the
    tap is looked for on the page. A name in `watch` that the recording does
    not hold is refused."""
    watch = spec.get('watch', {})
    unknown = sorted(set(watch) - {m['label'] for m in journal if m['sound']})
    if unknown:
        raise ValueError(f"watch: no sounded mark named {', '.join(unknown)} in the recording")
    return [dict(m, x=watch[m['label']][0], y=watch[m['label']][1]) if m['label'] in watch else m for m in journal if m['sound']]


GAIN = 10 ** (6.5 / 20)     # every track: the app's files, 6.5 dB up
CEILING = 0.84              # ... and never above -1.5 dBFS
CAPTION_SOUND_AT = 0.06     # a caption's sound, this long after it starts to appear


def caption_sounds(captions, marks, length):
    """The (seconds, cue) of the captions that come with a sound. It is the
    video's own punctuation, not the app's answer to a gesture: one of the
    app's small cues, so the track stays one family and needs no licence."""
    return [(anchor(c['from'], marks, length) + CAPTION_SOUND_AT, c['sound']) for c in captions if c.get('sound')]


def known(cues):
    """Refuses a cue the app has no sound for, by its name."""
    missing = sorted({cue for cue in cues if not os.path.exists(os.path.join(SOUNDS, cue + '.wav'))})
    if missing:
        raise ValueError(f"no sound named {', '.join(missing)} in the app ({SOUNDS})")


def mix(events, length, rate=RATE):
    """The sound track: each (seconds, cue) is the app's own wav laid at its
    instant. The cues keep the balance the app gives them (a choice in the
    legend is softer than a dot), within a video and from one video to the
    next: every track is the app's files raised by GAIN, the level Charles
    validated with the round set (2026-12-15: quiet next to what plays
    around a video, by choice) and kept for the light set, as loud cue for
    cue (2026-12-18). A track that would pass CEILING is brought back under
    it. The light set's creation bubble, which ends every video on its end
    card, alone peaks 1.3 dB over it at that gain: every video sits 1.3 dB
    lower, all alike; a slideshow, which does not play it, is not lowered.
    Float samples, `length` seconds."""
    out = np.zeros(int(round(length * rate)) + 1, dtype=np.float64)
    cache = {}
    for at, cue in events:
        if at < 0:
            raise ValueError(f'{cue} at {at:.3f} s: before the video starts (a longer lead)')
        if cue not in cache:
            with wave.open(os.path.join(SOUNDS, cue + '.wav')) as f:
                if (f.getframerate(), f.getnchannels(), f.getsampwidth()) != (rate, 1, 2):
                    raise ValueError(f'{cue}.wav: expected {rate} Hz mono 16-bit')
                cache[cue] = np.frombuffer(f.readframes(f.getnframes()), dtype='<i2').astype(np.float64) / 32768
        i = int(round(at * rate))
        clip = cache[cue][:max(0, len(out) - i)]
        out[i:i + len(clip)] += clip
    peak = np.abs(out).max() * GAIN
    return out * GAIN * min(1.0, CEILING / peak) if peak > 0 else out


def encode(frames, sound, path, fps=FPS, rate=RATE):
    """Writes the master file: `frames` (1080x1920 RGB images) and `sound`
    (float samples at `rate`) as H.264 High / AAC-LC, BT.709, constant rate,
    the index first. The frames go straight to the encoder as they come —
    none is kept — and `sound` may be a function, called once the last one
    is in: a video reads its gestures' instants on the way."""
    with tempfile.TemporaryDirectory() as tmp:
        silent = os.path.join(tmp, 'video.mp4')
        proc = subprocess.Popen(
            ['ffmpeg', '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{draw.W}x{draw.H}', '-r', str(fps), '-i', '-',
             '-vf', 'scale=out_color_matrix=bt709:out_range=tv,format=yuv420p,setparams=colorspace=bt709:color_primaries=bt709:color_trc=bt709:range=tv',
             '-c:v', 'libx264', '-profile:v', 'high', '-preset', 'slow', '-crf', '15', '-g', str(fps),
             '-x264-params', 'colorprim=bt709:transfer=bt709:colormatrix=bt709', '-r', str(fps), silent],
            stdin=subprocess.PIPE)
        count = 0
        try:
            for image in frames:
                proc.stdin.write(image.tobytes())
                count += 1
            proc.stdin.close()
        except BaseException:
            proc.kill()
            proc.stdin.close()
            proc.wait()
            raise
        if proc.wait():
            raise RuntimeError('ffmpeg failed on the picture')
        samples = sound() if callable(sound) else sound
        wav = os.path.join(tmp, 'sound.wav')
        # Both channels written here: ffmpeg's own mono-to-stereo lowers the level by 3 dB.
        with wave.open(wav, 'wb') as f:
            f.setnchannels(2)
            f.setsampwidth(2)
            f.setframerate(rate)
            f.writeframes(np.repeat((np.clip(samples, -1, 1) * 32767).astype('<i2'), 2).tobytes())
        subprocess.run(
            ['ffmpeg', '-v', 'error', '-y', '-i', silent, '-i', wav, '-map', '0:v', '-map', '1:a', '-c:v', 'copy',
             '-c:a', 'aac', '-b:a', '192k', '-ar', '48000', '-ac', '2', '-t', f'{count / fps:.6f}',
             '-map_metadata', '-1', '-fflags', '+bitexact', '-movflags', '+faststart', path], check=True)
    return count


def render(spec, lang, out_path, raw_dir=RAW):
    """Renders `spec` in `lang` to `out_path` (.mp4) and its cover (.jpg)."""
    raw = os.path.join(raw_dir, f"{lang}-{spec['source']}")
    if not (os.path.exists(raw + '.mov') and os.path.exists(raw + '.json')):
        # A language is its own recording: the app's words are on the screen.
        raise SystemExit(f"no recording {raw}.mov with its journal: capture it first (marketing/shots/run-clips.zsh <simulator> {lang} <dir> {spec['source']})")
    with open(raw + '.json') as f:
        journal = json.load(f)['marks']
    # The app's part: what is read from the recording, then its last picture
    # held still (`hold`: the recording itself goes on to something else).
    # `speed`: one frame read in so many (a time-lapse).
    start, moving, journal = cut(journal, spec)
    speed = spec.get('speed', 1)
    length = moving / speed + spec.get('hold', 0)
    first_frame, n_read, n_app, n_end = int(round(start * FPS)), int(round(moving / speed * FPS)), int(round(length * FPS)), int(round(spec['end_card'] * FPS))
    noted = instants(journal, start, speed)
    cam = camera(spec['frame'], noted, length, source.probe(raw + '.mov'))
    box = reach(cam, n_app)
    times = [(anchor(c['from'], noted, length), anchor(c['to'], noted, length)) for c in spec['captions']]
    captions = [(image, a, b, x, y) for (image, x, y), (a, b) in zip(stickers(spec, lang), times)]
    # The cover is the first frame with its captions as a still shows them.
    covers = [(image, a, b, x, y) for (image, x, y), (a, b) in zip(stickers(spec, lang, cover=True), times)]
    # Only a mark with a sound is looked for on the screen: the others are
    # instants for the captions and the frame (a hold, the start of a typing).
    sounded = watched(journal, spec)
    known([m['sound'] for m in sounded] + [c['sound'] for c in spec['captions'] if c.get('sound')] + ['tracker_create'])
    tracks = {m['label']: [] for m in sounded}
    state = {}

    def under(picture, stickers, t):
        """`picture` with the captions that show at `t` laid over it."""
        out = picture
        for image, a, b, x, y in stickers:
            o = opacity(t, a, b, length)
            if o > 0:
                out = out.convert('RGBA') if out.mode != 'RGBA' else out.copy()
                layer = image if o >= 1 else Image.merge('RGBA', (*image.split()[:3], image.getchannel('A').point(lambda v: int(v * o))))
                out.alpha_composite(layer, (x - image.width // 2, y - image.height // 2))
        return out.convert('RGB')

    def pictures():
        same = tile = canvas = picture = drawn = None

        def shot(k):
            nonlocal picture, drawn
            win = cam(k / FPS)
            if drawn != win:
                picture, drawn = view(canvas, box, win), win
            out = under(picture, captions, k / FPS)
            if k == 0:
                state['cover'] = under(picture, covers, 0.0)
            state['last'] = out
            return out

        read = 0
        for i, frame in enumerate(source.frames(raw + '.mov')):
            if i < first_frame or (i - first_frame) % speed:
                continue
            k = (i - first_frame) // speed
            if k >= n_read:
                break
            read += 1
            for m in sounded:
                tracks[m['label']].append(source.patch(frame, m['x'], m['y']))
            if same is None or not np.array_equal(same, frame):
                same = frame.copy()
                if tile is None:
                    state['first_tile'] = paper_tile(frame).copy()
                    # The end card's paper: the one that goes on around
                    # the screen at the videos' usual scale, so the screen
                    # dissolves into its own paper; the card's own when the
                    # video ends closer or wider (its dots keep one size
                    # from a video to the next).
                    last = cam((n_app - 1) / FPS)
                    state['paper'] = view(Image.fromarray(paper_around(frame, box)), box, last) if abs(draw.W / last[2] - USUAL) < 0.001 else None
                # The paper beside the screen follows the screen's own: a
                # dialog's barrier dims it with the rest. The recording's
                # grain (a level or two) is not a change.
                now = paper_tile(frame)
                if tile is None or (np.abs(now.astype(int) - tile).mean() > VEIL and is_paper(now, state['first_tile'])):
                    tile, state['ground'] = now.astype(int), paper_around(frame, box)
                canvas, drawn = Image.fromarray(laid(frame, state['ground'], box)), None
            yield shot(k)
        if read < n_read:
            raise ValueError(f"the recording ends before {spec['tail']} s after the video's last gesture")
        for k in range(n_read, n_app):
            yield shot(k)
        # The end card: the app's part dissolves into its paper, the title comes.
        for k in range(n_end):
            t = k / FPS
            card = draw.end_card(t, state['paper'])
            yield Image.blend(state['last'], card, min(1.0, t / draw.END_FADE)) if t < draw.END_FADE else card

    events = []

    def track():
        """The sound, once the picture is through: where each gesture showed."""
        shown = {m['label']: source.change_time(tracks[m['label']], noted[m['label']], m['label']) for m in sounded}
        # A dot's sound is laid where the screen answers its gesture: at its
        # place the colour appears (in the day's editor, the editor closes
        # on it). A choice in the legend sounds when the finger lifts, as a
        # dot does: the dots' own delay after their note is used for it.
        dots = [shown[m['label']] - noted[m['label']] for m in sounded if m['sound'] == 'dot_fill']
        delay = float(np.median(dots)) if dots else 0.0
        for m in sounded:
            events.append((shown[m['label']] if m['sound'] == 'dot_fill' or not dots else noted[m['label']] + delay, m['sound']))
        events.extend(caption_sounds(spec['captions'], noted, length))
        events.append((length + draw.END_SOUND_AT, 'tracker_create'))
        return mix(events, length + spec['end_card'])

    encode(pictures(), track, out_path)
    state['cover'].save(os.path.splitext(out_path)[0] + '.jpg', quality=92)
    return {'seconds': (n_app + n_end) / FPS, 'sounds': sorted((round(t, 3), c) for t, c in events)}


def main():
    p = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    p.add_argument('video', choices=sorted(VIDEOS))
    p.add_argument('--lang', default='en', choices=LANGS)
    p.add_argument('--out', required=True)
    p.add_argument('--raw', default=RAW)
    a = p.parse_args()
    os.makedirs(a.out, exist_ok=True)
    path = os.path.join(a.out, f'{a.video}-{a.lang}.mp4')
    done = render(VIDEOS[a.video], a.lang, path, a.raw)
    print(path, f"{done['seconds']:.2f} s")
    for t, cue in done['sounds']:
        print(f'  {t:6.3f}  {cue}')


if __name__ == '__main__':
    sys.exit(main())
