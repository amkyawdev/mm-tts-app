"""Myanmar TTS — Nara Mini v1 on CPU, served as a web page + REST API."""
from __future__ import annotations

import io
import os
import re
import threading
import time
import wave
import zipfile

import numpy as np
from fastapi import FastAPI, File, HTTPException, Query, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import HTMLResponse, Response
from pydantic import BaseModel

from nara_engine import NaraEngine, VOICE_LABELS, VOICES, ensure_voices, voice_ready

VOICES_DIR = os.environ.get("NARA_VOICES_DIR", "/data/voices")
THREADS = int(os.environ.get("NARA_THREADS", "2"))
REPO = os.environ.get("NARA_REPO", "amkyawdev/nara-mini-v1-voices")

app = FastAPI(title="Myanmar TTS", version="1.0.0")
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

_lock = threading.Lock()
_engine: NaraEngine | None = None
_state = {"downloading": None, "error": None, "ready_at": None}


def download_all() -> None:
    for voice in VOICES:
        if voice_ready(VOICES_DIR, voice):
            continue
        _state["downloading"] = voice
        try:
            ensure_voices(VOICES_DIR, [voice], repo=REPO)
        except Exception as exc:  # noqa: BLE001
            _state["error"] = f"{voice}: {exc}"
        finally:
            _state["downloading"] = None
    _state["ready_at"] = time.time()


def engine_for(voice: str) -> NaraEngine:
    global _engine
    with _lock:
        if _engine is not None and _engine.voice == voice:
            return _engine
        if not voice_ready(VOICES_DIR, voice):
            ensure_voices(VOICES_DIR, [voice], repo=REPO)
        if _engine is not None:
            _engine.close()
        _engine = NaraEngine(VOICES_DIR, voice=voice, threads=THREADS)
        return _engine


def wav_response(samples: np.ndarray, rate: int = 24000) -> Response:
    buffer = io.BytesIO()
    with wave.open(buffer, "wb") as out:
        out.setparams((1, 2, rate, 0, "NONE", "not compressed"))
        out.writeframes((np.clip(samples, -1, 1) * 32767).astype("<i2").tobytes())
    return Response(
        content=buffer.getvalue(),
        media_type="audio/wav",
        headers={"Cache-Control": "no-store", "Content-Disposition": 'inline; filename="speech.wav"'},
    )


SENTENCE_SPLIT = re.compile(r"(?<=[။!?…])\s*")


def split_cues(text: str, limit: int = 160) -> list[str]:
    """Sentence-ish cues, further split so each stays speakable."""
    cues: list[str] = []
    for sentence in SENTENCE_SPLIT.split(text):
        sentence = sentence.strip()
        if not sentence:
            continue
        while len(sentence) > limit:
            cut = sentence.rfind(" ", 0, limit)
            cut = cut if cut > 0 else limit
            cues.append(sentence[:cut].strip())
            sentence = sentence[cut:].strip()
        if sentence:
            cues.append(sentence)
    return signals(cues)


def signals(cues: list[str]) -> list[str]:
    return [c for c in cues if c.strip()]


def srt_timestamp(seconds: float) -> str:
    if seconds < 0:
        seconds = 0.0
    total_ms = int(round(seconds * 1000))
    hours, rem = divmod(total_ms, 3_600_000)
    minutes, rem = divmod(rem, 60_000)
    secs, ms = divmod(rem, 1000)
    return f"{hours:02d}:{minutes:02d}:{secs:02d},{ms:03d}"


def build_srt(segments: list[tuple[float, float, str]]) -> str:
    blocks = []
    for index, (start, end, text) in enumerate(segments, start=1):
        blocks.append(f"{index}\n{srt_timestamp(start)} --> {srt_timestamp(end)}\n{text}\n")
    return "\n".join(blocks)


def synth_cues(cues: list[str], voice: str, speed: float, gap_ms: int) -> tuple[np.ndarray, list[tuple[float, float, str]]]:
    tts = engine_for(voice)
    parts: list[np.ndarray] = []
    segments: list[tuple[float, float, str]] = []
    cursor = 0.0
    gap = np.zeros(int(24000 * gap_ms / 1000), dtype=np.float32)
    for cue in cues:
        audio = tts.synthesize(cue, speed=float(speed or 1.0))
        start = cursor
        end = start + len(audio) / 24000
        segments.append((start, end, cue))
        parts.append(audio)
        cursor = end
        if gap_ms:
            parts.append(gap)
            cursor += gap_ms / 1000
    if not parts:
        raise ValueError("nothing to speak")
    return np.concatenate(parts), segments


