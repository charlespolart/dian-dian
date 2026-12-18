"""The round set, the app's from 2026-12-15 to 2026-12-18 and never released
(light_palette replaced it; its files are kept in aside/round): the 18 cues rebuilt on the rules
of the research on interface sounds (docs/research/reports/Bruitages
satisfaisants pour une app mobile.md), after Charles's « un peu brutal, pas
assez rond », « souvent un peu strident », « surtout ouvrir/fermer tracker »,
and testers' « très fort ». He validated it on a before/after page (« Je
valide les sons »).

What changed from bubble_palette, and the rule behind each:
- a start that swells: a raised cosine of 7 to 20 ms (60 for a screen that
  opens) where the bubbles took 1.5 ms — a level that rises faster than
  10 dB a millisecond is heard as a click;
- a bend that takes its time: 1 to 5 semitones spread over the note (about a
  tenth of a semitone a millisecond at its fastest) where the bubbles jumped
  an octave in 8 ms, which is a zap, not a bubble;
- one key (C major pentatonic) and a lower register: notes settle between G4
  and G5 (E4 for a deletion), a reward reaches C6, where the set sat between
  800 and 2000 Hz;
- low cues carry a second and a third harmonic, so that a phone's
  loudspeaker, which gives little under 500 Hz, still plays them (through
  one, the bubbles' falls came out 20 dB and more under their rises);
- a ring counted in cycles of the note, the upper harmonics dying first, and
  every note brought back to zero at its end;
- opening and closing a tracker is one gesture that swells and fades, not
  three notes (PROFILES keeps the two other forms tried: a breath, two notes);
- levels are set by a measure of the ear (LOUD_DB), the most frequent cues
  the quietest, about 10 dB under bubble_palette.

    python3 tools/sounds/build.py                                   # the app's files
    python3 tools/sounds/build.py --profile breath --out /tmp/breath  # another form of open and close, elsewhere
"""
import numpy as np

SR = 44100

# The one key of the set: C major pentatonic.
C4, E4, G4, A4, C5, D5, E5, G5, A5, C6 = 261.63, 329.63, 392.00, 440.00, 523.25, 587.33, 659.26, 783.99, 880.00, 1046.50

# How a tracker opens and closes; the rest of the set is the same in each.
PROFILES = {
    "swell": dict(level_db=0.0),   # one note that swells and slides, a faint breath under it
    "breath": dict(level_db=0.0),  # a breath that sweeps, a faint note under it
    "two": dict(level_db=0.0),     # two soft notes a fifth apart, tied
}
DEFAULT = "swell"
FORM = DEFAULT

# The level of each cue: A-weighted, its loudest 50 ms, in dB under full
# scale (build.py's loudness). The more often a cue plays, the quieter. For
# scale, measured the same way: iOS's keyboard click is at -29, its « message
# sent » at -20; bubble_palette's press was at -21, its dot at -13.
LOUD_DB = {
    "press": -31.0, "drag_hover": -32.0,
    "select": -27.0, "step_next": -27.0, "step_prev": -27.0,
    "dot_fill": -23.0, "dot_erase": -24.0,
    "dialog_open": -26.0, "dialog_close": -27.0, "panel_open": -26.0, "panel_close": -27.0,
    "tracker_open": -24.0, "tracker_close": -25.0,
    "drag_pick": -26.0, "drag_drop": -25.0,
    "legend_add": -24.0, "tracker_create": -22.0, "tracker_delete": -24.0,
}
MAX_MS = {"tracker_open": 520, "tracker_close": 520, "tracker_create": 720, "legend_add": 480}

rng = np.random.default_rng(0)


def use(profile):
    global FORM
    FORM = profile


def _t(dur):
    return np.arange(int(SR * dur)) / SR


def _close(x, ms=12.0):
    n = min(len(x), int(SR * ms / 1000))
    x[len(x) - n:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(n) / n)
    return x


