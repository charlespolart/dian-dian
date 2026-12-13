"""One entry per video: which recording, how it is framed, what is written
over it and when. Times are anchors: ('start', s), ('end', s) of the app's
part, or ('mark', <label>, s) around a gesture of the recording's journal.
A caption is placed by its centre: 'y', and 'x' when not the frame's middle.
"""

VIDEOS = {
    # V1, the test video (Charles, 2026-12-13). A week of mood filled with
    # the brush. The hook sits in the empty band under Thursday's line,
    # where it hides nothing, for as long as the week fills; the second
    # line then takes Thursday's line whole (never half of a dot or a word),
    # clear of the side panel.
    'v1': {
        'source': 'week-fill',
        'lead': 0.9,                     # seconds of still screen before the first gesture
        'tail': 2.3,                     # … and after the last one
        # The whole screen under its status bar at 0.75: the seven lines
        # read at phone size and Sunday's stays above the platforms' captions.
        'frame': {'top': 215, 'scale': 0.75},
        'captions': [
            {'text': {'en': 'One dot a day.', 'fr': 'Un point par jour.'},
             'from': ('start', 0), 'to': ('mark', 'day-6', 0.7), 'y': 962},
            {'text': {'en': "That's the\nwhole app.", 'fr': "C'est toute\nl'app."},
             'from': ('mark', 'day-6', 0.7), 'to': ('end', 0), 'x': 600, 'y': 893},
        ],
        'end_card': 1.7,
    },
}
