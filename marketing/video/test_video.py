"""python3 -m unittest marketing.video.test_video   (from the repository's root)"""
import csv
from datetime import date
import json
import os
import re
import subprocess
import tempfile
import unittest
import wave
from unittest import mock

import numpy as np
from PIL import Image

from . import check, draw, lot, publish, render, slides, source, specs


def colour(hexa):
    return tuple(int(hexa[i:i + 2], 16) for i in (1, 3, 5))


class ChangeTime(unittest.TestCase):
    def test_the_first_frame_that_differs(self):
        track = [[230, 226, 210]] * 30 + [[116, 192, 252]] * 30
        self.assertEqual(source.change_time(track, 0.45), 0.5)

    def test_a_gesture_noted_a_little_late_is_still_found(self):
        # The journal's clock and the recording's are not the same one.
        track = [[230, 226, 210]] * 30 + [[116, 192, 252]] * 30
        self.assertEqual(source.change_time(track, 0.55), 0.5)

    def test_a_tap_that_changed_nothing_is_an_error_with_its_label(self):
        with self.assertRaisesRegex(ValueError, 'day-3'):
            source.change_time([[230, 226, 210]] * 120, 0.5, 'day-3')

    def test_a_gesture_after_the_end_is_an_error(self):
        with self.assertRaisesRegex(ValueError, 'after the end'):
            source.change_time([[0, 0, 0]] * 10, 5.0)


