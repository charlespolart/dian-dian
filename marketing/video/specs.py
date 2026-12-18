"""One entry per video: which recording, how it is framed, what is written
over it and when. Times are anchors: ('start', s), ('end', s) of the app's
part, or ('mark', <label>, s) around a gesture of the recording's journal.
A caption is placed by its centre: 'y', and 'x' when not the frame's middle.

Two clocks: `lead` and `tail` are seconds of the recording (how much of it
is read before the first gesture and after the last); everything else —
`hold`, `end_card`, the seconds of an anchor — is seconds of the video. They
differ only where `speed` is set: V3 reads a lead of 1.5 s in a quarter of
a second.
"""

LANGS = ('en', 'fr')      # the languages a video has its words in (the pixel font writes no Chinese)

VIDEOS = {
    # V1, the test video (Charles, 2026-12-13): from a day to everything. A
    # week of mood filled with the brush, then the whole year, then the list
    # of the trackers. The words are the App Store listing's (« Track your
    # year in colors, one dot a day », « Track anything »). Charles, on the
    # first cut: « That's the whole app » — « y a pas que ça dans l'app »,
    # and the video was « un peu court » (10.9 s).
    # The hook sits in the empty band under Thursday's line, where it hides
    # nothing, for as long as the week fills. The year's caption has no
    # empty place (the grid fills the card): it sits under the week that
    # just landed in December, clear of the side panel. The last one is on
    # the empty paper under the three cards.
    # No music (Charles, 2026-12-13: « que des vidéos sans musique, juste
    # avec les bruitages de l'app, voire d'autres bruitages simples ajoutés,
    # pour rester chill et super sobre »). The second half has few gestures,
    # so few sounds: each caption that appears there comes with the app's
    # smallest bubble (`press`) — heard and kept by Charles (« son ajouté ok
    # pas mal »).
    'v1': {
        'source': 'week-year-home',
        'lead': 0.9,                     # seconds of still screen before the first gesture
        'tail': 3.4,                     # … and after the last one
        # The whole screen under its status bar at 0.75 (from just under the
        # Dynamic Island, so the list's header keeps its logo whole): the
        # week's seven lines read at phone size and Sunday's stays above the
        # platforms' captions.
        'frame': {'top': 170, 'scale': 0.75},
        'captions': [
            {'text': {'en': 'One dot a day.', 'fr': 'Un point par jour.'},
             'from': ('start', 0), 'to': ('mark', 'year', 0.05), 'y': 996},
            {'text': {'en': 'Your year\nin colors.', 'fr': 'Votre année\nen couleurs.'},
             'from': ('mark', 'year', 1.0), 'to': ('mark', 'back', 0.05), 'x': 600, 'y': 931, 'sound': 'press'},
            {'text': {'en': 'Track\nanything.', 'fr': 'Suivez ce que\nvous voulez.'},
             'from': ('mark', 'back', 1.0), 'to': ('end', 0), 'y': 931, 'sound': 'press'},
        ],
        'end_card': 1.7,
    },
    # V4: three trackers, one dot each. On a tracker's screen a caption has
    # one free place inside the safe box: across the grid at the height where
    # the side panel is empty (between its EDIT button and TODAY), under
    # today's line. The list has paper there. So the captions sit there for
    # the whole video.
    'v4': {
        'source': 'three-dots',
        'lead': 1.0,
        'tail': 3.2,
        'frame': {'top': 170, 'scale': 0.75},
        'captions': [
            {'text': {'en': 'Mood. Sleep.\nReading.', 'fr': 'Humeur. Sommeil.\nLecture.'},
             'from': ('start', 0), 'to': ('mark', 'back-2', 0.05), 'y': 1045},
            {'text': {'en': 'One dot each.', 'fr': 'Un point chacun.'},
             'from': ('mark', 'back-2', 0.9), 'to': ('end', 0), 'y': 1045, 'sound': 'press'},
        ],
        'end_card': 1.7,
    },
    # V12: the same recording, its first tracker alone, the list held at the
    # end. Short by its idea (the habit takes five seconds).
    'v12': {
        'source': 'three-dots',
        'first': 'open-0', 'last': 'back-0',
        'lead': 1.0,
        'tail': 0.9,
        'hold': 2.4,
        'frame': {'top': 170, 'scale': 0.75},
        'captions': [
            {'text': {'en': 'The 5-second\nhabit.', 'fr': "L'habitude de\n5 secondes."},
             'from': ('start', 0), 'to': ('mark', 'back-0', 0.05), 'y': 1045},
            {'text': {'en': 'Open. One dot.\nDone.', 'fr': 'Ouvrir. Un point.\nFini.'},
             'from': ('mark', 'back-0', 0.9), 'to': ('end', 0), 'y': 1045, 'sound': 'press'},
        ],
        'end_card': 1.7,
    },
    # V8: Mood's year held still, and a slow move over it: close on its first
    # months, down across the year, then back to the whole grid. The grid of
    # the year view: columns x 424..1118, lines y 516..2404 on the screen, 63
    # px apart.
    'v8': {
        'source': 'years',
        'first': 'still-0', 'last': 'still-0',
        'lead': 0.0,
        'tail': 5.8,
        'hold': 5.6,
        'frame': [
            {'at': ('start', 0.4), 'top': 430, 'scale': 1.5, 'x': 650},
            {'at': ('start', 5.2), 'top': 1130, 'scale': 1.5, 'x': 890},
            {'at': ('start', 8.2), 'top': 170, 'scale': 0.75},
        ],
        'captions': [
            {'text': {'en': '2026,\nin pixels.', 'fr': '2026,\nen pixels.'},
             'from': ('start', 0), 'to': ('start', 6.6), 'y': 700},
            {'text': {'en': 'What will 2027\nlook like?', 'fr': 'À quoi ressemblera\n2027 ?'},
             'from': ('start', 8.4), 'to': ('end', 0), 'y': 1045, 'sound': 'press'},
        ],
        'end_card': 1.7,
    },
    # V9: Sleep's year, text alone, the frame closing in slowly. The text
    # sits where the side panel is empty while the panel is in the frame.
    'v9': {
        'source': 'years',
        'first': 'still-1', 'last': 'still-1',
        'lead': 0.0,
        'tail': 5.8,
        'hold': 4.4,
        'frame': [
            {'at': ('start', 0.3), 'top': 170, 'scale': 0.75},
            {'at': ('start', 9.8), 'top': 400, 'scale': 1.1, 'x': 700},
        ],
        'captions': [
            {'text': {'en': 'The year-in-pixels\npage of your\nbullet journal,', 'fr': 'La page year in pixels\nde votre\nbullet journal,'},
             'from': ('start', 0), 'to': ('start', 5.0), 'y': 1030},
            {'text': {'en': 'without\nthe markers.', 'fr': 'sans\nles feutres.'},
             'from': ('start', 5.2), 'to': ('end', 0), 'y': 1030, 'sound': 'press'},
        ],
        'end_card': 1.7,
    },
    # V6: Sleep's year, month, week, today's dot, and the year again. In the
    # month view the caption's band holds days to come (empty lines); in the
    # week view one line fits under Thursday's.
    'v6': {
        'source': 'zoom',
        'lead': 1.6,
        'tail': 3.2,
        'frame': {'top': 170, 'scale': 0.75},
        'captions': [
            {'text': {'en': 'Zoom from your\nyear to today.', 'fr': "Zoomez de l'année\nà aujourd'hui."},
             'from': ('start', 0), 'to': ('mark', 'week', 0.05), 'y': 1045},
            {'text': {'en': 'Today.', 'fr': "Aujourd'hui."},
             'from': ('mark', 'week', 0.9), 'to': ('mark', 'year', 0.05), 'y': 996, 'sound': 'press'},
            {'text': {'en': 'And back.', 'fr': 'Et retour.'},
             'from': ('mark', 'year', 1.0), 'to': ('end', 0), 'y': 1045, 'sound': 'press'},
        ],
        'end_card': 1.7,
    },
    # V5: a note on today's dot. The day's editor opens over the middle of
    # the screen (y 680..1875): the frame closes in on it while the note is
    # typed, the hook above it (over Tuesday's line, which it covers whole
    # before the editor opens); then it goes down to today's line, where the
    # note now reads, and back to the whole screen for the year.
    'v5': {
        'source': 'note',
        'lead': 1.3,
        'tail': 3.3,
        'frame': [
            {'at': ('mark', 'open', 0.0), 'top': 170, 'scale': 0.75},
            {'at': ('mark', 'open', 0.6), 'top': 170, 'scale': 1.0},
            {'at': ('mark', 'ok', 0.1), 'top': 170, 'scale': 1.0},
            {'at': ('mark', 'ok', 0.9), 'top': 950, 'scale': 1.0},
            {'at': ('mark', 'year', -0.1), 'top': 950, 'scale': 1.0},
            {'at': ('mark', 'year', 0.6), 'top': 170, 'scale': 0.75},
        ],
        'captions': [
            {'text': {'en': 'Every dot can\nkeep a note.', 'fr': 'Chaque point peut\ngarder une note.'},
             'from': ('start', 0), 'to': ('mark', 'ok', 0.05), 'x': 600, 'y': 425},
            {'text': {'en': 'A year you can\nread back.', 'fr': 'Une année\nà relire.'},
             'from': ('mark', 'year', 1.0), 'to': ('end', 0), 'y': 1036, 'sound': 'press'},     # the French one is taller: two lines with accents
        ],
        'end_card': 1.7,
    },
    # V2: the new year. Mood's 2026, the period's arrow to 2027 (the app
    # shows it, empty, and takes a dot there like anywhere), the first dot
    # on 1 January, then January alone.
    'v2': {
        'source': 'new-year',
        # The arrow looks the same before and after: its tap shows on the
        # year's first day, coloured in 2026 and empty in 2027.
        'watch': {'next': (425, 513)},
        'lead': 2.0,
        'tail': 3.3,
        # The empty year is seen whole, then the frame closes in on its
        # first days (the legend stays in it): one dot in 365 is small.
        'frame': [
            {'at': ('mark', 'next', 1.5), 'top': 170, 'scale': 0.75},
            {'at': ('mark', 'legend', -0.3), 'top': 190, 'scale': 1.2, 'x': 500},
        ],
        'captions': [
            {'text': {'en': 'January 1st.', 'fr': '1er janvier.'},
             'from': ('start', 0), 'to': ('mark', 'next', 0.3), 'y': 1045},
            # Once the frame has closed in, the legend fills the left of it:
            # these two sit on the grid alone, on days that are empty.
            {'text': {'en': '365 empty\ndots.', 'fr': '365 points\nvides.'},
             'from': ('mark', 'next', 0.9), 'to': ('mark', 'day', 0.4), 'x': 642, 'y': 1000, 'sound': 'press'},
            {'text': {'en': '364\nto go.', 'fr': 'Plus que\n364.'},
             'from': ('mark', 'day', 1.0), 'to': ('end', 0), 'x': 642, 'y': 1000, 'sound': 'press'},
        ],
        'end_card': 1.7,
    },
    # V7: a tracker from a template, on the list's 2027. No caption while
    # the creation's two windows are open: they fill the safe box. Then the
    # frame closes in on the new tracker's first days, as V2 does.
    'v7': {
        'source': 'template',
        # The list's arrow keeps its look: its tap shows on the Sleep card,
        # full in 2026 and empty in 2027.
        'watch': {'next': (571, 803)},
        'lead': 1.2,
        'tail': 3.3,
        'frame': [
            {'at': ('mark', 'create', 1.5), 'top': 170, 'scale': 0.75},
            {'at': ('mark', 'legend', -0.3), 'top': 190, 'scale': 1.2, 'x': 500},
        ],
        'captions': [
            {'text': {'en': 'Your 2027\ntracker,', 'fr': 'Votre tracker\n2027,'},
             'from': ('start', 0), 'to': ('mark', 'plus', 0.1), 'y': 1045},
            {'text': {'en': 'ready in\n10 seconds.', 'fr': 'prêt en\n10 secondes.'},
             'from': ('mark', 'day', 0.9), 'to': ('end', 0), 'x': 642, 'y': 1000, 'sound': 'press'},
        ],
        'end_card': 1.7,
    },
    # V10: V1's scene on Sleep, under the three things the app does not
    # ask for. Published once Google Play shows the version without ads.
    'v10': {
        'source': 'sleep-week',
        'lead': 0.9,
        'tail': 3.4,
        'frame': {'top': 170, 'scale': 0.75},
        'captions': [
            {'text': {'en': 'No ads.', 'fr': 'Sans pub.'},
             'from': ('start', 0), 'to': ('mark', 'year', 0.05), 'y': 996},
            {'text': {'en': 'No account\nneeded.', 'fr': 'Sans compte.'},
             'from': ('mark', 'year', 1.0), 'to': ('mark', 'back', 0.05), 'x': 600, 'y': 931, 'sound': 'press'},
            {'text': {'en': 'Just dots.', 'fr': 'Juste\ndes points.'},
             'from': ('mark', 'back', 1.0), 'to': ('end', 0), 'y': 931, 'sound': 'press'},
        ],
        'end_card': 1.7,
    },
    # V3: a year filled by hand, six times faster, and said so: the small
    # label stays as long as the picture is sped up, in the side panel's
    # empty part (under EDIT, above the caption, clear of both). The first
    # day of each month keeps its sound.
    'v3': {
        'source': 'year-lapse',
        'speed': 6,
        'last': 'filled',
        'lead': 1.5,
        'tail': 3.6,
        'hold': 2.6,
        'frame': {'top': 170, 'scale': 0.75},
        'captions': [
            {'text': {'en': 'time-lapse', 'fr': 'accéléré'},
             'from': ('start', 0), 'to': ('mark', 'filled', 0.3), 'x': 240, 'y': 993, 'size': 24},
            {'text': {'en': 'A whole year,', 'fr': 'Toute une année,'},
             'from': ('start', 0), 'to': ('mark', 'month-7', 0.0), 'y': 1084},
            {'text': {'en': 'one dot a day.', 'fr': 'un point par jour.'},
             'from': ('mark', 'month-7', 0.5), 'to': ('end', 0), 'y': 1084, 'sound': 'press'},
        ],
        'end_card': 1.7,
    },
    # V11: the stats page of a Premium account, scrolled slowly — and said
    # to be Premium on the picture, not in the post alone. The hook leaves
    # before the page moves: a text over a text that scrolls reads badly.
    'v11': {
        'source': 'stats',
        'lead': 1.7,
        'tail': 2.5,
        'frame': {'top': 170, 'scale': 0.75},
        'captions': [
            {'text': {'en': 'What 365 days\nlook like\nin numbers.', 'fr': '365 jours,\nen chiffres.'},
             'from': ('start', 0), 'to': ('mark', 'scroll', 0.6), 'y': 1010},
            {'text': {'en': 'The full page\nis Premium.', 'fr': 'La page complète\nest Premium.'},
             'from': ('mark', 'end', 0.3), 'to': ('end', 0), 'y': 1045, 'sound': 'press'},
        ],
        'end_card': 1.7,
    },
}
