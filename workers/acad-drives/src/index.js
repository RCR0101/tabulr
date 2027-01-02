// Serves the Acad Drives bucket to signed-in users, rate-limited per user, so
// the bucket's public r2.dev URL can be switched off.
//
//   GET /tabulr_meta/...   the index and course shards. Needs a Firebase ID
//                          token (Authorization: Bearer). The response carries
//                          X-File-Token, a signed link token for files.
//   GET /<storagePath>?t=  a file. Browsers open these in a new tab, which
//                          can't send a header, so the signed token rides in
//                          the URL. It names the user, so a leaked link is
//                          rate-limited and logged against them, and expires.
//
// Limits are per minute (wrangler.toml) and per day (meter.js).
// Anyone over a limit gets 429 and one line in LOGS_BUCKET under
// scrape-alerts/, at most once a minute per user per worker instance.

import { featureFlags } from '../../student-features.mjs';
import { Meter } from './meter.js';
import { pathHash, publicationCheck } from '../../publication.mjs';
import { driveMeter } from '../../drive-meter.mjs';

export { Meter };

// This bucket also holds internal snapshots and extracted text. No new
// object family should become downloadable just because a token is valid.
function studentMetadata(key) {
  return key === 'tabulr_meta/token' ||
    key === 'tabulr_meta/acad-drives-index.json' ||
    /^tabulr_meta\/acad-drives\/(?:files|words)\/[^/\\]+\.json$/.test(key);
}
const FILE_TOKEN_HOURS = 24;

export default {
  async fetch(request, env, ctx) {
    const cors = corsHeaders(request, env);
    if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors });
    if (request.method !== 'GET' && request.method !== 'HEAD') {
      return json({ error: 'Method not allowed' }, 405, cors);
    }

    const url = new URL(request.url);
    let key;
    try { key = decodeURIComponent(url.pathname.slice(1)); } catch { return json({ error: 'Not found' }, 404, cors); }
    const isMeta = studentMetadata(key);
    if (!key || key.includes('..') || (!isMeta && !key.startsWith('tabulr_drives/'))) {
      return json({ error: 'Not found' }, 404, cors);
    }

    let userId;
    if (isMeta) {
      const auth = request.headers.get('Authorization') || '';
      const payload = auth.startsWith('Bearer ')
        ? await verifyFirebaseToken(auth.slice(7), env.FIREBASE_PROJECT_ID)
        : null;
      userId = payload && userIdFor(payload);
    } else {
      userId = await verifyFileToken(url.searchParams.get('t') || '', env.FILE_SECRET, key);
    }
    if (!userId) {
      // Friendly HTML message when a student clicks an expired file link in a browser tab.
      if (!isMeta && (request.headers.get('Accept') || '').includes('text/html')) {
        return new Response(
          '<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Link expired — Tabulr</title>'
          + '<style>body{font:16px system-ui;max-width:30rem;margin:4rem auto;padding:0 1rem;line-height:1.5}</style>'
          + '<h1>This file link expired</h1><p>Links last 24 hours and are tied to your account. Open <a href="https://tabulr.net/acad-drives">Acad Drives in Tabulr</a> or ask your AI assistant for a fresh link.</p>',
          { status: 401, headers: { ...cors, 'Content-Type': 'text/html; charset=utf-8' } },
        );
      }
      return json({ error: 'Sign in to open Acad Drives' }, 401, cors);
    }

    const limiter = isMeta ? env.META_LIMIT : env.FILE_LIMIT;
    const { success } = await limiter.limit({ key: userId });
    if (!success) {
      ctx.waitUntil(logOverLimit(env, userId, isMeta ? 'meta' : 'file', key, request));
      return json({ error: 'Too many requests. Wait a minute and try again.' }, 429, cors);
    }

    // Everything a request waits for, started together. Nothing read here goes
    // out until each check has said yes, in the same order as ever.
    const meter = overDaily(env, userId, isMeta ? 'meta' : 'file');
    const isToken = key === 'tabulr_meta/token';
    const refusal = isToken ? null : refused(env, key, isMeta);
    const reading = isToken ? null : env.BUCKET.get(key, { range: request.headers, onlyIf: request.headers });
    refusal?.catch(() => {});
    reading?.catch(() => {});
    const drop = () => reading?.then((o) => o?.body?.cancel()).catch(() => {});

    const spent = await meter;
    if (spent) {
      drop();
      ctx.waitUntil(logOverLimit(env, spent === 'you' ? userId : 'everyone', 'day', key, request));
      return json({
        error: `${spent === 'you' ? 'You have' : 'Everyone together has'} used up Acad Drives for today. It opens again at 05:30 IST.`,
      }, 429, { ...cors, 'X-Limit': 'day' });
    }

    // Lightweight token-only endpoint so bookmarks don't have to refetch the whole course index.
    if (isToken) {
      const headers = new Headers(cors);
      headers.set('Cache-Control', 'no-store');
      headers.set('X-File-Token', await signFileToken(userId, env.FILE_SECRET));
      return json({ ok: true }, 200, headers);
    }

    try {
      const why = await refusal;
      if (why) drop();
      if (why === 'paused') {
        return json({ error: 'File delivery is paused.' }, 503, { ...cors, 'Cache-Control': 'no-store' });
      }
      if (why) return json({ error: 'Not found' }, 404, cors);
    } catch {
      drop();
      return json({ error: 'Acad Drives is having trouble. Try again in a minute.' }, 503, cors);
    }

    const object = await reading;
    if (!object) return json({ error: 'Not found' }, 404, cors);

    const headers = new Headers(cors);
    object.writeHttpMetadata(headers);
    contain(headers, key);
    headers.set('ETag', object.httpEtag);
    headers.set('Accept-Ranges', 'bytes');
    // Per user, so never in a shared cache.
    headers.set('Cache-Control', 'private, no-store');
    if (isMeta) headers.set('X-File-Token', await signFileToken(userId, env.FILE_SECRET));
    if (!('body' in object)) return new Response(null, { status: 304, headers });
    let status = 200;
    if (object.range && request.headers.has('Range')) {
      const { offset = 0, length = object.size - offset } = object.range;
      headers.set('Content-Range', `bytes ${offset}-${offset + length - 1}/${object.size}`);
      status = 206;
    }
    return new Response(request.method === 'HEAD' ? null : object.body, { status, headers });
  },
};

