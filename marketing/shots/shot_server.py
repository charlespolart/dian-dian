"""Takes a simulator screenshot when the store screenshots test asks for one.

    python3 marketing/shots/shot_server.py <simulator id> <out dir> <port> [<display>]

GET /shot?name=<name> -> xcrun simctl io <simulator> screenshot <out dir>/<name>.png,
then 200 (500 with simctl's error). <display> picks one screen of a device
with two (the iPhone Duo: see simctl io <simulator> enumerate). The test waits for the answer, so the
screen does not move while it is taken.
"""
import os
import re
import subprocess
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

device, outdir, port = sys.argv[1], sys.argv[2], int(sys.argv[3])
display = ['--display=' + sys.argv[4]] if len(sys.argv) > 4 else []
os.makedirs(outdir, exist_ok=True)


class Shot(BaseHTTPRequestHandler):
    def do_GET(self):
        q = parse_qs(urlparse(self.path).query)
        name = re.sub(r'[^A-Za-z0-9_.-]', '_', (q.get('name') or ['shot'])[0])
        r = subprocess.run(['xcrun', 'simctl', 'io', device, 'screenshot', *display, os.path.join(outdir, name + '.png')], capture_output=True)
        self.send_response(200 if r.returncode == 0 else 500)
        self.end_headers()
        self.wfile.write(b'ok' if r.returncode == 0 else r.stderr)
        print('shot', name, r.returncode, flush=True)

    def log_message(self, *a):
        pass


ThreadingHTTPServer(('127.0.0.1', port), Shot).serve_forever()
