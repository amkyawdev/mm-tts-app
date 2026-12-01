"""Local HTTP API for the Nara speech engine.

POST /v1/audio/speech  {"input": "...", "voice": "shoon", "speed": 1.0}
GET  /v1/voices
GET  /health
GET  /                 minimal browser studio
"""
from __future__ import annotations

import json
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import numpy as np

from .engine import VOICE_LABELS, VOICES, NaraEngine, wav_bytes

STUDIO_HTML = """<!doctype html><html lang="my"><meta charset="utf-8">
<title>Nara Studio</title>
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>
body{background:#0b0b12;color:#e8e6f0;font:15px/1.6 system-ui;margin:0;padding:24px;display:flex;justify-content:center}
.card{width:100%;max-width:720px;background:#14141f;border:1px solid #26263a;border-radius:16px;padding:20px}
h1{font-size:20px;margin:0 0 4px}p.sub{color:#8b88a8;margin:0 0 18px;font-size:13px}
textarea{width:100%;min-height:140px;background:#0b0b12;color:#e8e6f0;border:1px solid #2c2c44;border-radius:10px;padding:12px;font:15px system-ui;resize:vertical}
.row{display:flex;gap:10px;margin-top:12px;flex-wrap:wrap}
select,button{background:#1d1d2e;color:#e8e6f0;border:1px solid #33334d;border-radius:10px;padding:10px 14px;font:14px system-ui}
button.primary{background:linear-gradient(135deg,#7c5cff,#22d3ee);border:0;color:#0b0b12;font-weight:700;flex:1;min-width:160px;cursor:pointer}
button:disabled{opacity:.5}
audio{width:100%;margin-top:16px}
</style>
<h1>Nara Studio</h1><p class="sub">Nara Mini v1 · Myanmar TTS engine · 24 kHz</p>
<div class="card">
<textarea id="t">မင်္ဂလာပါ။ ဒီအသံက နားထောင်ကောင်းပါတယ်။</textarea>
<div class="row">
<select id="v">%VOICES%</select>
<button class="primary" id="go">Generate speech</button>
</div>
<audio id="a" controls></audio>
</div>
<script>
const go=document.getElementById('go'),a=document.getElementById('a');
go.onclick=async()=>{
 go.disabled=true;go.textContent='Generating…';
 try{
  const r=await fetch('/v1/audio/speech',{method:'POST',headers:{'Content-Type':'application/json'},
   body:JSON.stringify({input:document.getElementById('t').value,voice:document.getElementById('v').value})});
  if(!r.ok) throw new Error(await r.text());
  a.src=URL.createObjectURL(await r.blob());a.play();
 }catch(e){alert(e.message)}finally{go.disabled=false;go.textContent='Generate speech'}
};
</script></html>"""


class _Handler(BaseHTTPRequestHandler):
    engine: NaraEngine
    lock = threading.Lock()

    def log_message(self, fmt: str, *args) -> None:
        print(f"{self.address_string()} {fmt % args}", flush=True)

    def _send(self, code: int, body: bytes, ctype: str) -> None:
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(body)

    def _json(self, code: int, payload: dict) -> None:
        self._send(code, json.dumps(payload, ensure_ascii=False).encode(), "application/json; charset=utf-8")

    def do_OPTIONS(self) -> None:
        self.send_response(204)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")
        self.send_header("Access-Control-Allow-Methods", "GET,POST,OPTIONS")
        self.end_headers()

    def do_GET(self) -> None:
        if self.path in ("/", "/index.html"):
            options = "".join(f'<option value="{v}">{VOICE_LABELS[v]}</option>' for v in VOICES)
            self._send(200, STUDIO_HTML.replace("%VOICES%", options).encode(), "text/html; charset=utf-8")
        elif self.path == "/health":
            self._json(200, {"status": "ok", "voice": self.engine.voice})
        elif self.path == "/v1/voices":
            self._json(200, {"voices": [{"id": v, "name": VOICE_LABELS[v]} for v in VOICES]})
        else:
            self._json(404, {"error": "not found"})

    def do_POST(self) -> None:
        if self.path != "/v1/audio/speech":
            self._json(404, {"error": "not found"})
            return
        try:
            length = int(self.headers.get("Content-Length") or 0)
            body = json.loads(self.rfile.read(length) or b"{}")
            text = str(body.get("input") or "").strip()
            if not text:
                self._json(400, {"error": "input is required"})
                return
            voice = str(body.get("voice") or self.engine.voice)
            if voice not in VOICES:
                self._json(400, {"error": f"unknown voice '{voice}'"})
                return
            speed = float(body.get("speed") or 1.0)
            with self.lock:
                if voice != self.engine.voice:
                    self.engine._load(voice)
                samples = self.engine.synthesize(text, speed=speed)
            if str(body.get("response_format") or "wav") == "json":
                self._json(200, {"voice": voice, "sample_rate": 24000,
                                 "duration": len(samples) / 24000, "samples": len(samples)})
                return
            self._send(200, wav_bytes(samples), "audio/wav")
        except Exception as exc:  # noqa: BLE001 - surface engine errors to the client
            self._json(500, {"error": str(exc)})


def serve(voices_dir: str | Path, host: str = "127.0.0.1", port: int = 8000,
          voice: str = "shoon", threads: int = 4) -> None:
    _Handler.engine = NaraEngine(voices_dir, voice=voice, threads=threads)
    httpd = ThreadingHTTPServer((host, port), _Handler)
    print(f"Nara engine listening on http://{host}:{port}  (voice={voice})", flush=True)
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        httpd.server_close()
