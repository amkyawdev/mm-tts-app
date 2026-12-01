---
title: Myanmar TTS
emoji: 🎙️
colorFrom: indigo
colorTo: blue
sdk: static
pinned: false
license: apache-2.0
short_description: Burmese TTS web UI + REST/SRT API (Nara Mini v1)
---

# Myanmar TTS

Web UI + API contract for **Nara Mini v1** (Kokoro-based Burmese/English TTS,
24 kHz mono). Type text, pick a voice, listen — plus `.srt` upload/dubbing.

> Hugging Face now requires **PRO** to host Gradio/Docker Spaces on the free
> `cpu-basic` tier, so this Space is **static**: it is the client UI and the API
> documentation. The inference server (`docker/`) runs anywhere Docker runs —
> a laptop, a VPS, Render, Fly.io, or this same Space after upgrading to PRO.

## Point the UI at a server

Three ways, in priority order:

1. `?api=https://my-backend` in the URL (also saved to `localStorage`)
2. **API SERVER → Save** in the page (saved to `localStorage`)
3. **`config.json`** in this repo — edit `{"api": "…"}` and the page picks it up
   on the next load (press **Default** to clear a local override)

> A **static** Space has no server runtime, so Space **Secrets are not readable**
> here. Secrets only reach a Docker/Gradio Space container. Because of that the
> backend URL lives in `config.json`; it is public either way (it is an API
> endpoint, not a credential). Put any shared secret in the Worker's `API_KEY`
> variable instead.

## Run the backend

Published image (linux/amd64, ~350 MB on disk):

```sh
docker run -d --restart=always -p 7860:7860 -v /srv/nara:/data \
  smartburme/myanmar-tts:latest
# -> http://localhost:7860
```

Or build it yourself:

```sh
cd docker
docker build -t myanmar-tts .
docker run -p 7860:7860 -v $PWD/data:/data myanmar-tts
```

`docker/` contains the full FastAPI service: `app.py`, `Dockerfile`,
`requirements.txt`, and the `nara_engine` Python package (frontend + ONNX runner).

Weights stream from
[`amkyawdev/nara-mini-v1-voices`](https://huggingface.co/amkyawdev/nara-mini-v1-voices)
into `/data/voices` on first use (181 MB per voice, then cached).

## API

| method | path | body / query | returns |
| --- | --- | --- | --- |
| `GET` | `/` | — | web studio |
| `GET` | `/health` | — | readiness, voices ready |
| `GET` | `/v1/voices` | — | voice list |
| `POST` | `/v1/audio/speech` | `{input, voice, speed, response_format}` | `audio/wav`, `application/json` or `application/x-subrip` |
| `GET` | `/v1/audio/speech` | `?text&voice&speed` | `audio/wav` (for `<audio src>`) |
| `POST` | `/v1/audio/srt` | `{cues:[…], voice, speed, gap_ms}` | `zip{ wav, srt }` |
| `POST` | `/v1/srt/dub` | multipart `file=@input.srt` | `zip{ wav, srt }` |

```sh
curl -X POST http://localhost:7860/v1/audio/speech \
  -H 'Content-Type: application/json' \
  -d '{"input":"မင်္ဂလာပါ။","voice":"shoon"}' -o speech.wav

# text -> .srt with real timings
curl -X POST http://localhost:7860/v1/audio/speech \
  -H 'Content-Type: application/json' \
  -d '{"input":"ပထမစာကြောင်း။ ဒုတိယစာကြောင်း။","response_format":"srt"}' -o speech.srt

# cues -> zip{ wav, srt }
curl -X POST http://localhost:7860/v1/audio/srt \
  -H 'Content-Type: application/json' \
  -d '{"cues":["မင်္ဂလာပါ။","ဒီနေ့ ရန်ကုန်မှာ မိုးရွာနေတယ်။"],"voice":"shoon"}' -o bundle.zip

# upload an .srt -> dubbed zip{ wav, srt }
curl -X POST "http://localhost:7860/v1/srt/dub?voice=thazin" -F "file=@input.srt" -o dubbed.zip
```

Timings are measured from the synthesized audio itself, so the `.srt` matches the
waveform exactly (180 ms between cues, adjustable with `gap_ms`).

## Voices

`shoon` · `thazin` · `ko-banyar` · `htet-myat`

## Related

- App (Android, on-device): [amkyawdev/myanmar-tts-app](https://huggingface.co/amkyawdev/myanmar-tts-app)
- Voice packs: [amkyawdev/nara-mini-v1-voices](https://huggingface.co/amkyawdev/nara-mini-v1-voices)
- Engine source: [amkyawdev/nara-voice-engine](https://huggingface.co/amkyawdev/nara-voice-engine)

## License

Apache-2.0. Uses Nara Mini v1 by Nara contributors (<https://naraaudio.app>),
Kokoro (hexgrad) and VoxCPM2 (OpenBMB). English pronunciations from CMUdict (BSD-2).