def zip_response(audio: np.ndarray, srt_text: str, base: str = "speech") -> Response:
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w", zipfile.ZIP_DEFLATED) as bundle:
        wav = io.BytesIO()
        with wave.open(wav, "wb") as out:
            out.setparams((1, 2, 24000, 0, "NONE", "not compressed"))
            out.writeframes((np.clip(audio, -1, 1) * 32767).astype("<i2").tobytes())
        bundle.writestr(f"{base}.wav", wav.getvalue())
        bundle.writestr(f"{base}.srt", srt_text)
    return Response(
        content=buffer.getvalue(),
        media_type="application/zip",
        headers={"Content-Disposition": f'attachment; filename="{base}.zip"'},
    )


def parse_srt(raw: str) -> list[str]:
    cues = []
    for block in re.split(r"\n\s*\n", raw.replace("\r\n", "\n").replace("\r", "\n")):
        lines = [line for line in block.split("\n") if line.strip()]
        if not lines:
            continue
        if "-->" in lines[0]:
            body = lines[1:]
        elif len(lines) > 1 and "-->" in lines[1]:
            body = lines[2:]
        else:
            continue
        text = " ".join(re.sub(r"<[^>]+>", "", line).strip() for line in body).strip()
        if text:
            cues.append(text)
    return cues


class SpeechRequest(BaseModel):
    input: str
    voice: str = "shoon"
    speed: float = 1.0
    response_format: str = "wav"


class CuesRequest(BaseModel):
    cues: list[str]
    voice: str = "shoon"
    speed: float = 1.0
    gap_ms: int = 180


@app.on_event("startup")
def _startup() -> None:
    os.makedirs(VOICES_DIR, exist_ok=True)
    threading.Thread(target=download_all, daemon=True).start()


@app.get("/health")
def health() -> dict:
    ready = [v for v in VOICES if voice_ready(VOICES_DIR, v)]
    return {
        "status": "ok" if ready else "warming",
        "voices_ready": ready,
        "downloading": _state["downloading"],
        "error": _state["error"],
        "threads": THREADS,
    }


@app.get("/v1/voices")
def voices() -> dict:
    return {
        "voices": [
            {"id": v, "name": VOICE_LABELS[v], "ready": voice_ready(VOICES_DIR, v)} for v in VOICES
        ],
        "sample_rate": 24000,
    }


@app.post("/v1/audio/speech")
def speech(body: SpeechRequest) -> Response:
    text = body.input.strip()
    if not text:
        raise HTTPException(status_code=400, detail="input is required")
    if body.voice not in VOICES:
        raise HTTPException(status_code=400, detail=f"unknown voice '{body.voice}'")
    if len(text) > 2000:
        raise HTTPException(status_code=413, detail="input too long (max 2000 characters)")
    try:
        tts = engine_for(body.voice)
        samples = tts.synthesize(text, speed=float(body.speed or 1.0))
    except Exception as exc:  # noqa: BLE001
        raise HTTPException(status_code=500, detail=str(exc)) from exc
    if body.response_format == "srt":
        cues = split_cues(text)
        _, segments = synth_cues(cues, body.voice, body.speed, 180)
        return Response(build_srt(segments), media_type="application/x-subrip")
    if body.response_format == "json":
        import json

        payload = {
            "voice": body.voice,
            "sample_rate": 24000,
            "duration": round(len(samples) / 24000, 3),
            "phonemes": tts.phonemes(text),
        }
        return Response(json.dumps(payload, ensure_ascii=False), media_type="application/json")
    return wav_response(samples)


@app.post("/v1/audio/srt")
def audio_with_srt(body: CuesRequest) -> Response:
    """Synthesize cues and return a zip containing speech.wav + speech.srt."""
    cues = signals(body.cues) or []
    if not cues:
        raise HTTPException(status_code=400, detail="cues are required")
    if body.voice not in VOICES:
        raise HTTPException(status_code=400, detail=f"unknown voice '{body.voice}'")
    try:
        audio, segments = synth_cues(cues, body.voice, body.speed, body.gap_ms)
    except Exception as exc:  # noqa: BLE001
        raise HTTPException(status_code=500, detail=str(exc)) from exc
    return zip_response(audio, build_srt(segments), "myanmar_tts")


