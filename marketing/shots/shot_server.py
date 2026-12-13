"""Takes a simulator screenshot, or records its screen, when a test asks.

    python3 marketing/shots/shot_server.py <simulator id> <out dir> <port> [<display>]

GET /shot?name=<name> -> xcrun simctl io <simulator> screenshot <out dir>/<name>.png,
then 200 (500 with simctl's error). <display> picks one screen of a device
with two (the iPhone Duo: see simctl io <simulator> enumerate). The test waits for the answer, so the
screen does not move while it is taken.

For the promo videos (marketing/shots/run-clips.zsh), one recording at a time:
GET /rec/start?name=<name> -> xcrun simctl io <simulator> recordVideo <out dir>/<name>.mov,
    200 once simctl says it records (409 while another one runs).
GET /mark?label=<l>&x=<px>&y=<px>&sound=<cue> -> notes a gesture: its instant
    (seconds since the recording started), where on the screen (video
    pixels) and the app's sound that goes with it. 409 without a recording.
GET /rec/stop -> ends the recording as Ctrl-C does (the file gets its
    index), writes the gestures to <out dir>/<name>.json, 200; 500 and no
    journal when simctl does not end (the file has no index).
Anything else: 404.
The video has no sound and no trace of the touches: the journal is what
lets the renderer lay the sounds where the screen changes.
"""
import json
import os
import re
import signal
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

device, outdir, port = sys.argv[1], sys.argv[2], int(sys.argv[3])
display = ['--display=' + sys.argv[4]] if len(sys.argv) > 4 else []
os.makedirs(outdir, exist_ok=True)

lock = threading.Lock()
rec = None  # {'name', 'proc', 't0', 'marks'} while a recording runs
STARTS_WITHIN, ENDS_WITHIN = 20, 30  # seconds simctl is given to start a recording, and to end one


def clean(value, default):
    return re.sub(r'[^A-Za-z0-9_.-]', '_', (value or [default])[0])


def start(name):
    """Starts a recording; returns once simctl has said so (or its error)."""
    global rec
    path = os.path.join(outdir, name + '.mov')
    proc = subprocess.Popen(['xcrun', 'simctl', 'io', device, 'recordVideo', *display, '--codec=h264', '--force', path],
                            stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
    said, started = [], threading.Event()

    def listen():
        # simctl keeps talking on stderr: all of it is read, so it never blocks.
        for line in proc.stderr:
            said.append(line)
            if 'Recording started' in line:
                started.t0 = time.monotonic()
                started.set()

    reader = threading.Thread(target=listen, daemon=True)
    reader.start()
    # simctl says so within a second or two, or ends with its error; it is
    # not waited for without end (the lock is held meanwhile).
    for _ in range(STARTS_WITHIN * 10):
        if started.wait(0.1) or proc.poll() is not None:
            break
    if started.is_set():
        rec = {'name': name, 'proc': proc, 't0': started.t0, 'marks': []}
        return None
    if proc.poll() is None:
        proc.kill()
    proc.wait()
    reader.join(2)
    return ''.join(said) or f'simctl did not start recording within {STARTS_WITHIN} s'


def stop():
    """Ends the running recording and writes its journal: (the journal's
    path, None), or (None, what went wrong) — a recording simctl did not end
    has no index, and gets no journal to pass for a whole one."""
    global rec
    r, rec = rec, None
    r['proc'].send_signal(signal.SIGINT)
    try:
        r['proc'].wait(timeout=ENDS_WITHIN)
    except subprocess.TimeoutExpired:
        r['proc'].kill()
        r['proc'].wait()
        return None, f"simctl did not end {r['name']}.mov within {ENDS_WITHIN} s: the file is not whole"
    path = os.path.join(outdir, r['name'] + '.json')
    with open(path, 'w') as f:
        json.dump({'name': r['name'], 'marks': r['marks']}, f, indent=1)
    return path, None


class Shot(BaseHTTPRequestHandler):
    def answer(self, code, body=b'ok'):
        self.send_response(code)
        self.end_headers()
        self.wfile.write(body if isinstance(body, bytes) else body.encode())

    def do_GET(self):
        url = urlparse(self.path)
        q = parse_qs(url.query)
        if url.path == '/rec/start':
            with lock:
                if rec:
                    return self.answer(409, 'a recording runs already: ' + rec['name'])
                name = clean(q.get('name'), 'clip')
                error = start(name)
            print('rec start', name, error or 'ok', flush=True)
            return self.answer(500 if error else 200, error or 'ok')
        if url.path == '/mark':
            now = time.monotonic()
            with lock:
                if not rec:
                    return self.answer(409, 'no recording')
                mark = {'t': round(now - rec['t0'], 3), 'label': clean(q.get('label'), 'mark'),
                        'x': round(float((q.get('x') or ['0'])[0])), 'y': round(float((q.get('y') or ['0'])[0])),
                        'sound': clean(q.get('sound'), '')}
                rec['marks'].append(mark)
            print('mark', mark, flush=True)
            return self.answer(200)
        if url.path == '/rec/stop':
            with lock:
                if not rec:
                    return self.answer(409, 'no recording')
                path, error = stop()
            print('rec stop', path or error, flush=True)
            return self.answer(500 if error else 200, error or 'ok')
        if url.path != '/shot':
            return self.answer(404, 'no such request: ' + url.path)
        name = clean(q.get('name'), 'shot')
        r = subprocess.run(['xcrun', 'simctl', 'io', device, 'screenshot', *display, os.path.join(outdir, name + '.png')], capture_output=True)
        self.answer(200 if r.returncode == 0 else 500, b'ok' if r.returncode == 0 else r.stderr)
        print('shot', name, r.returncode, flush=True)

    def log_message(self, *a):
        pass


def ended(*_):
    # A recording killed with the server would lose its index: end it first.
    with lock:
        if rec:
            stop()
    os._exit(0)


signal.signal(signal.SIGTERM, ended)
signal.signal(signal.SIGINT, ended)
ThreadingHTTPServer(('127.0.0.1', port), Shot).serve_forever()
