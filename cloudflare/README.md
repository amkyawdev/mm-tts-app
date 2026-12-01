# Cloudflare Worker proxy

Thin CORS/HTTPS proxy in front of the Myanmar TTS backend. A Worker cannot run
the model itself (128 MB isolate memory vs. a 190 MB model), so it forwards
requests to the Docker backend and adds:

* permissive CORS (the Space page and browsers can call it)
* optional `X-Api-Key` check (`API_KEY` variable)
* `x-proxy-backend` response header for debugging
* a small landing page at `/`

Live instance: <https://server.burme.workers.dev>

```
GET  /health
GET  /v1/voices
POST /v1/audio/speech        {"input","voice","speed","response_format"}
GET  /v1/audio/speech?text=…&voice=shoon
POST /v1/audio/srt           {"cues":[…]}
POST /v1/srt/dub             multipart file=@input.srt
```

## Deploy with wrangler

```sh
cd cloudflare
npx wrangler deploy
npx wrangler secret put API_KEY        # optional
```

Edit `BACKEND` in `wrangler.toml` (or the dashboard: Workers → server →
Settings → Variables) whenever the backend moves.

## Deploy with the API (no wrangler)

`tools/deploy_worker.py` uploads the script through the Cloudflare API:

```sh
CF_TOKEN=... CF_ACCOUNT=... CF_BACKEND=https://my-backend \
  python3 tools/deploy_worker.py
```
