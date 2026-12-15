"""The light set: one bubble and nothing else, written from scratch
(Charles, 2026-12-15: « Repars de zéro … simple, léger, style bubble », after
the round set, which he liked « moyen » once heard in the app).

A cue is one bubble — two are a pair — and a bubble is one sine that rings
briefly while its pitch moves: up for what opens, adds or goes forward, down
for what closes, removes or goes back. No harmonic, no echo, no chord. What
tells the cues apart is the bubble's size (a lower one rings longer, as a
bigger bubble does) and its way.

The model is the bubble measured on the reference files (docs/research/notes/
Outils pour générer des bruitages/recettes_bulle_et_references.md): a pure
sine that rises about 8 semitones while it fades, rings about 10 periods per
decay whatever its pitch, and starts in 2 ms. The softness is in the sine,
the register and the level, not in a slow start.

A profile is a voice: where the dot's bubble sits, how many cycles it rings,
how far and how fast its pitch moves, how it starts. The cues are the same
in every voice, so two voices compare like for like.
"""
import numpy as np

SR = 44100

# base: the pitch of the dot's bubble (Hz) · cycles: how many periods it rings
# before falling to a third (so a low bubble lasts longer) · rise: how far the
# pitch travels (semitones) · glide: in how many decays it gets there ·
# attack: the swell at the start (s).
PROFILES = {
    "bulle": dict(level_db=0.0, base=987.8, cycles=10.0, rise=8.5, glide=1.3, attack=0.002),  # the measured model
    "grosse": dict(level_db=0.0, base=740.0, cycles=10.0, rise=8.5, glide=1.3, attack=0.0025),  # the same, bigger
    "petite": dict(level_db=0.0, base=1174.7, cycles=10.0, rise=7.0, glide=1.3, attack=0.0015),  # the same, smaller
    "douce": dict(level_db=0.0, base=880.0, cycles=15.0, rise=5.0, glide=1.3, attack=0.006),  # a start that swells, less travel
    "goutte": dict(level_db=0.0, base=1046.5, cycles=20.0, rise=3.0, glide=1.5, attack=0.002),  # hardly moves, rings clear
    "bloup": dict(level_db=0.0, base=740.0, cycles=16.0, rise=13.0, glide=1.5, attack=0.008),  # the cartoon one: far and slow
    "pop": dict(level_db=0.0, base=880.0, cycles=6.5, rise=10.0, glide=0.9, attack=0.0015),  # dry and matte
}
DEFAULT = "bulle"
VOICE = PROFILES[DEFAULT]

# A bubble that falls rings shorter and takes longer over its pitch than the
# one that rises (the published pairs: a close is the shorter of the two).
FALL_RING = 0.75
FALL_GLIDE = 2.0

# What the ear gets of each cue (build.py: A-weighted, the loudest 50 ms, in
# dB under full scale): the round set's table, about 10 dB under the 2.0.0
# bubbles. The more often a cue is heard, the lower it sits.
LOUD_DB = {
    "press": -31.0, "drag_hover": -32.0, "select": -27.0, "step_next": -27.0, "step_prev": -27.0,
    "dot_fill": -23.0, "dot_erase": -24.0, "dialog_open": -26.0, "dialog_close": -27.0, "panel_open": -26.0, "panel_close": -27.0,
    "tracker_open": -24.0, "tracker_close": -25.0, "drag_pick": -26.0, "drag_drop": -25.0,
    "legend_add": -24.0, "tracker_create": -22.0, "tracker_delete": -24.0,
}


def use(profile):
    global VOICE
    VOICE = PROFILES[profile]


def bubble(st=0.0, size=1.0, way=1, bend=1.0, gain=1.0):
    """One bubble, `st` semitones from the dot's. Its pitch travels `rise`
    semitones around its own note — from under to over when `way` is up, the
    reverse when down, so a pair (open, close) sits in the same band — and
    it rings `cycles` periods per decay, times `size`."""
    v = VOICE
    f = v["base"] * 2 ** (st / 12)
    tau = v["cycles"] * size / f * (FALL_RING if way < 0 else 1.0)
    glide = v["glide"] * tau * (FALL_GLIDE if way < 0 else 1.0)
    attack = min(v["attack"], tau)  # a tiny bubble swells no longer than it rings
    close = 0.008
    n = int(SR * (attack + 5.5 * tau + close))
    t = np.arange(n) / SR
    path = v["rise"] * bend * (0.5 - np.exp(-t / glide))
    freq = f * 2 ** (way * path / 12)
    x = np.sin(2 * np.pi * np.cumsum(freq) / SR)
    env = np.where(t < attack, 0.5 - 0.5 * np.cos(np.pi * t / attack), np.exp(-(t - attack) / tau))
    k = int(SR * close)
    env[n - k:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(k) / k)
    return gain * x * env


def pair(first, second, gap):
    """Two bubbles, the second `gap` seconds after the first."""
    out = np.zeros(max(len(first), int(SR * gap) + len(second)))
    out[:len(first)] += first
    i = int(SR * gap)
    out[i:i + len(second)] += second
    return out


def _voices():
    down = -1
    return {
        # the dot: the bubble itself, and its way back
        "dot_fill": lambda: bubble(0),
        "dot_erase": lambda: bubble(-3, way=down),
        # small ones, for what is touched all the time: short, hardly moving. The
        # button is the most heard of all and sits just over the dot: higher, it
        # was the sharpest cue of every voice.
        "press": lambda: bubble(2, size=0.6, bend=0.4),
        "drag_hover": lambda: bubble(7, size=0.5, bend=0.3),
        "select": lambda: bubble(3, size=0.8, bend=0.7),
        "step_next": lambda: bubble(2, size=0.7, bend=0.7),
        "step_prev": lambda: bubble(2, size=0.7, bend=0.7, way=down),
        # what opens and closes: lower as the thing is bigger, a semitone a step —
        # further down, the low voice starts under 450 Hz, where a phone's
        # loudspeaker gives little back
        "panel_open": lambda: bubble(-1),
        "panel_close": lambda: bubble(-1, way=down),
        "dialog_open": lambda: bubble(-2, size=1.15),
        "dialog_close": lambda: bubble(-2, size=1.15, way=down),
        "tracker_open": lambda: bubble(-3, size=1.3, bend=1.2),
        "tracker_close": lambda: bubble(-3, size=1.3, bend=1.2, way=down),
        # a card or a legend carried
        "drag_pick": lambda: bubble(4, size=0.8, bend=0.6),
        "drag_drop": lambda: bubble(-2, size=0.9, way=down),
        # made: a pair, the second a fifth up and softer; gone: one matte bubble that falls
        "legend_add": lambda: pair(bubble(0, size=0.8), bubble(7, size=0.8, gain=0.6), 0.065),
        "tracker_create": lambda: pair(bubble(-3, size=1.1), bubble(4, gain=0.7), 0.1),
        "tracker_delete": lambda: bubble(-4, size=0.7, bend=0.6, way=down),
    }


def render():
    return {name: make() for name, make in _voices().items()}