/** Why [key] may not be served: 'paused', 'hidden' or null. Throws when a check can't be made. */
async function refused(env, key, isMeta) {
  const checks = [
    // Keep file listings and reporting available. File links and the
    // full-text search index both require the delivery switch.
    !isMeta || key.startsWith('tabulr_meta/acad-drives/words/') ? featureFlags(env.FIREBASE_PROJECT_ID) : null,
    !isMeta && isBlocked(env, key),
    key === 'tabulr_meta/acad-drives-index.json' || isPublished(env.BUCKET, key),
  ].map((check) => Promise.resolve(check));
  for (const check of checks) check.catch(() => {}); // answered in turn below
  const [flags, blocked, published] = checks;
  if ((await flags)?.drive_files_off) return 'paused';
  return await blocked || !await published ? 'hidden' : null;
}

export const isPublished = publicationCheck('tabulr_private/published.json');

let blocked = { at: 0, hashes: null };
/**
 * Whether [key] was taken down for holding students' marks or ids. The list
 * (hashes, written by build-index) is read at most every ten minutes. Throws
 * when no list was ever read, so nobody gets a file that may be on it.
 */
export async function isBlocked(env, key, now = Date.now()) {
  if (now - blocked.at > 600_000) {
    try {
      const obj = await env.BUCKET.get('tabulr_private/blocked.json');
      if (obj) blocked = { at: now, hashes: new Set(await obj.json()) };
      else console.error('blocked list missing: run build-index --apply');
    } catch (e) {
      console.error('blocked list unreadable', e);
    }
  }
  if (!blocked.hashes) throw new Error('no blocked list'); // otherwise the last one still holds
  return blocked.hashes.has(await pathHash(key));
}

