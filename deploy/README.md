# Deploy the Myanmar TTS backend

Image: `smartburme/myanmar-tts:latest` (linux/amd64, ~350 MB on disk).

## Quickest path (any Ubuntu box, 5 commands)

```sh
curl -fsSL https://raw.githubusercontent.com/amkyawdev/mm-tts-app/main/deploy/deploy.sh | bash
```

The script installs Docker, pulls the image, runs it with a persistent volume for
the voice packs, waits for `/health`, then starts a **temporary Cloudflare Tunnel**
so you get an `https://….trycloudflare.com` URL immediately.

Copy that URL into the Space:

```
https://amkyawdev-myanmar-tts.static.hf.space/index.html?api=https://xxx.trycloudflare.com
```

## Permanent HTTPS with a named tunnel

```sh
cloudflared tunnel login
cloudflared tunnel create myanmar-tts
cloudflared tunnel route dns myanmar-tts tts.example.com
cp docker-compose.yml .env-example   # then edit
docker compose up -d
```

`.env`:

```
TUNNEL_TOKEN=<token from `cloudflared tunnel token myanmar-tts`>
NARA_THREADS=2
```

## Sizing

| | |
| --- | --- |
| RAM | 1 GB minimum, **2 GB recommended** (encoder 78 MB + decoder 112 MB + activations) |
| CPU | 2 vCPU → ~1 s of audio per 0.3 s of compute |
| Disk | 1 GB (image) + 0.2–0.8 GB per voice cached under `/data/voices` |
| Ports | only 7860 locally; no inbound ports needed with Cloudflare Tunnel |

## Verify

```sh
curl localhost:7860/health
curl -X POST localhost:7860/v1/audio/speech \
  -H 'Content-Type: application/json' \
  -d '{"input":"မင်္ဂလာပါ။","voice":"shoon"}' -o speech.wav
```

## ARM (Oracle Ampere)

The published image is `linux/amd64`. On ARM either run it through emulation
(`--platform linux/amd64`, slow) or build natively on the box:

```sh
git clone https://github.com/amkyawdev/mm-tts-app.git && cd mm-tts-app/space/docker
docker build -t smartburme/myanmar-tts:arm64 .
docker run -d -p 7860:7860 -v nara-voices:/data smartburme/myanmar-tts:arm64
```