@app.post("/v1/srt/dub")
async def dub_srt(
    file: UploadFile = File(...),
    voice: str = Query("shoon"),
    speed: float = Query(1.0),
    gap_ms: int = Query(180),
) -> Response:
    """Upload a .srt, get back a zip with the dubbed speech.wav and re-timed .srt."""
    if voice not in VOICES:
        raise HTTPException(status_code=400, detail=f"unknown voice '{voice}'")
    raw = (await file.read()).decode("utf-8", errors="ignore")
    cues = parse_srt(raw)
    if not cues:
        raise HTTPException(status_code=400, detail="no cues found in the uploaded file")
    try:
        audio, segments = synth_cues(cues, voice, speed, gap_ms)
    except Exception as exc:  # noqa: BLE001
        raise HTTPException(status_code=500, detail=str(exc)) from exc
    return zip_response(audio, build_srt(segments), "dubbed")


@app.get("/v1/audio/speech")
def speech_get(
    text: str = Query(..., min_length=1, max_length=2000),
    voice: str = Query("shoon"),
    speed: float = Query(1.0, ge=0.5, le=2.0),
) -> Response:
    return speech(SpeechRequest(input=text, voice=voice, speed=speed))


STUDIO_HTML = """<!doctype html>
<html lang="my"><head><meta charset="utf-8">
<title>Myanmar TTS</title>
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>
:root{color-scheme:dark}
*{box-sizing:border-box}
body{margin:0;min-height:100vh;background:#07070c;color:#f2f0fa;
     font:15px/1.65 system-ui,-apple-system,'Noto Sans Myanmar',sans-serif;
     display:flex;justify-content:center;align-items:flex-start;padding:28px 18px}
.wrap{width:100%;max-width:760px}
.brand{display:flex;align-items:center;gap:12px;margin-bottom:22px}
.logo{width:44px;height:44px;border-radius:13px;background:linear-gradient(135deg,#8b5cf6,#22d3ee);
      display:grid;place-items:center;font-size:22px}
h1{font-size:19px;margin:0;letter-spacing:.3px}
.sub{color:#8c89a6;font-size:12px;margin-top:2px}
.card{background:#111119;border:1px solid #262636;border-radius:20px;padding:18px;
      box-shadow:0 18px 40px #0006}
textarea{width:100%;min-height:150px;background:#07070c;color:#f2f0fa;border:1px solid #2c2c44;
         border-radius:14px;padding:14px;font:15px/1.7 inherit;resize:vertical}
textarea:focus{outline:2px solid #8b5cf6aa}
.row{display:flex;gap:10px;flex-wrap:wrap;align-items:center;margin-top:14px}
select,input[type=range]{background:#191926;color:#f2f0fa;border:1px solid #33334d;
                         border-radius:12px;padding:10px 12px;font-size:14px}
button{border:0;border-radius:14px;padding:13px 20px;font-weight:800;font-size:14px;
       cursor:pointer;background:linear-gradient(135deg,#8b5cf6,#22d3ee);color:#07070c}
button:disabled{opacity:.45;cursor:default}
.ghost{background:#191926;color:#22d3ee;font-weight:600}
.file{display:inline-block;border-radius:14px;padding:13px 20px;font-size:14px;cursor:pointer}
audio{width:100%;margin-top:16px}
.meta{color:#8c89a6;font-size:12px;margin-top:8px;min-height:18px}
.key{color:#22d3ee}
code{background:#191926;border:1px solid #262636;border-radius:6px;padding:2px 6px;font-size:12.5px}
pre{background:#07070c;border:1px solid #262636;border-radius:12px;padding:12px;overflow:auto;
    font-size:12px;line-height:1.6}
.err{color:#fb7185}
</style></head><body><div class="wrap">
<div class="brand">
  <div class="logo">🎙️</div>
  <div><h1>Myanmar TTS</h1><div class="sub">Nara Mini v1 · 24 kHz · runs on CPU</div></div>
</div>

<div class="card">
  <textarea id="text">မင်္ဂလာပါ။ ဒီအသံက နားထောင်ကောင်းပါတယ်။</textarea>
  <div class="row">
    <select id="voice"></select>
    <input id="speed" type="range" min="0.6" max="1.6" step="0.1" value="1">
    <span id="speedLabel" style="color:#8c89a6;font-size:12px">1.0×</span>
    <div style="flex:1"></div>
    <button id="go">Generate speech</button>
  </div>
  <audio id="player" controls></audio>
  <div class="row" style="margin-top:12px">
    <button class="ghost" id="srtBtn">⬇ Download .srt</button>
    <label class="ghost file">📂 .srt တင် → dub
      <input id="srtFile" type="file" accept=".srt,.txt" hidden>
    </label>
    <div style="flex:1"></div>
    <span id="meta" class="meta" style="margin:0"></span>
  </div>
</div>

<div class="card" style="margin-top:16px">
  <div style="font-size:11px;letter-spacing:1.4px;color:#8c89a6;font-weight:700">REST API</div>
  <pre>curl -X POST <span class="key">/v1/audio/speech</span> \\
  -H 'Content-Type: application/json' \\
  -d '{"input":"မင်္ဂလာပါ။","voice":"shoon","speed":1.0}' \\
  -o speech.wav

GET <span class="key">/v1/voices</span>     voice list
GET <span class="key">/health</span>       readiness</pre>
</div>
</div>
<script>
const $ = (id) => document.getElementById(id);
let ready = [];

async function loadVoices() {
  try {
    const r = await fetch('/v1/voices');
    const data = await r.json();
    $('voice').innerHTML = data.voices
      .map(v => `<option value="${v.id}">${v.name}${v.ready ? '' : ' (downloads on first use)'}</option>`)
      .join('');
  } catch (e) { $('meta').textContent = 'voice list failed: ' + e; }
}

$('speed').addEventListener('input', (e) => {
  $('speedLabel').textContent = Number(e.target.value).toFixed(1) + '×';
});

$('go').addEventListener('click', async () => {
  const text = $('text').value.trim();
  if (!text) return;
  $('go').disabled = true;
  const started = Date.now();
  $('meta').className = 'meta';
  $('meta').textContent = 'generating… (first request downloads the voice)';
  try {
    const r = await fetch('/v1/audio/speech', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        input: text,
        voice: $('voice').value,
        speed: Number($('speed').value),
      }),
    });
    if (!r.ok) throw new Error((await r.json()).detail || r.statusText);
    const blob = await r.blob();
    $('player').src = URL.createObjectURL(blob);
    $('player').play();
    $('meta').textContent = `${(blob.size / 1024).toFixed(0)} KB · ${Date.now() - started} ms`;
  } catch (e) {
    $('meta').className = 'meta err';
    $('meta').textContent = 'error: ' + e.message;
  } finally {
    $('go').disabled = false;
  }
});

function download(blob, name) {
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = name;
  a.click();
  URL.revokeObjectURL(a.href);
}

$('srtBtn').addEventListener('click', async () => {
  const text = $('text').value.trim();
  if (!text) return;
  $('meta').textContent = 'timing…';
  try {
    const r = await fetch('/v1/audio/speech', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        input: text,
        voice: $('voice').value,
        speed: Number($('speed').value),
        response_format: 'srt',
      }),
    });
    if (!r.ok) throw new Error((await r.json()).detail || r.statusText);
    download(await r.blob(), 'myanmar_tts.srt');
    $('meta').textContent = '.srt downloaded';
  } catch (e) {
    $('meta').className = 'meta err';
    $('meta').textContent = 'error: ' + e.message;
  }
});

$('srtFile').addEventListener('change', async (e) => {
  const file = e.target.files && e.target.files[0];
  if (!file) return;
  $('meta').className = 'meta';
  $('meta').textContent = 'dubbing ' + file.name + '…';
  const form = new FormData();
  form.append('file', file);
  try {
    const r = await fetch(
      `/v1/srt/dub?voice=${$('voice').value}&speed=${$('speed').value}`, { method: 'POST', body: form });
    if (!r.ok) throw new Error((await r.json()).detail || r.statusText);
    download(await r.blob(), 'dubbed.zip');
    $('meta').textContent = 'zip downloaded (wav + srt)';
  } catch (err) {
    $('meta').className = 'meta err';
    $('meta').textContent = 'error: ' + err.message;
  } finally {
    e.target.value = '';
  }
});

loadVoices();
</script></body></html>"""


@app.get("/", response_class=HTMLResponse)
def studio() -> str:
    return STUDIO_HTML