const spentToday = new Map(); // "<user> <kind>" -> day, so a refused user costs no more counting
export async function overDaily(env, userId, kind) {
  const day = new Date().toISOString().slice(0, 10);
  if (spentToday.get('everyone') === day) return 'everyone';
  if (spentToday.get(`${userId} ${kind}`) === day) return 'you';
  try {
    const spent = await driveMeter(env.METER).take(userId, kind);
    if (spent) spentToday.set(spent === 'you' ? `${userId} ${kind}` : 'everyone', day);
    return spent;
  } catch (e) {
    console.error('meter', e); // a broken counter mustn't close Acad Drives
    return null;
  }
}

const SAFE_TYPES = {
  pdf: 'application/pdf', png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg', gif: 'image/gif', webp: 'image/webp',
};

/**
 * The drives hold thousands of HTML files from many contributors, and the
 * page's own URL carries the reader's link token, so a script in one could
 * read and send it away. Anything that isn't plainly a PDF, image, audio or
 * video is sandboxed: it still shows, but runs no script. PDFs stay out of
 * the sandbox because it breaks Chrome's viewer.
 */
export function contain(headers, key) {
  headers.set('Referrer-Policy', 'no-referrer');
  const byName = SAFE_TYPES[key.split('.').pop().toLowerCase()];
  // Many PDFs were stored as plain bytes, which browsers save instead of show.
  if (byName && /^(application\/octet-stream|$)/i.test(headers.get('Content-Type') || '')) headers.set('Content-Type', byName);
  const type = (headers.get('Content-Type') || '').toLowerCase();
  // With a declared type, stop the browser guessing HTML instead.
  if (type) headers.set('X-Content-Type-Options', 'nosniff');
  if (!/^(application\/pdf|image\/(?!svg)|audio\/|video\/)/.test(type)) headers.set('Content-Security-Policy', 'sandbox');
}

function corsHeaders(request, env) {
  const origin = request.headers.get('Origin') || '';
  let allowed = [];
  try { allowed = JSON.parse(env.ALLOWED_ORIGINS || '[]'); } catch { /* none */ }
  const isLocalhost = /^http:\/\/localhost(:\d+)?$/.test(origin);
  return {
    'Access-Control-Allow-Origin': allowed.includes(origin) || isLocalhost ? origin : allowed[0] || '',
    'Access-Control-Allow-Methods': 'GET, HEAD, OPTIONS',
    'Access-Control-Allow-Headers': 'Authorization, Range',
    'Access-Control-Expose-Headers': 'X-File-Token, Content-Range, X-Limit',
    'Access-Control-Max-Age': '86400',
    Vary: 'Origin',
  };
}

const json = (body, status, headers) => Response.json(body, { status, headers });

// --- Over-limit log ---

const lastLogged = new Map(); // userId -> ms, per isolate
async function logOverLimit(env, userId, kind, key, request) {
  const now = Date.now();
  if (now - (lastLogged.get(userId) || 0) < 60_000) return;
  lastLogged.set(userId, now);
  const day = new Date(now).toISOString().slice(0, 10);
  const line = {
    at: new Date(now).toISOString(), userId, kind, key,
    ip: request.headers.get('CF-Connecting-IP'), ua: request.headers.get('User-Agent'),
  };
  await env.LOGS_BUCKET?.put(`scrape-alerts/${day}/${userId}-${now}.json`, JSON.stringify(line));
}

// --- Signed file tokens: <userId>.<expiry seconds>.<hmac> ---

const hmacKeyCache = new Map();
async function getHmacKey(secret) {
  let key = hmacKeyCache.get(secret);
  if (!key) {
    key = await crypto.subtle.importKey(
      'raw', new TextEncoder().encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign'],
    );
    if (hmacKeyCache.size > 4) hmacKeyCache.clear();
    hmacKeyCache.set(secret, key);
  }
  return key;
}

async function hmac(secret, data) {
  const key = await getHmacKey(secret);
  const sig = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(data));
  return btoa(String.fromCharCode(...new Uint8Array(sig)))
    .replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

