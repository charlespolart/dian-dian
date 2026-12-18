"""A raw recording of the simulator, read frame by frame at a constant rate,
and where on it a gesture shows.

`xcrun simctl io recordVideo` writes a frame only when the screen changes
(a variable rate) and tags the file Display P3. Measured on the app
(2026-12-13): the values in it are the app's sRGB colours as they are
(#FFD43B reads 252, 209, 55), so they are used as sRGB, not converted.
"""
import subprocess

import numpy as np

SIZE = (1206, 2622)   # the iPhone 18 Pro simulator's screen, in pixels
FPS = 60


def probe(path):
    """(width, height) of the recording's picture."""
    out = subprocess.run(['ffprobe', '-v', 'error', '-select_streams', 'v:0', '-show_entries', 'stream=width,height', '-of', 'csv=p=0', path],
                         capture_output=True, text=True, check=True).stdout.strip().strip(',')
    w, h = out.split(',')[:2]
    return int(w), int(h)


def frames(path, fps=FPS):
    """Every frame of the recording at a constant `fps`, as (H, W, 3) uint8
    arrays: a still screen repeats its frame, so frame i is the screen at
    i / fps seconds."""
    w, h = probe(path)
    proc = subprocess.Popen(['ffmpeg', '-v', 'error', '-i', path, '-vf', f'fps={fps},scale=in_color_matrix=bt709:in_range=tv', '-pix_fmt', 'rgb24', '-f', 'rawvideo', '-'],
                            stdout=subprocess.PIPE)
    size = w * h * 3
    try:
        while True:
            raw = proc.stdout.read(size)
            if len(raw) < size:
                break
            yield np.frombuffer(raw, np.uint8).reshape(h, w, 3)
    finally:
        # The reader may stop before the end: ffmpeg is killed, not asked to
        # end (it would flush into the closed pipe and complain).
        proc.kill()
        proc.stdout.close()
        proc.wait()


def patch(frame, x, y, half=10):
    """The mean colour around (x, y): what a gesture there changes."""
    return frame[max(0, y - half):y + half + 1, max(0, x - half):x + half + 1].reshape(-1, 3).mean(axis=0)


def change_time(track, at, label='mark', fps=FPS, before=0.25, within=0.8, threshold=2.5):
    """When the screen changes at a gesture's place: the time, in seconds, of
    the first frame whose patch differs from what it was `before` seconds
    ahead of the gesture noted at `at`. `track` holds one patch per frame.
    A gesture that changed nothing within `within` seconds raises ValueError
    with its label: a tap that did nothing must not get a sound."""
    track = np.asarray(track, dtype=float)
    first = max(0, int(round((at - before) * fps)))
    last = min(len(track) - 1, int(round((at + within) * fps)))
    if first >= len(track):
        raise ValueError(f'{label}: noted at {at} s, after the end of the recording')
    for i in range(first + 1, last + 1):
        if np.abs(track[i] - track[first]).max() > threshold:
            return i / fps
    raise ValueError(f'{label}: nothing changes on screen at its place within {within} s of {at} s')
