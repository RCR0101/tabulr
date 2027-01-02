const MAX_BODY = 1_000_000;

export default {
  async fetch(request, env) {
    const origin = request.headers.get('Origin') || '';
    const allowed = (env.ALLOWED_ORIGIN || '').split(',').map(s => s.trim());
    const isLocalhost = /^http:\/\/localhost(:\d+)?$/.test(origin);
    const corsOrigin = (allowed.includes(origin) || isLocalhost) ? origin : allowed[0];

    const corsHeaders = {
      'Access-Control-Allow-Origin': corsOrigin,
      'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type, Authorization',
      'Access-Control-Max-Age': '86400',
      Vary: 'Origin',
    };

    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders });
    }

    const url = new URL(request.url);
    const path = url.pathname;

    if (request.method === 'GET' && path === '/health') {
      return Response.json({ status: 'ok', timestamp: new Date().toISOString() }, { headers: corsHeaders });
    }

    if (request.method !== 'POST') {
      return Response.json({ error: 'Method not allowed' }, { status: 405, headers: corsHeaders });
    }

    // API key authentication for write endpoints (fail closed if unset).
    if (!env.API_KEY) {
      return Response.json({ error: 'Logger API key not configured' }, { status: 503, headers: corsHeaders });
    }
    // The key ships in the app, so anyone can read it. High, because a whole
    // campus can share one address; past it only logs are lost.
    const ip = request.headers.get('CF-Connecting-IP') || '';
    if (env.LIMIT && !(await env.LIMIT.limit({ key: ip })).success) {
      return Response.json({ error: 'Too many requests' }, { status: 429, headers: corsHeaders });
    }

    if (Number(request.headers.get('Content-Length') || 0) > MAX_BODY) {
      return Response.json({ error: 'Payload too large' }, { status: 413, headers: corsHeaders });
    }
    let body;
    try { body = await request.json(); } catch {
      return Response.json({ error: 'Not JSON' }, { status: 400, headers: corsHeaders });
    }
    // The app sends the key in the body, as plain text: a header would make the
    // browser ask permission first, a second request for every batch. Tabs still
    // on an older version send the header.
    const authHeader = request.headers.get('Authorization') || '';
    const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7) : body?.key;
    if (!sameSecret(token, env.API_KEY)) {
      return Response.json({ error: 'Unauthorized' }, { status: 401, headers: corsHeaders });
    }

    if (path === '/perf') {
      return handlePerf(body, env, corsHeaders);
    }

    if (path === '/log') {
      return handleLog(body, env, corsHeaders);
    }

    return Response.json({ error: 'Not found' }, { status: 404, headers: corsHeaders });
  },
};

async function handlePerf(body, env, corsHeaders) {
  try {
    if (!body.metrics || !Array.isArray(body.metrics)) {
      return Response.json({ error: 'Missing or invalid metrics array' }, { status: 400, headers: corsHeaders });
    }

    const raw = JSON.stringify(body);
    if (raw.length > MAX_BODY) {
      return Response.json({ error: 'Payload too large' }, { status: 413, headers: corsHeaders });
    }

    const payload = {
      type: 'performance',
      timestamp: body.timestamp || new Date().toISOString(),
      metrics: body.metrics,
      metadata: body.metadata || {},
      receivedAt: new Date().toISOString(),
    };

    const key = buildKey('perf');
    await env.LOGS_BUCKET.put(key, JSON.stringify(payload, null, 2), {
      httpMetadata: { contentType: 'application/json' },
    });

    return Response.json({ ok: true, key }, { headers: corsHeaders });
  } catch (e) {
    return Response.json({ error: 'Processing failed' }, { status: 500, headers: corsHeaders });
  }
}

async function handleLog(body, env, corsHeaders) {
  try {
    if (!body.entries || !Array.isArray(body.entries)) {
      return Response.json({ error: 'Missing or invalid entries array' }, { status: 400, headers: corsHeaders });
    }

    const raw = JSON.stringify(body);
    if (raw.length > MAX_BODY) {
      return Response.json({ error: 'Payload too large' }, { status: 413, headers: corsHeaders });
    }

    const payload = {
      type: 'log',
      timestamp: body.timestamp || new Date().toISOString(),
      entries: body.entries,
      metadata: body.metadata || {},
      receivedAt: new Date().toISOString(),
    };

    const key = buildKey('log');
    await env.LOGS_BUCKET.put(key, JSON.stringify(payload, null, 2), {
      httpMetadata: { contentType: 'application/json' },
    });

    return Response.json({ ok: true, key, count: body.entries.length }, { headers: corsHeaders });
  } catch (e) {
    return Response.json({ error: 'Processing failed' }, { status: 500, headers: corsHeaders });
  }
}

function sameSecret(a, b) {
  if (typeof a !== 'string' || typeof b !== 'string' || a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

function buildKey(prefix) {
  const now = new Date();
  const date = now.toISOString().split('T')[0];
  const ts = now.getTime();
  const rand = Math.random().toString(36).slice(2, 8);
  return `logs/${date}/${prefix}-${ts}-${rand}.json`;
}