// A token opens any file, or just [path] when it was signed for one (the MCP
// server's links, which end up in AI chats, are always for one file).

const signed = (userId, exp, path) => (path == null ? `${userId}.${exp}` : `${userId}.${exp}\n${path}`);

export async function signFileToken(userId, secret, { now = Date.now(), path } = {}) {
  const exp = Math.floor(now / 1000) + FILE_TOKEN_HOURS * 3600;
  return `${userId}.${exp}.${await hmac(secret, signed(userId, exp, path))}`;
}

export async function verifyFileToken(token, secret, path, now = Date.now()) {
  if (!secret) return null;
  // From the right: a user id can hold dots (first.last@...).
  const m = token.match(/^(.+)\.(\d+)\.([\w-]+)$/);
  if (!m) return null;
  const [, userId, exp, sig] = m;
  if (!(Number(exp) > now / 1000)) return null;
  const any = same(sig, await hmac(secret, signed(userId, exp)));
  const one = path != null && same(sig, await hmac(secret, signed(userId, exp, path)));
  return any || one ? userId : null;
}

/** Constant-time compare. */
function same(a, b) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

// --- Firebase ID token verification ---
// ponytail: copied from workers/cgpa-encryption (its test loads the source
// as one module, so it can't import a shared file); keep the two in step.

let cachedKeys = null;
let cachedKeysExpiry = 0;

async function getGoogleJwks() {
  if (cachedKeys && Date.now() < cachedKeysExpiry) return cachedKeys;
  const resp = await fetch(
    'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com',
  );
  const maxAge = Number((resp.headers.get('Cache-Control') || '').match(/max-age=(\d+)/)?.[1] || 3600);
  const keyMap = {};
  for (const key of (await resp.json()).keys) {
    keyMap[key.kid] = await crypto.subtle.importKey(
      'jwk', key, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['verify'],
    );
  }
  cachedKeys = keyMap;
  cachedKeysExpiry = Date.now() + maxAge * 1000;
  return cachedKeys;
}

function base64UrlDecode(str) {
  const binary = atob(str.replace(/-/g, '+').replace(/_/g, '/'));
  return Uint8Array.from(binary, (c) => c.charCodeAt(0));
}

async function verifyFirebaseToken(token, projectId) {
  try {
    const parts = token.split('.');
    if (parts.length !== 3) return null;
    const header = JSON.parse(new TextDecoder().decode(base64UrlDecode(parts[0])));
    const payload = JSON.parse(new TextDecoder().decode(base64UrlDecode(parts[1])));
    if (header.alg !== 'RS256') return null;
    if (payload.aud !== projectId) return null;
    if (payload.iss !== `https://securetoken.google.com/${projectId}`) return null;
    const now = Math.floor(Date.now() / 1000);
    if (payload.exp < now || payload.iat > now + 5) return null;
    if (!payload.sub || !payload.email) return null;
    const publicKey = (await getGoogleJwks())[header.kid];
    if (!publicKey) return null;
    const valid = await crypto.subtle.verify(
      'RSASSA-PKCS1-v1_5', publicKey, base64UrlDecode(parts[2]),
      new TextEncoder().encode(`${parts[0]}.${parts[1]}`),
    );
    return valid ? payload : null;
  } catch {
    return null;
  }
}

// The users/{id} doc id, as AuthService.docIdFor: the BITS id, else
// ext_<firebase uid> for a Google account. Anonymous accounts get nothing.
export function userIdFor(payload) {
  if (payload.firebase?.sign_in_provider !== 'google.com') return null;
  if (payload.email_verified !== true) return null;
  const [username, domain = ''] = (payload.email || '').split('@');
  const campus = {
    'hyderabad.bits-pilani.ac.in': 'H', 'pilani.bits-pilani.ac.in': 'P',
    'goa.bits-pilani.ac.in': 'G', 'dubai.bits-pilani.ac.in': 'D',
  }[domain.toLowerCase()];
  return campus ? `${username}${campus}` : `ext_${payload.sub}`;
}
