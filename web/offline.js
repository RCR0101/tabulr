// Shows a page of our own when Tabulr can't be reached, and does nothing else.
// It stores no files: cached copies of the app are what stranded phones on old
// releases. To switch it off, replace this file with one that only calls
// self.registration.unregister(); browsers check it for changes on their own.
const PAGE = `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Tabulr: no connection</title>
<style>
  :root { color-scheme: light dark; --bg: #f6f8fa; --fg: #24292f; --accent: #0969da; --on: #fff; }
  @media (prefers-color-scheme: dark) { :root { --bg: #0d1117; --fg: #f0f6fc; --accent: #58a6ff; --on: #0d1117; } }
  body { margin: 0; min-height: 100vh; display: grid; place-items: center; background: var(--bg); color: var(--fg);
    font: 16px/1.5 -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; }
  main { max-width: 22rem; padding: 24px; text-align: center; }
  h1 { font-size: 1.4rem; margin: 0 0 8px; }
  p { margin: 0 0 24px; }
  button { font: inherit; font-weight: 600; min-height: 48px; padding: 0 28px; border: 0; border-radius: 10px;
    background: var(--accent); color: var(--on); }
</style>
</head>
<body>
<main>
  <h1>You're offline</h1>
  <p>Tabulr needs a connection to open. Your saved timetables are safe, and this page opens Tabulr by itself once you're back online.</p>
  <button onclick="location.reload()">Try again</button>
</main>
<script>
  try {
    var root = document.documentElement.style, bg = localStorage.getItem('tabulr_boot_bg'), fg = localStorage.getItem('tabulr_boot_fg');
    if (bg && fg) { root.setProperty('--bg', bg); root.setProperty('--fg', fg); }
  } catch (e) {}
  addEventListener('online', function () { location.reload(); });
</script>
</body>
</html>`;

self.addEventListener('install', () => self.skipWaiting());

// The browser asks for the page while this worker wakes up, so opening Tabulr
// doesn't wait for it. Not in Firefox, which shows its own error page when that
// request fails, whatever is answered below.
self.addEventListener('activate', (event) => {
  if (!/Firefox/.test(navigator.userAgent)) event.waitUntil(self.registration.navigationPreload?.enable());
});

self.addEventListener('fetch', (event) => {
  // Whole pages only. Firebase's sign-in lives under /__/ and is left alone.
  if (event.request.mode !== 'navigate' || event.request.destination !== 'document') return;
  if (new URL(event.request.url).pathname.startsWith('/__/')) return;
  event.respondWith((async () => {
    try {
      return (await event.preloadResponse) || (await fetch(event.request));
    } catch (e) {
      return new Response(PAGE, { status: 503, headers: { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store' } });
    }
  })());
});