class Text(unittest.TestCase):
    def test_the_pixel_font_only_at_multiples_of_8(self):
        with self.assertRaisesRegex(ValueError, '60 px'):
            draw.text_image('One dot a day.', 60, '#000000')
        self.assertGreater(draw.text_image('One dot a day.', 64, '#000000').width, 0)

    def test_the_largest_size_that_fits(self):
        self.assertEqual(draw.fit_text('One dot a day.').height, draw.text_image('One dot a day.', 64, '#000000').height)
        long = draw.fit_text('Your year in colors.')
        self.assertLessEqual(long.width, draw.TEXT_WIDTH)
        self.assertLess(long.height, draw.text_image('H', 64, '#000000').height)

    def test_an_accent_over_the_first_line_and_a_tail_under_the_last_are_kept(self):
        plain, accent, tail = (draw.text_image(t, 64, '#000000') for t in ('ETE', 'ÉTÉ', 'ETE,'))
        self.assertEqual((plain.info['rise'], plain.info['drop']), (0, 0))
        self.assertEqual(accent.info['rise'], 24)                               # three of the font's eight units
        self.assertEqual(accent.height, plain.height + 24)
        self.assertIsNotNone(accent.crop((0, 0, accent.width, 16)).getbbox(), 'the accent has no ink')
        self.assertGreater(tail.info['drop'], 0)
        self.assertEqual(tail.height, plain.height + tail.info['drop'])
        self.assertIsNotNone(tail.crop((0, plain.height, tail.width, tail.height)).getbbox(), 'the comma has no tail')

    def test_lines_stand_one_unit_further_apart_when_an_accent_comes_between_them(self):
        tight, apart = draw.text_image('UNE\nANNEE', 64, '#000000'), draw.text_image('UNE\nANNÉE', 64, '#000000')
        self.assertEqual(apart.height, tight.height + 8)
        self.assertEqual(apart.info['rise'], 0)

    def test_lines_start_together_when_asked_from_the_left(self):
        centred, left = draw.text_image('A\nLONGER LINE', 64, '#000000'), draw.text_image('A\nLONGER LINE', 64, '#000000', align='left')
        def starts(image):      # where the ink of each line starts
            return [image.crop((0, top, image.width, top + 40)).getbbox()[0] for top in (0, 64)]
        self.assertEqual(starts(left)[0], starts(left)[1])
        self.assertGreater(starts(centred)[0], starts(centred)[1] + 100)

    def test_a_sticker_keeps_clear_room_over_an_accent_and_under_a_tail(self):
        def ink_rows(image):
            cream = (np.asarray(image.convert('RGB')).astype(int) - np.array(colour(draw.CARD))).__abs__().sum(axis=2) < 30
            rows = np.flatnonzero(cream.any(axis=1))
            return rows[0], image.height - 1 - rows[-1]
        plain, accent, tail = draw.sticker('ETE'), draw.sticker('ÉTÉ'), draw.sticker('FAÇON')
        self.assertEqual(ink_rows(plain), (26, 26))
        self.assertEqual(ink_rows(accent), (13, 26))                            # half the padding stays clear over the accent
        self.assertEqual(accent.height, plain.height + 11)
        self.assertEqual(ink_rows(tail), (26, 13))                              # and under the cedilla

    def test_a_line_no_size_fits_is_refused_not_cut(self):
        with self.assertRaisesRegex(ValueError, 'too wide'):
            draw.fit_text('The year-in-pixels page of your bullet journal, without the markers.')

    def test_every_caption_of_every_video_has_its_ink_inside_the_safe_box(self):
        for name, spec in specs.VIDEOS.items():
            for c in spec['captions']:
                for lang, text in c['text'].items():
                    image, x, y = render.caption(c, lang)
                    ink = image.width - 2 * image.info['pad']
                    self.assertGreaterEqual(x - ink / 2, draw.SAFE[0], (name, lang, text))
                    self.assertLessEqual(x + ink / 2, draw.SAFE[2], (name, lang, text))
                    self.assertGreaterEqual(y - image.height // 2, draw.SAFE[1], (name, lang, text))
                    self.assertLessEqual(y - image.height // 2 + image.height, draw.SAFE[3], (name, lang, text))

    def test_a_caption_off_centre_takes_a_smaller_size_rather_than_leave_the_box(self):
        text = {'fr': 'Votre année\nen couleurs.'}
        centred, _, _ = render.caption({'text': text, 'y': 900}, 'fr')
        aside, x, _ = render.caption({'text': text, 'x': 600, 'y': 900}, 'fr')
        self.assertLess(aside.width, centred.width)
        self.assertLessEqual(x + (aside.width - 2 * aside.info['pad']) / 2, draw.SAFE[2])

    def test_a_label_takes_the_size_it_asks_for_or_is_refused(self):
        label, _, _ = render.caption({'text': {'en': 'time-lapse'}, 'x': 200, 'y': 400, 'size': 24}, 'en')
        fitted, _, _ = render.caption({'text': {'en': 'time-lapse'}, 'y': 400}, 'en')
        self.assertLess(label.height, fitted.height / 2)
        self.assertLess(label.info['pad'], fitted.info['pad'])
        with self.assertRaisesRegex(ValueError, 'multiples of 8'):
            render.caption({'text': {'en': 'time-lapse'}, 'y': 400, 'size': 20}, 'en')
        with self.assertRaisesRegex(ValueError, 'too wide'):
            render.caption({'text': {'en': 'a label much too long for its corner'}, 'x': 120, 'y': 400, 'size': 24}, 'en')

    def test_a_caption_above_or_below_the_safe_box_is_refused(self):
        for y in (280, 1120):
            with self.assertRaisesRegex(ValueError, 'outside the safe box'):
                render.caption({'text': {'en': 'One dot a day.'}, 'y': y}, 'en')


class EndCard(unittest.TestCase):
    def filled(self, t):
        card = draw.end_card(t)
        moods = [colour(draw.PALETTES['MOOD'][m]) for m in draw.END_MOODS]
        return [card.getpixel(c) == m for c, m in zip(draw.end_dot_centres(), moods)]

    def test_no_dot_is_filled_when_it_starts(self):
        self.assertEqual(self.filled(0.0), [False] * 7)

    def test_the_dots_fill_in_order_the_last_one_last(self):
        self.assertEqual(self.filled(draw.END_DOTS_AT + 3 * draw.END_DOT_EVERY + 0.02), [True] * 4 + [False] * 3)
        self.assertEqual(self.filled(draw.END_DOTS_AT + 6 * draw.END_DOT_EVERY + draw.END_DOT_POP), [True] * 7)

    def test_the_last_dot_is_ringed_as_today_is_in_the_app(self):
        # Pale yellow on the paper would be lost without it.
        x, y = draw.end_dot_centres()[6]
        for t in (draw.END_FADE, 2.0):   # there as soon as the title is, before its dot fills
            seen = draw.end_card(t).getpixel((x + draw.END_RING, y))
            self.assertLessEqual(max(abs(a - b) for a, b in zip(seen, colour(draw.ACCENT))), 3, (t, seen))

    def test_everything_sits_in_the_safe_box(self):
        blank, card = np.asarray(draw.paper()).astype(int), np.asarray(draw.end_card(2.0)).astype(int)
        ys, xs = np.where(np.abs(card - blank).sum(axis=2) > 30)
        self.assertGreaterEqual(xs.min(), draw.SAFE[0])
        self.assertLessEqual(xs.max(), draw.SAFE[2])
        self.assertGreaterEqual(ys.min(), draw.SAFE[1])
        self.assertLessEqual(ys.max(), draw.SAFE[3])


class Framing(unittest.TestCase):
    def test_another_screen_is_refused_with_both_sizes(self):
        with self.assertRaisesRegex(ValueError, '100x100.*1206x2622'):
            render.window((100, 100), {'top': 170, 'scale': 0.75})

    def test_the_window_is_centred_and_may_pass_the_sides(self):
        self.assertEqual(render.window(source.SIZE, {'top': 170, 'scale': 0.75}), (-117, 170, 1440, 2560))

    def test_the_paper_goes_on_around_the_screen_without_a_seam(self):
        # A screen of paper alone: dots every 48 px. Framed wider and lower
        # than the screen, the paper drawn around it is the same paper.
        h, w = 400, 1206
        screen = np.full((h, w, 3), 244, np.uint8)
        ys, xs = np.mgrid[0:h, 0:w]
        screen[((ys - 14) % 48 < 6) & ((xs - 26) % 48 < 6)] = 185
        win = (-117, 100, 1440, 480)
        ground = render.paper_around(screen, win)
        whole = np.full((480, 1440, 3), 244, np.uint8)
        ys, xs = np.mgrid[100:580, -117:1323]
        whole[((ys - 14) % 48 < 6) & ((xs - 26) % 48 < 6)] = 185
        self.assertTrue(np.array_equal(ground, whole))

    def test_a_band_across_the_screen_goes_on_to_the_frames_sides(self):
        # The list's header: another colour from edge to edge of the screen.
        # Beside it the frame takes its colour, not paper; beside paper, paper.
        h, w = 400, 1206
        screen = np.full((h, w, 3), 244, np.uint8)
        screen[100:160] = (246, 242, 228)
        win = (-117, 0, 1440, 400)
        ground = render.paper_around(screen, win)
        out = np.asarray(render.view(Image.fromarray(render.laid(screen, ground, win)), win, win).resize((1440, 400), Image.NEAREST))
        for x in (5, 1435):
            self.assertEqual(tuple(out[130, x]), (246, 242, 228), x)
            self.assertEqual(tuple(out[300, x]), (244, 244, 244), x)

    def test_what_passes_one_side_of_the_screen_is_no_band(self):
        # A page sliding in, a card crossing the edge: colour at one edge
        # only, or another colour at each. The frame's sides stay paper.
        h, w = 400, 1206
        screen = np.full((h, w, 3), 244, np.uint8)
        screen[100:160, :300] = (120, 180, 240)                 # at the left edge alone
        screen[200:260, :300] = (120, 180, 240)                 # one colour at the left,
        screen[200:260, 900:] = (250, 210, 60)                  # another at the right
        win = (-117, 0, 1440, 400)
        ground = render.paper_around(screen, win)
        out = np.asarray(render.view(Image.fromarray(render.laid(screen, ground, win)), win, win).resize((1440, 400), Image.NEAREST))
        for y in (130, 230):
            for x in (5, 1435):
                self.assertEqual(tuple(out[y, x]), (244, 244, 244), (x, y))
            self.assertEqual(tuple(out[y, 117 + 5]), (120, 180, 240))   # the screen itself is untouched

    def test_a_frame_off_the_screens_centre_and_none_above_its_top(self):
        self.assertEqual(render.window(source.SIZE, {'top': 400, 'scale': 1.5, 'x': 800}), (440, 400, 720, 1280))
        with self.assertRaisesRegex(ValueError, "above the screen's top"):
            render.window(source.SIZE, {'top': -10, 'scale': 0.75})

    def test_a_still_camera_is_its_window_at_every_instant(self):
        cam = render.camera({'top': 170, 'scale': 0.75}, {}, 10.0)
        self.assertEqual(cam(0.0), (-117, 170, 1440, 2560))
        self.assertEqual(cam(9.9), cam(0.0))
        self.assertEqual(render.reach(cam, 600), (-117, 170, 1440, 2560))

    def test_a_moving_camera_rests_on_its_entries_and_eases_between(self):
        move = [{'at': ('start', 1.0), 'top': 200, 'scale': 1.0}, {'at': ('mark', 'tap', 0.5), 'top': 600, 'scale': 2.0, 'x': 400}]
        cam = render.camera(move, {'tap': 2.5}, 10.0)
        self.assertEqual(cam(0.0), (603 - 540, 200, 1080, 1920))          # before the first entry
        self.assertEqual(cam(1.0), cam(0.0))
        self.assertEqual(cam(3.0), (400 - 270, 600, 540, 960))            # on the last one, and after it
        self.assertEqual(cam(8.0), cam(3.0))
        x0, y0, w, h = cam(2.0)                                           # half-way: the zoom is even in ratio
        self.assertAlmostEqual(w, 1080 / 2 ** 0.5)
        self.assertAlmostEqual(y0, 400)
        self.assertLess(cam(1.25)[1] - 200, 100)                          # eased: slow to leave
        box = render.reach(cam, 600)
        self.assertEqual((box[0], box[1]), (63, 200))
        self.assertEqual((box[0] + box[2], box[1] + box[3]), (1143, 2120))

    def test_a_moving_window_shows_its_part_of_the_canvas(self):
        canvas = Image.new('RGB', (200, 400), (10, 20, 30))
        canvas.paste((200, 100, 50), (100, 200, 200, 400))
        seen = render.view(canvas, (50, 50, 200, 400), (150, 250, 100, 200))
        self.assertEqual(seen.size, (draw.W, draw.H))
        self.assertEqual(seen.getpixel((draw.W // 2, draw.H // 2)), (200, 100, 50))

    def test_a_cut_is_the_whole_recording_unless_marks_are_named(self):
        journal = [{'label': l, 't': t} for l, t in (('a', 2.0), ('b', 4.0), ('c', 9.0), ('d', 12.0))]
        self.assertEqual(render.cut(journal, {'lead': 0.5, 'tail': 1.0}), (1.5, 11.5, journal))
        self.assertEqual(render.cut(journal, {'lead': 0.5, 'tail': 1.0, 'first': 'b', 'last': 'c'}), (3.5, 6.5, journal[1:3]))
        self.assertEqual(render.cut(journal, {'lead': 5.0, 'tail': 1.0, 'last': 'a'})[0], 0.0)   # never before the recording
        with self.assertRaisesRegex(ValueError, "no mark 'z'.*a, b, c, d"):
            render.cut(journal, {'lead': 0.5, 'tail': 1.0, 'first': 'z'})
        with self.assertRaisesRegex(ValueError, 'comes before'):
            render.cut(journal, {'lead': 0.5, 'tail': 1.0, 'first': 'c', 'last': 'a'})

    def test_a_recording_played_faster_brings_its_marks_closer(self):
        marks = [{'label': 'a', 't': 3.0}, {'label': 'b', 't': 9.0}]
        self.assertEqual(render.instants(marks, 1.0), {'a': 2.0, 'b': 8.0})
        self.assertEqual(render.instants(marks, 1.0, 4), {'a': 0.5, 'b': 2.0})

    def test_paper_under_a_veil_is_still_paper_a_flat_colour_or_a_content_is_not(self):
        tile = np.full((48, 48, 3), (244, 238, 207), np.uint8)
        tile[20:28, 20:28] = (185, 189, 217)
        self.assertTrue(render.is_paper(tile, tile))
        self.assertTrue(render.is_paper((tile * 0.55).astype(np.uint8), tile))                 # a dialog's barrier
        self.assertFalse(render.is_paper(np.full((48, 48, 3), 120, np.uint8), tile))
        other = tile.copy()
        other[:, 24:] = (90, 90, 128)                                                          # a card's edge over it
        self.assertFalse(render.is_paper(other, tile))

    def test_a_caption_is_whole_on_the_first_frame_and_fades_elsewhere(self):
        self.assertEqual(render.opacity(0.0, 0, 3, 9), 1.0)
        self.assertEqual(render.opacity(3.0, 0, 3, 9), 0.0)
        self.assertAlmostEqual(render.opacity(2.925, 0, 3, 9), 0.5)
        self.assertAlmostEqual(render.opacity(5.075, 5, 8, 9), 0.5)

    def test_on_the_cover_a_caption_loses_the_comma_the_video_goes_on_from(self):
        # Charles, 2026-12-22: three covers read as cut sentences (« Your 2027
        # tracker, »): in the video the next caption finishes them, a cover
        # stands alone on a profile's grid.
        self.assertEqual(render.standalone('Your 2027\ntracker,'), 'Your 2027\ntracker')
        self.assertEqual(render.standalone('Votre tracker\n2027,'), 'Votre tracker\n2027')
        self.assertEqual(render.standalone('2026,\nin pixels.'), '2026,\nin pixels.')    # a comma inside stays
        self.assertEqual(render.standalone('One dot a day.'), 'One dot a day.')

    def test_on_the_cover_a_caption_keeps_the_size_it_has_in_the_video(self):
        # Without its comma « Toute une année » fits one size larger, and a
        # larger sticker left the safe box: the cover is the video's frame
        # less a comma, not a caption laid out again.
        for name, spec in specs.VIDEOS.items():
            for lang in specs.LANGS:
                for (video, *_), (cover, *_) in zip(render.stickers(spec, lang), render.stickers(spec, lang, cover=True)):
                    self.assertEqual(cover.info['px'], video.info['px'], (name, lang))
        self.assertGreater(draw.sticker('Toute une année').info['px'], draw.sticker('Toute une année,').info['px'])

    def test_no_cover_of_the_lot_ends_on_a_comma(self):
        for name, spec in specs.VIDEOS.items():
            for lang in specs.LANGS:
                for c in spec['captions']:
                    if c['from'] == ('start', 0):
                        self.assertFalse(render.standalone(c['text'][lang]).rstrip().endswith(','), (name, lang))

    def test_a_caption_that_stays_to_the_end_does_not_fade_before_the_end_card(self):
        self.assertEqual(render.opacity(8.99, 7, 9, 9), 1.0)


class Sound(unittest.TestCase):
    def test_a_cue_is_laid_at_its_instant(self):
        track = render.mix([(0.5, 'dot_fill')], 1.0)
        loud = np.where(np.abs(track) > 0.01)[0]
        self.assertEqual(len(track), render.RATE + 1)
        self.assertAlmostEqual(loud[0] / render.RATE, 0.5, places=2)
        self.assertLess(loud[-1] / render.RATE, 0.5 + 0.24)

    def test_every_track_raises_the_apps_files_by_one_gain(self):
        # The same for the whole lot: a video of soft cues stays softer than one of strong cues.
        def peak(cue):
            with wave.open(os.path.join(render.SOUNDS, cue + '.wav')) as f:
                return np.abs(np.frombuffer(f.readframes(f.getnframes()), dtype='<i2')).max() / 32768
        dot = np.abs(render.mix([(0.1, 'dot_fill')], 1.0)).max()
        press = np.abs(render.mix([(0.1, 'press')], 1.0)).max()
        self.assertAlmostEqual(dot, peak('dot_fill') * render.GAIN)
        self.assertAlmostEqual(press, peak('press') * render.GAIN)
        self.assertLess(press, 0.7 * dot)

    def test_a_track_never_passes_its_ceiling(self):
        self.assertAlmostEqual(np.abs(render.mix([(0.1, 'tracker_create')] * 12, 1.0)).max(), render.CEILING)

    def test_the_cues_keep_their_balance(self):
        track = np.abs(render.mix([(0.1, 'select'), (0.5, 'dot_fill')], 1.0))
        self.assertLess(track[:int(0.4 * render.RATE)].max(), 0.8 * track[int(0.4 * render.RATE):].max())

    def test_a_caption_with_a_sound_plays_it_as_it_appears_the_others_stay_silent(self):
        captions = [{'text': {'en': 'a'}, 'from': ('start', 0), 'to': ('mark', 'year', 0), 'y': 900},
                    {'text': {'en': 'b'}, 'from': ('mark', 'year', 1.0), 'to': ('end', 0), 'y': 900, 'sound': 'press'}]
        self.assertEqual(render.caption_sounds(captions, {'year': 8.5}, 15.0), [(9.5 + render.CAPTION_SOUND_AT, 'press')])

    def test_every_sound_a_video_names_is_one_of_the_apps(self):
        for name, spec in specs.VIDEOS.items():
            for c in spec['captions']:
                if c.get('sound'):
                    self.assertTrue(os.path.exists(os.path.join(render.SOUNDS, c['sound'] + '.wav')), (name, c['sound']))

    def test_silence_stays_silence(self):
        self.assertEqual(np.abs(render.mix([], 1.0)).max(), 0.0)


class Watch(unittest.TestCase):
    JOURNAL = [{'t': 1.0, 'label': 'next', 'x': 232, 'y': 533, 'sound': 'step_next'},
               {'t': 2.0, 'label': 'still', 'x': 0, 'y': 0, 'sound': ''},
               {'t': 3.0, 'label': 'day', 'x': 425, 'y': 513, 'sound': 'dot_fill'}]

    def test_a_gesture_is_looked_for_at_its_place_unless_the_video_names_another(self):
        self.assertEqual([(m['label'], m['x'], m['y']) for m in render.watched(self.JOURNAL, {})],
                         [('next', 232, 533), ('day', 425, 513)])
        self.assertEqual([(m['label'], m['x'], m['y']) for m in render.watched(self.JOURNAL, {'watch': {'next': (425, 513)}})],
                         [('next', 425, 513), ('day', 425, 513)])
        self.assertEqual(self.JOURNAL[0]['x'], 232)        # the journal itself is left as it is

    def test_a_watched_name_the_recording_does_not_hold_is_refused(self):
        for name in ('nxet', 'still'):                     # a typo; a mark without a sound is never looked for
            with self.assertRaisesRegex(ValueError, f'watch: no sounded mark named {name}'):
                render.watched(self.JOURNAL, {'watch': {name: (1, 1)}})

    def test_a_video_watches_a_few_places_all_on_the_screen(self):
        for name, spec in specs.VIDEOS.items():
            self.assertLessEqual(len(spec.get('watch', {})), 3, name)
            for place in spec.get('watch', {}).values():
                self.assertTrue(0 <= place[0] < source.SIZE[0] and 0 <= place[1] < source.SIZE[1], name)


SCENES = os.path.join(render.ROOT, 'flutter_app', 'integration_test', 'promo_clips_app_test.dart')


def scenes():
    """What the capture scenes note, read in their source: for each
    recording's name, the marks' names as patterns (a number the scene counts
    is any number) and the sounds it names."""
    with open(SCENES, encoding='utf-8') as f:
        text = f.read()
    found = {}
    for body in re.split(r'\n(?=Future<void> _\w+\()', text)[1:]:
        function = re.match(r'Future<void> (_\w+)\(', body).group(1)
        names = re.findall(r"recStart\('([^']+)'\)", body)
        if 'recStart(name)' in body:                       # a scene two recordings share: named where it is called
            names += re.findall(function + r"\(tester, account, '([^']+)'", text)
        marks = re.findall(r"\btouch\(tester, .*, '([^']*)', '([^']*)'\);", body) + [(m, '') for m in re.findall(r"\binstant\('([^']+)'\)", body)]
        for name in names:
            found[name] = {'marks': [re.sub(r'\\\$(\\\{[^}]*\\\}|\w+)', r'\\d+', re.escape(label)) for label, _ in marks],
                           'sounds': {sound for _, sound in marks if sound}}
    return found


def named(spec):
    """The marks a video names: its anchors', its first and last, those it
    watches at another place."""
    def anchors(value):
        if isinstance(value, tuple) and value[:1] == ('mark',):
            yield value[1]
        elif isinstance(value, dict):
            for inner in value.values():
                yield from anchors(inner)
        elif isinstance(value, (list, tuple)):
            for inner in value:
                yield from anchors(inner)
    return set(anchors(spec)) | {spec[k] for k in ('first', 'last') if k in spec} | set(spec.get('watch', {}))


class Scenes(unittest.TestCase):
    """A video and its scene are written apart, in two languages: a mark
    renamed in one is found here, before a capture."""

    def test_every_recording_a_video_reads_is_one_a_scene_makes(self):
        made = scenes()
        self.assertGreaterEqual(len(made), 10)
        for name, spec in specs.VIDEOS.items():
            self.assertIn(spec['source'], made, name)

    def test_every_mark_a_video_names_is_one_its_scene_notes(self):
        made = scenes()
        for name, spec in specs.VIDEOS.items():
            patterns = made[spec['source']]['marks']
            self.assertTrue(named(spec), name)
            for label in named(spec):
                self.assertTrue(any(re.fullmatch(pattern, label) for pattern in patterns),
                                f"{name}: no mark « {label} » in the scene {spec['source']}")

    def test_a_mark_of_another_scene_or_a_typo_is_not_found(self):
        patterns = scenes()['week-year-home']['marks']
        for label, there in (('day-6', True), ('legend-0', True), ('year', True), ('back', True),
                             ('day-', False), ('day-x', False), ('yaer', False), ('back-0', False), ('still-0', False)):
            self.assertEqual(any(re.fullmatch(pattern, label) for pattern in patterns), there, label)

    def test_every_sound_a_scene_names_is_one_of_the_apps(self):
        for name, scene in scenes().items():
            self.assertTrue(scene['sounds'], name)
            render.known(scene['sounds'])


def a_post(**changes):
    post = {'date': '2026-12-22', 'piece': 'v1', 'name': 'one-dot-a-day', 'kind': 'video',
            'words': {'en': {'line': 'One dot a day.', 'more': 'A year in pixels.', 'title': 'One dot a day', 'tags': ['yearinpixels', 'moodtracker']},
                      'fr': {'line': 'Un point par jour.', 'more': 'Une année en pixels.', 'title': 'Un point par jour', 'tags': ['yearinpixels']}}}
    post.update(changes)
    return post


class Publication(unittest.TestCase):
    def test_english_has_a_text_per_network_another_language_its_pinterest_alone(self):
        en = publish.texts(a_post(), 'en')
        self.assertEqual(sorted(en), ['instagram.txt', 'pinterest.txt', 'tiktok.txt', 'youtube.txt'])
        self.assertIn('#yearinpixels #moodtracker', en['tiktok.txt'])
        self.assertIn('utm_source=youtube&utm_medium=social&utm_campaign=videos-en', en['youtube.txt'])
        self.assertIn('BOARD\nYear in Pixels', en['pinterest.txt'])
        fr = publish.texts(a_post(), 'fr')
        self.assertEqual(list(fr), ['pinterest-fr.txt'])
        self.assertIn('utm_source=pinterest&utm_medium=social&utm_campaign=videos-fr', fr['pinterest-fr.txt'])

    def test_a_link_goes_to_the_landing_page_at_its_own_address(self):
        # The landing page's address since 2026-12-22 (backend/src/lib/siteHosts.ts).
        self.assertEqual(publish.link('pinterest', 'fr'),
                         'https://diandiantracker.com/?utm_source=pinterest&utm_medium=social&utm_campaign=videos-fr')

    def test_the_tiktok_caption_names_the_app_and_carries_no_address(self):
        # Charles, 2026-12-22, posting V1: « on peut pas mettre le lien store
        # dans la description ? » An address in a TikTok caption is not a link:
        # the caption says the app's name, which is what one types in a store.
        tiktok = publish.texts(a_post(), 'en')['tiktok.txt']
        self.assertEqual(tiktok, 'One dot a day.\n\nDian Dian is free on iOS and Android.\n\n#yearinpixels #moodtracker\n')
        self.assertNotIn('http', tiktok)

    def test_every_text_says_ios_not_iphone(self):
        # Charles, 2026-12-22, about the bios then the posts: « C'est pas que
        # iphone, ios est plus logique » (the app runs on the iPad too).
        for lang in specs.LANGS:
            for name, text in publish.texts(a_post(), lang).items():
                self.assertNotIn('iPhone', text, (lang, name))
                self.assertIn('iOS et Android' if lang == 'fr' else 'iOS and Android', text, (lang, name))

    def test_a_text_over_its_limit_or_too_many_hashtags_names_the_post(self):
        long = a_post()
        long['words']['en']['title'] = 'x' * 101
        with self.assertRaisesRegex(ValueError, '2026-12-22-v1-one-dot-a-day.*youtube title is 101 characters, 100 at most'):
            publish.texts(long, 'en')
        many = a_post()
        many['words']['en']['tags'] = list('abcdef')
        with self.assertRaisesRegex(ValueError, '6 hashtags, 5 at most'):
            publish.texts(many, 'en')

    def test_a_folder_holds_what_was_made_and_the_words_and_the_index_lists_the_lot(self):
        def make(post, lang, directory):
            open(os.path.join(directory, f"{post['piece']}-{lang}.mp4"), 'w').close()
            return [f"{post['piece']}-{lang}.mp4"]
        lot = [a_post(), a_post(date='2026-12-23', piece='v4', name='one-dot-each', note='after V1')]
        with tempfile.TemporaryDirectory() as out:
            publish.build(lot, out, 'en', make)
            self.assertEqual(sorted(os.listdir(os.path.join(out, '2026-12-22-v1-one-dot-a-day'))),
                             ['instagram.txt', 'pinterest.txt', 'tiktok.txt', 'v1-en.mp4', 'youtube.txt'])
            with open(os.path.join(out, 'index.csv')) as f:
                lines = f.read().splitlines()
            self.assertEqual(lines[0], 'date,piece,kind,folder,note,tiktok,instagram,youtube,pinterest,pinterest_fr')
            self.assertEqual(lines[2], '2026-12-23,v4,video,2026-12-23-v4-one-dot-each,after V1,,,,,')
            # What Charles ticked stays when a part of the lot is built again.
            with open(os.path.join(out, 'index.csv'), 'w') as f:
                f.write('\n'.join([lines[0], lines[1][:-4] + 'x,,,,', lines[2]]) + '\n')      # tiktok ticked
            publish.build(lot[1:], out, 'fr', make, lot)
            with open(os.path.join(out, 'index.csv')) as f:
                again = f.read().splitlines()
            self.assertEqual(len(again), 3)
            self.assertEqual(again[1], '2026-12-22,v1,video,2026-12-22-v1-one-dot-a-day,,x,,,,')
            self.assertIn('pinterest-fr.txt', os.listdir(os.path.join(out, '2026-12-23-v4-one-dot-each')))

    def test_a_post_nothing_was_made_for_is_an_error_not_an_empty_folder(self):
        with tempfile.TemporaryDirectory() as out:
            with self.assertRaisesRegex(ValueError, 'nothing to upload was made'):
                publish.build([a_post()], out, 'en', lambda post, lang, directory: [])
            with self.assertRaisesRegex(ValueError, 'v1-en.mp4 missing'):
                publish.build([a_post()], out, 'en', lambda post, lang, directory: ['v1-en.mp4'])
            self.assertEqual(sorted(os.listdir(out)), ['README.txt', 'index.csv'])

    def test_a_piece_that_fails_leaves_nothing_half_made_and_the_index_is_already_there(self):
        def make(post, lang, directory):
            open(os.path.join(directory, f"{post['piece']}-{lang}.mp4"), 'w').close()
            if post['piece'] == 'v4':
                raise ValueError('not a valid master')          # written, then refused by its check
            return [f"{post['piece']}-{lang}.mp4"]
        lot = [a_post(), a_post(date='2026-12-23', piece='v4', name='one-dot-each')]
        with tempfile.TemporaryDirectory() as out:
            with self.assertRaisesRegex(ValueError, 'not a valid master'):
                publish.build(lot, out, 'en', make)
            self.assertEqual(sorted(os.listdir(out)), ['2026-12-22-v1-one-dot-a-day', 'README.txt', 'index.csv'])

    def test_what_a_piece_no_longer_makes_is_removed_and_another_languages_files_stay(self):
        def slides_of(n):
            def make(post, lang, directory):
                names = [f'd1-{lang}-{i:02d}.jpg' for i in range(1, n + 1)] + [f'instagram/d1-{lang}-01.jpg']
                os.makedirs(os.path.join(directory, 'instagram'))
                for name in names:
                    open(os.path.join(directory, name), 'w').close()
                return names
            return make
        post = a_post(piece='d1', kind='slides', name='five-things')
        with tempfile.TemporaryDirectory() as out:
            publish.build([post], out, 'en', slides_of(3))
            publish.build([post], out, 'fr', slides_of(3))
            publish.build([post], out, 'en', slides_of(2))
            directory = os.path.join(out, '2026-12-22-d1-five-things')
            self.assertEqual(sorted(n for n in os.listdir(directory) if n.endswith('.jpg')),
                             ['d1-en-01.jpg', 'd1-en-02.jpg', 'd1-fr-01.jpg', 'd1-fr-02.jpg', 'd1-fr-03.jpg'])
            self.assertEqual(sorted(os.listdir(os.path.join(directory, 'instagram'))), ['d1-en-01.jpg', 'd1-fr-01.jpg'])

    def index_rows(self, out):
        with open(os.path.join(out, 'index.csv'), newline='', encoding='utf-8') as f:
            return list(csv.DictReader(f))

    def test_a_post_moved_to_another_day_keeps_its_folder_and_its_ticks(self):
        def make(post, lang, directory):
            open(os.path.join(directory, 'v1-en.mp4'), 'w').close()
            return ['v1-en.mp4']
        with tempfile.TemporaryDirectory() as out:
            publish.build([a_post()], out, 'en', make)
            rows = self.index_rows(out)
            rows[0]['tiktok'] = 'x'
            with open(os.path.join(out, 'index.csv'), 'w', newline='', encoding='utf-8') as f:
                w = csv.DictWriter(f, fieldnames=list(rows[0]), delimiter=';')      # as a spreadsheet may save it
                w.writeheader()
                w.writerows(rows)
            publish.build([a_post(date='2026-12-24')], out, 'en')                   # the words alone
            self.assertEqual(sorted(d for d in os.listdir(out) if d.startswith('2026')), ['2026-12-24-v1-one-dot-a-day'])
            self.assertIn('v1-en.mp4', os.listdir(os.path.join(out, '2026-12-24-v1-one-dot-a-day')))
            again = self.index_rows(out)                                            # written back with commas
            self.assertEqual((again[0]['date'], again[0]['folder'], again[0]['tiktok']), ('2026-12-24', '2026-12-24-v1-one-dot-a-day', 'x'))

    def test_an_index_that_is_not_the_lots_stops_everything_before_a_piece_is_made(self):
        made = []
        with tempfile.TemporaryDirectory() as out:
            with open(os.path.join(out, 'index.csv'), 'w') as f:
                f.write('something else\nentirely\n')
            with self.assertRaisesRegex(ValueError, 'index.csv'):
                publish.build([a_post()], out, 'en', lambda post, lang, directory: made.append(post['piece']))
        self.assertEqual(made, [])

    def test_two_posts_of_one_piece_are_refused(self):
        with tempfile.TemporaryDirectory() as out:
            with self.assertRaisesRegex(ValueError, 'v1 is posted twice'):
                publish.build([a_post(), a_post(date='2026-12-25')], out, 'en')

    def test_a_wrong_text_stops_the_lot_before_anything_is_rendered(self):
        made = []
        bad = a_post(date='2026-12-23', piece='v4', name='x')
        bad['words']['en']['tags'] = list('abcdef')
        with tempfile.TemporaryDirectory() as out:
            with self.assertRaises(ValueError):
                publish.build([a_post(), bad], out, 'en', lambda post, lang, directory: made.append(post['piece']))
        self.assertEqual(made, [])


class Lot(unittest.TestCase):
    def test_every_post_has_its_piece_and_words_that_fit_in_both_languages(self):
        for post in lot.POSTS:
            self.assertTrue(post['piece'] in (specs.VIDEOS if post['kind'] == 'video' else slides.SLIDESHOWS), post['name'])
            self.assertEqual(len(publish.texts(post, 'en')), 4)
            self.assertEqual(list(publish.texts(post, 'fr')), ['pinterest-fr.txt'])
            self.assertRegex(post['name'], '^[a-z0-9-]+$')

    def test_every_piece_goes_out_once_one_a_day_from_22_december(self):
        pieces = [post['piece'] for post in lot.POSTS]
        self.assertEqual(sorted(pieces), sorted(list(specs.VIDEOS) + list(slides.SLIDESHOWS)))
        dates = [date.fromisoformat(post['date']) for post in lot.POSTS]
        self.assertEqual(dates[0], date(2026, 12, 22))
        self.assertEqual([(b - a).days for a, b in zip(dates, dates[1:])], [1] * (len(dates) - 1))

    def test_the_new_year_pieces_fall_in_their_window_and_no_ads_comes_last_with_its_condition(self):
        when = {post['piece']: date.fromisoformat(post['date']) for post in lot.POSTS}
        for piece in ('v2', 'v7', 'v8', 'd1', 'd3', 'd6'):
            self.assertTrue(date(2026, 12, 26) <= when[piece] <= date(2027, 1, 3), piece)
        self.assertEqual(when['v8'], date(2026, 12, 31))
        self.assertEqual(when['v2'], date(2027, 1, 1))
        self.assertEqual(lot.POSTS[-1]['piece'], 'v10')
        self.assertIn('Google Play', lot.POSTS[-1]['note'])

    def test_an_english_post_names_its_board_french_goes_to_the_french_one(self):
        post = next(p for p in lot.POSTS if p['piece'] == 'v6')
        self.assertIn('BOARD\nSleep Tracker', publish.texts(post, 'en')['pinterest.txt'])
        # The French board's name as the profile shows it (read there 2026-12-22:
        # no « (FR) » after it; a text that names a board that does not exist
        # sends Charles looking for it).
        self.assertIn("BOARD\nSuivi d'humeur & habitudes\n", publish.texts(post, 'fr')['pinterest-fr.txt'])
        self.assertIn('BOARD\nYear in Pixels', publish.texts(lot.POSTS[0], 'en')['pinterest.txt'])

    def test_a_pinterest_text_gives_the_topics_to_tag_and_the_alt_text(self):
        # Charles, 2026-12-22, in front of the first two pins, published without
        # them: « pas d'etiquette ?? », « texte alternatif est vide aussi ».
        en = publish.texts(lot.POSTS[0], 'en')['pinterest.txt']
        self.assertIn('\n\nTOPICS\nJournal à Bulles, Idées de Journal, Planificateur Personnel, Papeterie\n', en)
        self.assertIn('\n\nALT\nScreen recording of the Dian Dian app. One dot a day: a year in pixels on your phone. '
                      'One colored dot per day on a year-in-pixels grid, pixel-art style.\n', en)
        fr = publish.texts(lot.POSTS[0], 'fr')['pinterest-fr.txt']
        self.assertIn("\n\nALT\nCapture vidéo de l'app Dian Dian. Un point par jour : votre année en pixels. "
                      'Un point coloré par jour sur une grille year in pixels, style pixel-art.\n', fr)

    def test_the_topics_follow_the_english_board_in_every_language_spelled_as_the_selector_lists_them(self):
        # The account's selector lists its topics in French and finds nothing for
        # an English name (seen 2026-12-22: « Bullet Journal » gives no result,
        # « Journal à Bulles » is the entry), whatever the pin's language.
        post = next(p for p in lot.POSTS if p['piece'] == 'v6')
        for lang, name in (('en', 'pinterest.txt'), ('fr', 'pinterest-fr.txt')):
            self.assertIn('TOPICS\nRituel de Sommeil, Dormir, Routine de Nuit, Journal à Bulles\n', publish.texts(post, lang)[name])

    def test_every_post_of_the_lot_has_its_topics_and_an_alt_text_that_fits(self):
        for post in lot.POSTS:
            self.assertIn(post.get('board', publish.BOARD['en']), publish.TOPICS, post['name'])
            for lang, name in (('en', 'pinterest.txt'), ('fr', 'pinterest-fr.txt')):
                alt = publish.texts(post, lang)[name].split('\nALT\n')[1].strip()
                self.assertLessEqual(len(alt), 500, post['name'])
                self.assertNotIn('..', alt, post['name'])
                self.assertNotIn('—', alt, post['name'])

    def test_a_slideshows_alt_text_says_what_it_is(self):
        post = next(p for p in lot.POSTS if p['kind'] == 'slides')
        self.assertIn('ALT\nSlideshow about the Dian Dian app. ', publish.texts(post, 'en')['pinterest.txt'])
        self.assertIn("ALT\nDiaporama sur l'app Dian Dian. ", publish.texts(post, 'fr')['pinterest-fr.txt'])

    def test_the_folders_instructions_say_the_topics_are_chosen_when_the_pin_is_created(self):
        said = ' '.join(publish.README.split())    # the instructions are wrapped: a line break is not a change of words
        self.assertIn('TOPICS', said)
        self.assertIn('cannot be added to a published pin', said)
        self.assertIn('in French', said)
        self.assertIn('an English name finds nothing', said)


def heard(path, rate=48000):
    """The sound of a file, as mono samples."""
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', path, '-vn', '-ac', '1', '-ar', str(rate), '-f', 'f32le', '-'], capture_output=True, check=True).stdout
    return np.frombuffer(raw, '<f4')


def at(seconds, rate=48000):
    return int(seconds * rate)


def a_screen(name, lang):
    """A stand-in for a capture: the screen's size, paper all over."""
    return np.full((source.SIZE[1], source.SIZE[0], 3), 240, np.uint8)


class Slides(unittest.TestCase):
    def test_every_slide_of_every_slideshow_has_its_size_and_its_texts_in_the_safe_box(self):
        for piece in slides.SLIDESHOWS:
            for lang in ('en', 'fr'):
                for kind, fmt in slides.FORMATS.items():
                    made = slides.compose(piece, lang, kind, a_screen)
                    self.assertEqual(len(made), len(slides.SLIDESHOWS[piece]))
                    for image, boxes in made:
                        self.assertEqual(image.size, fmt['size'])
                        for box in boxes:
                            self.assertTrue(box[0] >= fmt['safe'][0] and box[1] >= fmt['safe'][1] and box[2] <= fmt['safe'][2] and box[3] <= fmt['safe'][3],
                                            (piece, lang, kind, box))
                    self.assertEqual(made[-1][1], [])                   # the end card closes each

    def test_a_still_sits_whole_on_the_paper_under_its_text(self):
        shot = a_screen('x', 'en').copy()
        shot[slides.CUT:slides.CUT + 40] = (10, 200, 10)                # the first lines shown
        shot[slides.CARD_END - 40:slides.CARD_END] = (200, 10, 10)      # the last lines of the tracker's card
        for kind, fmt in slides.FORMATS.items():
            image = np.asarray(slides.staged(shot, fmt))
            mid = fmt['size'][0] // 2
            self.assertEqual(tuple(image[fmt['screen'] + 8, mid]), (10, 200, 10), kind)
            self.assertFalse((image[fmt['screen'] - 8, mid] == (10, 200, 10)).all(), kind)
            # The card ends inside the slide, with a little paper under it.
            end = fmt['screen'] + (slides.CARD_END - slides.CUT) * fmt['scale']
            self.assertLessEqual(end, fmt['size'][1] - 16, kind)
            self.assertEqual(tuple(image[int(end) - 8, mid]), (200, 10, 10), kind)

    def test_a_still_whose_corner_is_covered_takes_its_paper_from_another_and_its_band_goes_to_the_sides(self):
        # The list of trackers: a header band across the screen, and a card
        # where a tracker's screen shows paper (the corner the paper is cut
        # from). Staged with a screen of paper beside it, the slide's margin
        # is that paper, and the band's colour beside the band.
        paper = np.full((source.SIZE[1], source.SIZE[0], 3), 244, np.uint8)
        paper[6::render.PAPER, 6::render.PAPER] = 180
        listed = paper.copy()
        listed[slides.CUT:slides.CUT + 200] = (252, 250, 226)                         # the header band
        listed[-400:, 30:600] = (120, 80, 200)                                         # a card over the corner
        fmt = slides.FORMATS['tall']
        alone, helped = np.asarray(slides.staged(listed, fmt)).astype(int), np.asarray(slides.staged(listed, fmt, paper=paper)).astype(int)
        margin, above, band_line, paper_line = 60, fmt['screen'] - 100, fmt['screen'] + 40, fmt['screen'] + 400
        self.assertGreater(np.abs(alone[above, :margin] - 244).max(), 40, 'the card was expected to be taken for paper')
        self.assertLess(np.abs(helped[above, :margin] - 244).mean(), 8)                  # paper, over the screen
        self.assertLess(np.abs(helped[paper_line, :margin] - 244).mean(), 8)             # and beside it
        self.assertLess(np.abs(helped[band_line, :margin] - (252, 250, 226)).max(), 3)   # the band goes on
        self.assertLess(np.abs(helped[band_line, -margin:] - (252, 250, 226)).max(), 3)
        # A tracker's own screen keeps its own paper, dimmed or not.
        dimmed = (paper * 0.6).astype(np.uint8)
        self.assertLess(np.abs(np.asarray(slides.staged(dimmed, fmt, paper=paper)).astype(int)[paper_line, :margin] - 146).mean(), 8)

    def test_a_slideshow_is_published_as_photos_in_two_formats_and_a_video_or_as_the_video_and_its_cover(self):
        short = {'dx': [slides.SLIDESHOWS['d6'][0] | {'cover': 'x'}, slides.END]}
        with mock.patch.dict(slides.SLIDESHOWS, short), mock.patch.object(slides, 'video', lambda images, path: open(path, 'w').close()):
            with tempfile.TemporaryDirectory() as out:
                self.assertEqual(slides.publish('dx', 'en', out, a_screen),
                                 ['dx-en-01.jpg', 'dx-en-02.jpg', 'instagram/dx-en-01.jpg', 'instagram/dx-en-02.jpg', 'dx-en.mp4'])
                self.assertEqual(Image.open(os.path.join(out, 'instagram', 'dx-en-01.jpg')).size, (1080, 1350))
                # A language that goes to Pinterest alone: the video and its cover.
                self.assertEqual(slides.publish('dx', 'fr', out, a_screen, photos=False), ['dx-fr.mp4', 'dx-fr.jpg'])
                self.assertEqual(Image.open(os.path.join(out, 'dx-fr.jpg')).size, (1080, 1920))
                self.assertFalse(os.path.exists(os.path.join(out, 'dx-fr-01.jpg')))

    def test_a_missing_still_names_the_scene_to_capture(self):
        with tempfile.TemporaryDirectory() as raw:
            with self.assertRaisesRegex(ValueError, 'capture it first'):
                slides.still('mood-year', 'en', raw)

    def test_the_slides_make_a_valid_master_with_a_bubble_at_each_change(self):
        images = [image for image, _ in slides.compose('d6', 'en', 'tall', a_screen)][:2]
        with tempfile.TemporaryDirectory() as out:
            path = os.path.join(out, 'd.mp4')
            self.assertEqual(slides.video(images, path, 0.5), render.FPS)       # two slides, half a second each
            self.assertEqual(check.check(path), [])
            sound = heard(path)
            self.assertLess(np.abs(sound[at(0.1):at(0.45)]).max(), 0.02)        # nothing under the first slide
            self.assertGreater(np.abs(sound[at(0.5):at(0.65)]).max(), 0.3)      # the bubble as the second comes


class Render(unittest.TestCase):
    """render.render itself, on a recording made here: a second and a half
    of paper where a patch takes its colour at 0.7 s (frame 42), with a
    journal that notes the gesture just before it."""

    SPEC = {'source': 'made', 'lead': 0.3, 'tail': 0.5, 'frame': {'top': 170, 'scale': 0.75}, 'end_card': 0.5,
            'captions': [{'text': {'en': 'One dot.'}, 'from': ('mark', 'dot', 0.1), 'to': ('end', 0), 'y': 500, 'sound': 'press'}]}

    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.tmp.cleanup)
        w, h = source.SIZE
        paper = np.full((h, w, 3), 244, np.uint8)
        paper[6::render.PAPER, 6::render.PAPER] = 190
        after = paper.copy()
        after[1150:1250, 550:650] = (40, 90, 200)
        proc = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{w}x{h}', '-r', '60', '-i', '-',
                                 '-c:v', 'libx264', '-preset', 'ultrafast', '-crf', '12', '-pix_fmt', 'yuv420p', os.path.join(cls.tmp.name, 'en-made.mov')],
                                stdin=subprocess.PIPE)
        for i in range(90):
            proc.stdin.write((paper if i < 42 else after).tobytes())
        proc.stdin.close()
        assert proc.wait() == 0
        with open(os.path.join(cls.tmp.name, 'en-made.json'), 'w') as f:
            json.dump({'name': 'en-made', 'marks': [{'t': 0.5, 'label': 'still', 'x': 0, 'y': 0, 'sound': ''},
                                                    {'t': 0.68, 'label': 'dot', 'x': 600, 'y': 1200, 'sound': 'dot_fill'}]}, f)

    def made(self, name, **changes):
        path = os.path.join(self.tmp.name, name + '.mp4')
        return path, render.render(dict(self.SPEC, **changes), 'en', path, self.tmp.name)

    def frame(self, path, seconds):
        raw = subprocess.run(['ffmpeg', '-v', 'error', '-ss', f'{seconds:.3f}', '-i', path, '-frames:v', '1', '-pix_fmt', 'rgb24', '-f', 'rawvideo', '-'],
                             capture_output=True, check=True).stdout
        return np.frombuffer(raw, np.uint8).reshape(draw.H, draw.W, 3).astype(int)

    def test_the_part_between_lead_and_tail_then_the_end_card_with_each_sound_where_it_shows(self):
        # From 0.2 s (0.3 before the first mark) to 1.18 s (0.5 after the
        # last): 59 frames, then half a second of end card.
        path, done = self.made('plain')
        self.assertAlmostEqual(done['seconds'], (59 + 30) / 60, places=3)
        # The dot sounds where its colour appears (frame 42 of the recording,
        # 0.5 s into the video), not where it was noted (0.48 s); the caption
        # 0.06 s after it starts to appear; the end card's cue with its dots.
        self.assertEqual(done['sounds'], [(0.5, 'dot_fill'), (0.64, 'press'), (round(0.98 + draw.END_SOUND_AT, 3), 'tracker_create')])
        self.assertEqual(check.check(path), [])
        self.assertEqual(Image.open(path[:-4] + '.jpg').size, (draw.W, draw.H))
        sound = heard(path)
        self.assertLess(np.abs(sound[at(0.05):at(0.45)]).max(), 0.02)           # silence until the dot
        self.assertGreater(np.abs(sound[at(0.5):at(0.6)]).max(), 0.2)           # its sound as its colour appears
        # The patch (screen 600, 1200) lands at (538, 772) of the frame.
        self.assertGreater(self.frame(path, 0.2)[790, 538].min(), 220)                       # paper before the gesture
        self.assertLess(np.abs(self.frame(path, 0.8)[790, 538] - (40, 90, 200)).max(), 30)   # the dot's colour after
        self.assertLess(self.frame(path, 0.8)[500, 540].sum(), 400)                          # the caption's box is over the picture

    def test_the_cover_drops_a_last_comma_and_the_videos_first_frame_keeps_it(self):
        hook = [{'text': {'en': 'One dot,'}, 'from': ('start', 0), 'to': ('end', 0), 'y': 500}]
        path, _ = self.made('comma', captions=hook)
        cover = np.asarray(Image.open(path[:-4] + '.jpg').convert('RGB')).astype(int)
        first = self.frame(path, 0)
        # The sticker's dark box along its middle row: narrower on the cover,
        # which is drawn without the comma.
        box = lambda picture: int((picture[500].sum(axis=1) < 400).sum())
        self.assertGreater(box(first), 0)
        self.assertLess(box(cover), box(first))
        # Without a comma to drop, the cover is the first frame as before.
        plain, _ = self.made('nocomma', captions=[dict(hook[0], text={'en': 'One dot.'})])
        still = np.asarray(Image.open(plain[:-4] + '.jpg').convert('RGB')).astype(int)
        self.assertEqual(box(still), box(self.frame(plain, 0)))

    def test_a_faster_part_then_its_last_picture_held_under_a_moving_frame(self):
        # One frame in two: 29 frames for the same part, then 0.4 s held
        # while the frame closes in; the end card on its own paper.
        path, done = self.made('fast', speed=2, hold=0.4, captions=[],
                               frame=[{'at': ('start', 0), 'top': 170, 'scale': 0.75}, {'at': ('end', -0.1), 'top': 600, 'scale': 1.5}])
        self.assertAlmostEqual(done['seconds'], (53 + 30) / 60, places=3)
        self.assertEqual(done['sounds'][0], (0.25, 'dot_fill'))
        self.assertEqual(check.check(path), [])
        # Closed in at 1.5 from line 600: the patch fills the frame's middle.
        self.assertLess(np.abs(self.frame(path, 0.85)[900, 540] - (40, 90, 200)).max(), 30)

    def test_a_recording_that_ends_too_soon_is_refused_and_leaves_no_file(self):
        with self.assertRaisesRegex(ValueError, 'the recording ends before'):
            self.made('short', tail=5)
        self.assertFalse(os.path.exists(os.path.join(self.tmp.name, 'short.mp4')))

    def test_what_a_spec_gets_wrong_is_said_before_any_picture_is_made(self):
        cases = {
            'no mark': dict(captions=[{'text': {'en': 'x'}, 'from': ('mark', 'dott', 0), 'to': ('end', 0), 'y': 500}]),
            'in order': dict(frame=[{'at': ('end', 0), 'top': 170, 'scale': 0.75}, {'at': ('start', 0), 'top': 170, 'scale': 1.0}]),
            'no sound named': dict(captions=[{'text': {'en': 'x'}, 'from': ('start', 0), 'to': ('end', 0), 'y': 500, 'sound': 'pres'}]),
        }
        for message, changes in cases.items():
            with mock.patch.object(source, 'frames', side_effect=AssertionError('the recording was read')):
                with self.assertRaisesRegex(ValueError, message):
                    self.made('wrong', **changes)

    def test_two_marks_of_one_name_are_refused(self):
        marks = [{'t': 1.0, 'label': 'day', 'sound': ''}, {'t': 2.0, 'label': 'day', 'sound': ''}]
        with self.assertRaisesRegex(ValueError, "two marks named 'day'"):
            render.cut(marks, {'lead': 0.5, 'tail': 0.5})

    def test_a_sound_before_the_video_starts_is_refused(self):
        with self.assertRaisesRegex(ValueError, 'before the video starts'):
            render.mix([(-0.1, 'press')], 1.0)


class Master(unittest.TestCase):
    def test_what_the_encoder_writes_is_a_valid_master(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, 'one.mp4')
            frames = (Image.new('RGB', (draw.W, draw.H), (244, 239, 208)) for _ in range(60))
            render.encode(frames, render.mix([(0.2, 'dot_fill')], 1.0), path)
            self.assertEqual(check.check(path), [])

    def test_another_size_is_reported(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, 'small.mp4')
            os.system(f'ffmpeg -v error -f lavfi -i color=c=red:s=320x240:r=30:d=1 -f lavfi -i anullsrc=r=44100 -t 1 -pix_fmt yuv420p {path}')
            found = '\n'.join(check.check(path))
            self.assertIn('width', found)
            self.assertIn('r_frame_rate', found)

    def test_a_generators_name_in_the_tags_or_a_provenance_box_or_a_late_index_is_reported(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, 'one.mp4')
            frames = [Image.new('RGB', (draw.W, draw.H), (244, 239, 208))] * 30
            render.encode(iter(frames), render.mix([], 0.5), path)
            self.assertEqual(check.check(path), [])
            tagged, late, signed = (os.path.join(tmp, name) for name in ('tagged.mp4', 'late.mp4', 'signed.mp4'))
            subprocess.run(['ffmpeg', '-v', 'error', '-i', path, '-c', 'copy', '-movflags', '+faststart', '-metadata', 'comment=Generated with Sora', tagged], check=True)
            self.assertEqual(check.check(tagged), ['metadata names a generator: comment=Generated with Sora'])
            subprocess.run(['ffmpeg', '-v', 'error', '-i', path, '-c', 'copy', late], check=True)          # the index after the data
            self.assertEqual(check.check(late), ['the index (moov) is not at the start: not written for streaming'])
            with open(path, 'rb') as f, open(signed, 'wb') as g:
                g.write(f.read() + (24).to_bytes(4, 'big') + b'uuid' + b'c2pa' + bytes(12))                 # a box appended, as a manifest is
            self.assertEqual(check.check(signed), ['the file carries a provenance box (c2pa)'])


if __name__ == '__main__':
    unittest.main()
