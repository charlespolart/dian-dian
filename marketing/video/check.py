"""Is a file a valid master? What the four platforms take without
re-wrapping: 1080x1920, H.264 High, yuv420p, BT.709, a constant 60 frames a
second, AAC at 48 kHz, the index first, and nothing that names a generator: no
such word in the tags ffprobe reads, no provenance box in the file.

    python3 -m marketing.video.check <file.mp4>    (exit 1 with the problems)
"""
import json
import subprocess
import sys

WANTED = {'codec_name': 'h264', 'profile': 'High', 'width': 1080, 'height': 1920, 'pix_fmt': 'yuv420p',
          'r_frame_rate': '60/1', 'avg_frame_rate': '60/1',
          'color_space': 'bt709', 'color_primaries': 'bt709', 'color_transfer': 'bt709', 'color_range': 'tv'}
# Provenance marks a platform would read as « made by AI ».
GENERATOR = ('c2pa', 'jumbf', 'generated', 'synthetic', 'trainedalgorithmicmedia', 'firefly', 'sora', 'runway', 'veo')
PROVENANCE = (b'c2pa', b'jumb')      # the boxes of a C2PA manifest


def check(path):
    """The problems found in the file; none when it is a valid master."""
    r = subprocess.run(['ffprobe', '-v', 'error', '-show_streams', '-show_format', '-of', 'json', path], capture_output=True, text=True)
    if r.returncode:
        return [f'not readable: {r.stderr.strip()}']
    info = json.loads(r.stdout)
    video = [s for s in info['streams'] if s['codec_type'] == 'video']
    audio = [s for s in info['streams'] if s['codec_type'] == 'audio']
    problems = []
    if len(video) != 1 or len(audio) != 1:
        return [f'{len(video)} video and {len(audio)} audio streams, expected one of each']
    for key, value in WANTED.items():
        if video[0].get(key) != value:
            problems.append(f'video {key}: {video[0].get(key)!r}, expected {value!r}')
    a = audio[0]
    if (a.get('codec_name'), a.get('profile'), a.get('sample_rate')) != ('aac', 'LC', '48000'):
        problems.append(f"audio: {a.get('codec_name')} {a.get('profile')} {a.get('sample_rate')} Hz, expected aac LC 48000")
    if abs(float(video[0]['duration']) - float(a['duration'])) > 0.05:
        problems.append(f"picture {video[0]['duration']} s and sound {a['duration']} s differ")
    tags = {**info['format'].get('tags', {}), **video[0].get('tags', {}), **a.get('tags', {})}
    for key, value in tags.items():
        text = f'{key}={value}'.lower()
        if any(word in text for word in GENERATOR):
            problems.append(f'metadata names a generator: {key}={value}')
    with open(path, 'rb') as f:
        data = f.read()
    moov, mdat = data.find(b'moov', 0, 1 << 20), data.find(b'mdat', 0, 1 << 20)
    if moov < 0 or (0 <= mdat < moov):
        problems.append('the index (moov) is not at the start: not written for streaming')
    # A provenance manifest is a box of the file, not a tag ffprobe lists.
    for box in PROVENANCE:
        if box in data:
            problems.append(f'the file carries a provenance box ({box.decode()})')
    return problems


if __name__ == '__main__':
    found = check(sys.argv[1])
    print('\n'.join(found) if found else 'valid master')
    sys.exit(1 if found else 0)
