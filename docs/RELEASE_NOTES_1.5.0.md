# Myanmar TTS App 1.5.0 — server mode + deploy kit

## Server mode (off-device inference)

⚙ → **SERVER MODE**: paste a backend URL (e.g. your Docker host behind a
Cloudflare Tunnel), flip the switch, press **Test**.

- On = the app calls `POST /v1/audio/speech` and plays the returned WAV.
- If the server fails, it **falls back to on-device** synthesis automatically and
  shows a notice — so the app never becomes unusable.
- Off = fully on-device (unchanged).
- The URL is stored in app preferences.

## Deploy kit

`deploy/` in the repository:

| file | purpose |
| --- | --- |
| `deploy.sh` | installs Docker, pulls `smartburme/myanmar-tts`, starts it with a persistent volume, waits for `/health`, then opens a temporary Cloudflare Tunnel |
| `docker-compose.yml` | `nara` + `cloudflared` services, named volume for voice packs, healthcheck |
| `README.md` | sizing, verification, ARM notes |

Container image (Docker Hub): `smartburme/myanmar-tts:1.0.0` / `:latest`
— python:3.11-slim + onnxruntime 1.32 + FastAPI, `CMD uvicorn app:app` on 7860,
100.5 MB compressed.

## Install

```sh
adb install -r myanmar-tts-1.5.0-arm64-v8a.apk
```

## Notes

- Server mode needs an HTTPS URL when the Space page is the caller (mixed
  content); the app itself accepts plain HTTP too.
- Server mode does not need a local voice pack — the switch works on a fresh
  install.
