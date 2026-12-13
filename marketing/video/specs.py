"""One entry per video: which recording, how it is framed, what is written
over it and when. Times are anchors: ('start', s), ('end', s) of the app's
part, or ('mark', <label>, s) around a gesture of the recording's journal.
A caption is placed by its centre: 'y', and 'x' when not the frame's middle.
"""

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
}
