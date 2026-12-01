# Deploy the backend on Northflank

`northflank.json` is a ready-made Northflank template (Infrastructure as Code).

## Option A — paste into the template editor

1. app.northflank.com → **Templates** → **New template**
2. **Code** tab → paste the contents of `northflank.json`
3. **1. Name** → `myanmar-tts`
4. **▶ Run**

It creates the project **Myanmar TTS** and the service **nara**
(`smartburme/myanmar-tts:latest`, port 7860 public, `nf-compute-50` = 0.5 vCPU / 1.25 GB).

## Option B — import from this repository (GitOps)

Once this file is on `main`, point Northflank at the repo and it will read
`northflank.json` from the root.

## After the run

1. Project → **Services** → `nara` → **Networking** → public URL
   `https://nara-xxxx.northflank.app`
2. Verify:
   ```sh
   curl https://nara-xxxx.northflank.app/health
   ```
   The first request downloads the 181 MB voice pack (1–2 min).
3. Point the Cloudflare Worker at it (`cloudflare/index.js`, `const BACKEND = …`)
   and redeploy.

## Notes

* Free Sandbox allows 2 services; this uses one.
* Voice packs live in `/data/voices`. Attach a volume at `/data` to avoid
  re-downloading after a restart.
* If the service restarts with OOM, move to `nf-compute-100` (1 vCPU / 2.5 GB).
