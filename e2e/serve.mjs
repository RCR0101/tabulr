/**
 * Serves build/web the way Firebase Hosting does: static files win, everything
 * else uses route-specific Flutter shells when built, then index.html. A plain static
 * server 404s on `/catalog`, so it can't exercise a cold-loaded deep link.
 *
 * Deliberately NOT cross-origin isolated: COEP blocks Firebase Auth's
 * /__/auth/iframe, so production cannot use it either (see firebase.json).
 *
 *     node e2e/serve.mjs [port]     # defaults to 8080, serving ../build/web
 */
import { createReadStream, existsSync, readFileSync, statSync } from 'node:fs';
import { createServer } from 'node:http';
import { extname, join, resolve, sep } from 'node:path';

const root = resolve(process.env.WEB_ROOT ?? join(import.meta.dirname, '..', 'build', 'web'));
const port = Number(process.argv[2] ?? 8080);
const { hosting } = JSON.parse(readFileSync(new URL('../firebase.json', import.meta.url), 'utf8'));
const shells = hosting.rewrites.filter(rule => rule.destination?.startsWith('/previews/'));
const types = {
  '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.css': 'text/css',
  '.json': 'application/json', '.map': 'application/json', '.wasm': 'application/wasm', '.txt': 'text/plain',
  '.xml': 'text/xml', '.png': 'image/png', '.svg': 'image/svg+xml', '.ico': 'image/x-icon',
  '.otf': 'font/otf', '.ttf': 'font/ttf', '.woff2': 'font/woff2',
};

/** The file for [url], as Firebase Hosting picks it. */
function fileFor(url) {
  let path;
  try { path = resolve(join(root, decodeURIComponent(new URL(url, 'http://x').pathname))); } catch { return null; }
  if (path !== root && !path.startsWith(root + sep)) return null;
  if (existsSync(path) && statSync(path).isDirectory()) path = join(path, 'index.html');
  if (existsSync(path)) return path;
  const route = path.slice(root.length).split(sep).join('/');
  for (const { source, destination } of shells) {
    if (source.endsWith('/**') ? route.startsWith(source.slice(0, -2)) : route === source) {
      const file = join(root, destination);
      if (existsSync(file)) return file;
    }
  }
  return join(root, 'index.html');
}

if (!existsSync(root)) {
  console.error(`${root} does not exist: run \`flutter build web\` first.`);
  process.exit(1);
}
createServer((req, res) => {
  const file = fileFor(req.url);
  if (!file) return res.writeHead(400).end();
  res.writeHead(200, {
    'Content-Type': types[extname(file)] ?? 'application/octet-stream',
    'Content-Length': statSync(file).size,
    'Cross-Origin-Opener-Policy': 'same-origin-allow-popups',
    'Cache-Control': 'no-store',
  });
  if (req.method === 'HEAD') return res.end();
  createReadStream(file).on('error', () => res.destroy()).pipe(res);
}).listen(port, '0.0.0.0', () => console.log(`serving ${root} on http://localhost:${port}`));
