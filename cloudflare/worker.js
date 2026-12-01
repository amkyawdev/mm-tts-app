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
