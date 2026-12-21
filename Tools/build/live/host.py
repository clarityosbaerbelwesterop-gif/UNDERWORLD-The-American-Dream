"""Private, single-player RunPod session. Run as the game user behind the HTTPS proxy."""
import asyncio
import hmac
import os
from pathlib import Path
import socket
import time

import tornado.web
import tornado.websocket

ROOT = Path.cwd()
HOST = os.environ['DEMO_HOST']
PIN = (ROOT / 'runtime/pin').read_bytes().strip()
if len(PIN) < 24 or (ROOT / 'runtime/pin').stat().st_mode & 0o077:
    raise RuntimeError('Requires a private access code file')
os.environ.setdefault('DISPLAY', ':61')
os.environ.update(XAUTHORITY=str(ROOT / 'runtime/auth'), XDG_RUNTIME_DIR=str(ROOT / 'runtime'))
PAD = ('127.0.0.1', int(os.getenv('UW_DEMO_PAD_PORT', '19661')))
AUD = b'\x00\x00\x00\x01\x09'
VIDEO = ['ffmpeg', '-nostdin', '-loglevel', 'error', '-f', 'x11grab', '-draw_mouse', '0',
         '-video_size', '1280x720', '-framerate', '60', '-i', os.environ['DISPLAY'],
         '-an', '-c:v', 'libx264', '-threads', '3', '-preset', 'ultrafast', '-tune', 'zerolatency',
         '-profile:v', 'baseline', '-pix_fmt', 'yuv420p', '-crf', '20', '-maxrate', '9M', '-bufsize', '1500k',
         '-g', '60', '-x264-params', 'aud=1:repeat-headers=1:scenecut=0', '-f', 'h264', 'pipe:1']
AUDIO = ['parec', '-d', 'auto_null.monitor', '--format=s16le', '--channels=1', '--rate=24000', '--latency-msec=30']


class Page(tornado.web.RequestHandler):
    def get(self):
        self.set_header('Cache-Control', 'private, no-store')
        self.set_header('Referrer-Policy', 'no-referrer')
        self.set_header('X-Frame-Options', 'DENY')
        self.set_header('X-Robots-Tag', 'noindex, nofollow')
        self.set_header('Content-Security-Policy', "default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; "
                        f"connect-src wss://{HOST}; frame-ancestors 'none'; base-uri 'none'; form-action 'none'")
        js = self.request.path == '/pad.js'
        self.set_header('Content-Type', ('application/javascript' if js else 'text/html') + '; charset=utf-8')
        self.finish((ROOT / ('pad.js' if js else 'index.html')).read_bytes())


class Game(tornado.websocket.WebSocketHandler):
    player = None

    def check_origin(self, origin):
        return origin == 'https://' + HOST

    def open(self):
        self.set_nodelay(True)
        self.tasks = []
        self.pad = None
        self.timeout = asyncio.get_running_loop().call_later(8, self.close, 4001, 'Anmeldung')
        if not self.check_origin(self.request.headers.get('Origin')):
            self.close(4001, 'Anmeldung')

    def on_message(self, msg):
        if not self.pad:
            if not isinstance(msg, str) or not hmac.compare_digest(PIN, msg.encode()):
                self.close(4001, 'Zugangscode')
                return
            if Game.player:
                self.close(4002, 'Belegt')
                return
            self.timeout.cancel()
            Game.player = self
            self.pad = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            self.last = time.monotonic()
            self.write_message('ok')
            self.tasks = [asyncio.create_task(self.media(True)), asyncio.create_task(self.media(False)),
                          asyncio.create_task(self.watch())]
        elif isinstance(msg, bytes) and len(msg) in (1, 8):
            self.last = time.monotonic()
            self.pad.sendto(msg, PAD)

    async def watch(self):
        while True:
            await asyncio.sleep(2)
            if time.monotonic() - self.last > 10:
                self.close(4003, 'Verbindung unterbrochen')
                return

    async def media(self, video):
        proc = await asyncio.create_subprocess_exec(*(VIDEO if video else AUDIO), stdout=asyncio.subprocess.PIPE,
                                                    stdin=asyncio.subprocess.DEVNULL, limit=2**20)
        try:
            if video:
                await proc.stdout.readuntil(AUD)
            while True:
                if video:
                    block = (await proc.stdout.readuntil(AUD))[:-len(AUD)]
                    key = b'\x00\x00\x00\x01\x67' in block
                    data = (b'K' if key else b'V') + AUD + block
                else:
                    data = b'A' + await proc.stdout.readexactly(960)
                await asyncio.wait_for(self.write_message(data, binary=True), timeout=3)
        except (asyncio.IncompleteReadError, asyncio.TimeoutError, tornado.websocket.WebSocketClosedError):
            self.close(4004, 'Übertragung')
        finally:
            if proc.returncode is None:
                proc.kill()
            await proc.communicate()

    def on_close(self):
        self.timeout.cancel()
        if Game.player is self:
            Game.player = None
            self.pad.sendto(b'\0', PAD)
            self.pad.close()
            for task in self.tasks:
                task.cancel()


async def main():
    app = tornado.web.Application([(r'/spielen/?', Page), (r'/pad.js', Page), (r'/spiel', Game)],
                                  websocket_max_message_size=128, websocket_ping_interval=15,
                                  websocket_ping_timeout=10, log_function=lambda request: None)
    app.listen(8888, address='0.0.0.0', max_body_size=1024)
    await asyncio.Event().wait()


if __name__ == '__main__':
    asyncio.run(main())