def note(f0, f1, dur, attack=0.009, cycles=26.0, glide=0.03, partials=((2, 0.14, 0.55),), gain=1.0, slide=False):
    """A soft sine with a few harmonics. It starts at f0 and settles on f1
    (time constant `glide`); with `slide` it goes from one to the other over
    `glide` seconds, eased at both ends. The level rises over `attack`
    (raised cosine), then rings `cycles` periods of f1 per e-fold; a partial
    (multiple, level, faster) rings `faster` times as long as the note."""
    t = _t(dur)
    if slide:
        u = np.clip(t / glide, 0.0, 1.0)
        f = f0 * (f1 / f0) ** (u * u * (3 - 2 * u))
    else:
        f = f1 * (f0 / f1) ** np.exp(-t / glide)
    phase = 2 * np.pi * np.cumsum(f) / SR
    tau = cycles / f1
    after = np.maximum(t - attack, 0.0)
    x = np.sin(phase) * np.exp(-after / tau)
    for k, level, faster in partials:
        x += level * np.sin(k * phase) * np.exp(-after / (tau * faster))
    n = max(1, min(len(t), int(SR * attack)))
    x[:n] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(n) / n)
    return _close(x) * gain


def breath(dur, f0, f1, peak=0.5, q=1.4, gain=1.0):
    """Noise through a band that sweeps from f0 to f1, swelling to `peak`
    (a share of its length) and fading: the air a thing moves."""
    n = int(SR * dur)
    white = rng.standard_normal(n)
    u = np.arange(n) / n
    centre = f0 * (f1 / f0) ** (u * u * (3 - 2 * u))
    out = np.empty(n)
    low = band = 0.0
    damp = 1.0 / q
    for i in range(n):  # a state-variable filter, its centre moving
        g = 2 * np.sin(np.pi * centre[i] / SR)
        low += g * band
        high = white[i] - low - damp * band
        band += g * high
        out[i] = band
    out *= np.where(u < peak, 0.5 - 0.5 * np.cos(np.pi * u / peak), 0.5 + 0.5 * np.cos(np.pi * (u - peak) / (1 - peak)))
    return out / (np.max(np.abs(out)) or 1.0) * gain


def mix(parts):
    n = max(int(SR * delay) + len(x) for delay, x in parts)
    out = np.zeros(n)
    for delay, x in parts:
        i = int(SR * delay)
        out[i:i + len(x)] += x
    return out


def room(x, amount=0.6):
    """The same small room around the cues that have one: two faint echoes."""
    out = np.zeros(len(x) + int(SR * 0.05))
    out[:len(x)] = x
    for delay, level in ((0.023, 0.18), (0.041, 0.08)):
        i = int(SR * delay)
        out[i:i + len(x)] += x * level * amount
    return out


def _lowpass(x, cutoff=2600.0):
    """A gentle second-order roll-off, without phase shift: nothing of the set lives above it."""
    spectrum = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(spectrum / (1 + (f / cutoff) ** 2), len(x))


LOW = ((2, 0.28, 0.7), (3, 0.10, 0.5))  # what a low cue carries for a phone's loudspeaker
FULL = ((2, 0.16, 0.55), (3, 0.04, 0.35))


def _open():
    if FORM == "breath":
        return mix([(0.0, breath(0.36, 360.0, 1000.0, peak=0.6, q=1.8)), (0.02, note(G4, C5, 0.34, attack=0.09, cycles=36, glide=0.22, slide=True, gain=0.2))])
    if FORM == "two":
        return mix([(0.0, note(G4 * 0.97, G4, 0.24, attack=0.012, cycles=30, partials=FULL)), (0.10, note(D5 * 0.97, D5, 0.30, attack=0.012, cycles=46, partials=FULL, gain=0.9))])
    return mix([(0.0, note(G4, C5, 0.40, attack=0.06, cycles=40, glide=0.20, slide=True, partials=LOW)), (0.0, breath(0.34, 500.0, 1100.0, peak=0.5, gain=0.10))])


