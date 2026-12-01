/**
 * Myanmar TTS — Cloudflare Worker proxy
 * ------------------------------------------------------------
 * Worker ကိုယ်တိုင် မော်ဒယ် run လို့မရပါ (isolate memory 128 MB vs model 190 MB)။
 * ဒါကြောင့် ဒီ Worker က Docker backend ဆီ request ကို ပို့ပေးတဲ့ proxy ပါ။
 *
 * ပြောင်းရန်: အောက်က BACKEND ကို သင့် backend URL နဲ့ အစားထိုးပါ။
 *   ဥပမာ  https://xxxx.trycloudflare.com   (VPS + Cloudflare Tunnel)
 *          http://203.0.113.10:7860          (VPS တိုက်ရိုက်)
 *
 * Endpoints (backend အတိုင်း):
 *   GET  /health
 *   GET  /v1/voices
 *   POST /v1/audio/speech     {"input","voice","speed","response_format"}
 *   GET  /v1/audio/speech?text=…&voice=shoon
 *   POST /v1/audio/srt        {"cues":[…]}  -> zip(wav+srt)
 *   POST /v1/srt/dub          multipart file=@input.srt -> zip(wav+srt)
 */

// ======================= CONFIG =======================
const BACKEND = 'https://work-2-zufmypvivybxfoxn.prod-runtime.all-hands.dev';
const API_KEY = ''; // ထားချင်ရင် ဒီမှာ key ထည့်ပါ (X-Api-Key header လိုမယ်)
// ======================================================

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'Content-Type, X-Api-Key',
  'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
};

const LANDING = `<!doctype html><html lang="my"><head><meta charset="utf-8">
<title>Myanmar TTS API</title><meta name="viewport" content="width=device-width,initial-scale=1">
<style>
body{background:#07070c;color:#f2f0fa;font:15px/1.7 system-ui;padding:28px;max-width:720px;margin:auto}
h1{font-size:19px;margin:0 0 4px}.sub{color:#8c89a6;font-size:12.5px}
pre{background:#111119;border:1px solid #262636;border-radius:12px;padding:14px;overflow:auto;font-size:12.5px}
code{background:#191926;border:1px solid #262636;border-radius:6px;padding:2px 6px}
a{color:#22d3ee}
</style></head><body>
<h1>🎙️ Myanmar TTS API</h1>
<div class="sub">Proxy → Nara Mini v1 backend</div>
<pre>GET  /health
GET  /v1/voices
POST /v1/audio/speech   {"input":"မင်္ဂလာပါ။","voice":"shoon"}
GET  /v1/audio/speech?text=…&amp;voice=shoon
POST /v1/audio/srt      {"cues":["…","…"]}   → zip(wav+srt)
POST /v1/srt/dub        multipart file=@input.srt → zip(wav+srt)</pre>
<p><a href="/health">/health</a> · <a href="/v1/voices">/v1/voices</a></p>
</body></html>`;

function json(body, status = 200) {
  return new Response(JSON.stringify(body, null, 2), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', ...CORS },
  });
}

export default {
  async fetch(request, env) {
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: CORS });
    }

    const url = new URL(request.url);
    const backend = (env.BACKEND || BACKEND || '').replace(/\/+$/, '');
    const key = env.API_KEY || API_KEY;

    if (url.pathname === '/' || url.pathname === '/index.html') {
      return new Response(LANDING, {
        headers: { 'Content-Type': 'text/html; charset=utf-8', ...CORS },
      });
    }

    if (!backend) {
      return json(
        { error: 'BACKEND is not configured', hint: 'set the BACKEND constant in index.js' },
        503,
      );
    }

    if (key && request.headers.get('x-api-key') !== key) {
      return json({ error: 'unauthorized' }, 401);
    }

    const target = backend + url.pathname + url.search;
    const headers = new Headers();
    const contentType = request.headers.get('content-type');
    if (contentType) headers.set('content-type', contentType);
    headers.set('accept', request.headers.get('accept') || '*/*, audio/wav');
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
      return json(
        {
          error: 'backend unreachable',
          detail: String(error),
          backend,
          hint: 'deploy the Docker image and update BACKEND',
        },
        502,
      );
    }

    const response = new Response(upstream.body, upstream);
    for (const [header, value] of Object.entries(CORS)) response.headers.set(header, value);
    response.headers.set('x-proxy-backend', backend);
    return response;
  },
};
