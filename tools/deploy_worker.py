"""Deploy the Myanmar TTS proxy Worker to Cloudflare via the API."""
from __future__ import annotations

import json
import os
import urllib.error
import urllib.request
import uuid

TOKEN = os.environ["CF_TOKEN"]
ACCOUNT = os.environ["CF_ACCOUNT"]
SCRIPT = os.environ.get("CF_SCRIPT", "server")
BACKEND = os.environ.get("CF_BACKEND", "https://work-2-zufmypvivybxfoxn.prod-runtime.all-hands.dev")

WORKER = r"""
const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'Content-Type, X-Api-Key',
  'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
};

function json(body, status = 200) {
  return new Response(JSON.stringify(body, null, 2), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', ...CORS },
  });
}

const LANDING = `<!doctype html><html lang="my"><head><meta charset="utf-8">
<title>Myanmar TTS API</title><meta name="viewport" content="width=device-width,initial-scale=1">
<style>body{background:#07070c;color:#f2f0fa;font:15px/1.7 system-ui;padding:28px;max-width:720px;margin:auto}
h1{font-size:19px}code{background:#191926;border:1px solid #262636;border-radius:6px;padding:2px 6px}
pre{background:#111119;border:1px solid #262636;border-radius:12px;padding:14px;overflow:auto;font-size:12.5px}
a{color:#22d3ee}</style></head><body>
<h1>🎙️ Myanmar TTS API</h1>
<p>Proxy in front of a Nara Mini v1 backend.</p>
<pre>GET  /health
GET  /v1/voices
POST /v1/audio/speech   {"input","voice","speed","response_format"}
GET  /v1/audio/speech?text=…&amp;voice=shoon
POST /v1/audio/srt      {"cues":[…]}  → zip(wav+srt)
POST /v1/srt/dub        multipart file=@input.srt → zip(wav+srt)</pre>
<p><a href="/health">/health</a> · <a href="/v1/voices">/v1/voices</a></p>
</body></html>`;

export default {
  async fetch(request, env) {
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: CORS });
    }
    const url = new URL(request.url);

    if (url.pathname === '/' || url.pathname === '/index.html') {
      return new Response(LANDING, {
        headers: { 'Content-Type': 'text/html; charset=utf-8', ...CORS },
      });
    }

    if (!env.BACKEND) {
      return json({ error: 'BACKEND is not configured', hint: 'set the BACKEND variable' }, 503);
    }
    if (env.API_KEY && request.headers.get('x-api-key') !== env.API_KEY) {
      return json({ error: 'unauthorized' }, 401);
    }

    const target = env.BACKEND.replace(/\/+$/, '') + url.pathname + url.search;
    const headers = new Headers();
    const contentType = request.headers.get('content-type');
    if (contentType) headers.set('content-type', contentType);
    headers.set('accept', request.headers.get('accept') || '*/*');
    headers.set('user-agent', 'myanmar-tts-worker');

    let upstream;
    try {
      upstream = await fetch(target, {
        method: request.method,
        headers,
        body: request.method === 'GET' || request.method === 'HEAD' ? undefined : request.body,
        redirect: 'follow',
      });
    } catch (error) {
      return json({ error: 'backend unreachable', detail: String(error), backend: env.BACKEND }, 502);
    }

    const response = new Response(upstream.body, upstream);
    for (const [key, value] of Object.entries(CORS)) response.headers.set(key, value);
    response.headers.set('x-proxy-backend', env.BACKEND);
    return response;
  },
};
"""


def multipart(fields: dict[str, tuple[str, bytes, str]]) -> tuple[bytes, str]:
    boundary = "----nara" + uuid.uuid4().hex
    body = bytearray()
    for name, (filename, data, ctype) in fields.items():
        body += f"--{boundary}\r\n".encode()
        disposition = f'form-data; name="{name}"'
        if filename:
            disposition += f'; filename="{filename}"'
        body += f"Content-Disposition: {disposition}\r\n".encode()
        body += f"Content-Type: {ctype}\r\n\r\n".encode()
        body += data
        body += b"\r\n"
    body += f"--{boundary}--\r\n".encode()
    return bytes(body), f"multipart/form-data; boundary={boundary}"


def main() -> int:
    metadata = {
        "main_module": "worker.js",
        "compatibility_date": "2026-11-01",
        "bindings": [
            {"type": "plain_text", "name": "BACKEND", "text": BACKEND},
        ],
    }
    body, ctype = multipart(
        {
            "metadata": ("", json.dumps(metadata).encode(), "application/json"),
            "worker.js": ("worker.js", WORKER.encode(), "application/javascript+module"),
        }
    )
    url = f"https://api.cloudflare.com/client/v4/accounts/{ACCOUNT}/workers/scripts/{SCRIPT}"
    request = urllib.request.Request(url, data=body, method="PUT")
    request.add_header("Authorization", f"Bearer {TOKEN}")
    request.add_header("Content-Type", ctype)
    try:
        with urllib.request.urlopen(request) as response:
            payload = json.load(response)
    except urllib.error.HTTPError as exc:
        print("deploy failed:", exc.code, exc.read().decode()[:800])
        return 1
    if not payload.get("success"):
        print("deploy failed:", json.dumps(payload.get("errors"))[:800])
        return 1
    print("deployed script:", payload["result"].get("id"), "backend:", BACKEND)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