def _shut():
    if FORM == "breath":
        return mix([(0.0, breath(0.32, 950.0, 340.0, peak=0.3, q=1.8)), (0.0, note(C5, G4, 0.30, attack=0.05, cycles=28, glide=0.20, slide=True, gain=0.2))])
    if FORM == "two":
        return mix([(0.0, note(D5 * 1.03, D5, 0.22, attack=0.012, cycles=34, partials=FULL, gain=0.9)), (0.10, note(G4 * 1.03, G4, 0.30, attack=0.012, cycles=30, partials=LOW))])
    return mix([(0.0, note(C5, G4, 0.34, attack=0.035, cycles=30, glide=0.18, slide=True, partials=LOW)), (0.0, breath(0.30, 1000.0, 450.0, peak=0.3, gain=0.10))])


def _voices():
    return {
        # The dot: a bubble that rises a third as it rings; erased, it falls and sits lower.
        "dot_fill": lambda: room(note(C5, E5, 0.18, attack=0.016, cycles=28, glide=0.045, partials=FULL)),
        "dot_erase": lambda: room(note(C5, G4, 0.19, attack=0.016, cycles=19, glide=0.050, partials=LOW)),
        "tracker_open": lambda: room(_open()),
        "tracker_close": lambda: room(_shut()),
        "dialog_open": lambda: room(note(A4, D5, 0.18, attack=0.018, cycles=26, glide=0.045, partials=FULL)),
        "dialog_close": lambda: room(note(D5, A4, 0.18, attack=0.016, cycles=19, glide=0.045, partials=LOW)),
        # Created: do, sol, and the do above, each softer than the last.
        "tracker_create": lambda: room(mix([
            (0.00, note(C5 * 0.96, C5, 0.42, attack=0.014, cycles=60, partials=FULL)),
            (0.11, note(G5 * 0.96, G5, 0.40, attack=0.014, cycles=78, partials=((2, 0.08, 0.5),), gain=0.8)),
            (0.23, note(C6 * 0.97, C6, 0.42, attack=0.016, cycles=110, partials=((2, 0.04, 0.4),), gain=0.5)),
        ])),
        "legend_add": lambda: room(mix([
            (0.00, note(E5 * 0.96, E5, 0.30, attack=0.014, cycles=52, partials=FULL)),
            (0.08, note(A5 * 0.97, A5, 0.34, attack=0.014, cycles=75, partials=((2, 0.06, 0.45),), gain=0.6)),
        ])),
        "step_next": lambda: note(E5, G5, 0.080, attack=0.010, cycles=17, glide=0.025, partials=((2, 0.10, 0.5),)),
        "step_prev": lambda: note(G5, E5, 0.080, attack=0.010, cycles=15, glide=0.025, partials=((2, 0.10, 0.5),)),
        # The plain button, the most frequent: the smallest and the quietest.
        "press": lambda: note(E5 * 0.92, E5, 0.065, attack=0.009, cycles=9, glide=0.016, partials=((2, 0.08, 0.5),)),
        "panel_open": lambda: room(note(G4, A4, 0.20, attack=0.020, cycles=22, glide=0.050, partials=LOW)),
        "panel_close": lambda: room(note(A4, G4, 0.20, attack=0.018, cycles=17, glide=0.050, partials=LOW)),
        "drag_pick": lambda: room(note(A4, C5, 0.16, attack=0.014, cycles=21, glide=0.035, partials=FULL)),
        "drag_hover": lambda: note(G5 * 0.95, G5, 0.045, attack=0.007, cycles=8, glide=0.012, partials=()),
        "drag_drop": lambda: room(note(C5, A4, 0.18, attack=0.012, cycles=19, glide=0.040, partials=LOW)),
        "select": lambda: note(D5, E5, 0.090, attack=0.011, cycles=17, glide=0.028, partials=((2, 0.12, 0.5),)),
        # A whole tracker goes: the erase's fall, lower and heavier.
        "tracker_delete": lambda: room(note(A4, E4, 0.27, attack=0.016, cycles=17, glide=0.070, partials=((2, 0.35, 0.7), (3, 0.15, 0.5), (4, 0.05, 0.4)))),
    }


def render():
    out = {}
    for name, make in _voices().items():
        global rng
        rng = np.random.default_rng(sum(ord(ch) for ch in name) * 7919 + 11)
        out[name] = _lowpass(make())
    return out
