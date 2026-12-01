#!/usr/bin/env bash
# One-shot deploy for a fresh Ubuntu VPS (Oracle Cloud ARM, Hetzner, DO, ...).
set -euo pipefail

IMAGE="${IMAGE:-smartburme/myanmar-tts:latest}"
PORT="${PORT:-7860}"

echo "==> installing docker (if missing)"
if ! command -v docker >/dev/null 2>&1; then
  curl -fsSL https://get.docker.com | sh
  sudo usermod -aG docker "$USER" || true
fi

echo "==> pulling $IMAGE"
sudo docker pull "$IMAGE"

echo "==> starting container on :$PORT"
sudo docker rm -f nara >/dev/null 2>&1 || true
sudo docker run -d --restart=always --name nara \
  -p "$PORT:7860" -v nara-voices:/data "$IMAGE"

echo "==> waiting for /health"
for i in $(seq 1 30); do
  if curl -fsS "http://127.0.0.1:$PORT/health" >/dev/null 2>&1; then break; fi
  sleep 2
done
curl -s "http://127.0.0.1:$PORT/health" || echo "still warming (first request downloads the voice)"

echo
echo "==> exposing it over HTTPS with a temporary tunnel"
echo "    (Ctrl+C to stop; use a named Cloudflare Tunnel for production)"
sudo docker run --rm --network host cloudflare/cloudflared:latest \
  tunnel --no-autoupdate --url "http://127.0.0.1:$PORT"
