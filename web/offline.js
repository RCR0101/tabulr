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
  section { text-align: left; overflow-wrap: anywhere; }
  section p { margin: 4px 0; font-size: .9rem; }
  section h3 { margin-bottom: 6px; color: var(--accent); }
  h1 { font-size: 1.4rem; margin: 0 0 8px; }
  p { margin: 0 0 24px; }
  button { font: inherit; font-weight: 600; min-height: 48px; padding: 0 28px; border: 0; border-radius: 10px;
    background: var(--accent); color: var(--on); }
  section button { background: transparent; border: 1px solid currentColor; color: inherit; margin-top: 16px; }
</style>
</head>
<body>
<main>
  <h1>You're offline</h1>
  <p>Tabulr needs a connection to open. Your saved timetables are safe, and this page opens Tabulr by itself once you're back online.</p>
  <button onclick="location.reload()">Try again</button>
  <section id="week" hidden></section>
</main>
<script>
  try {
    var root = document.documentElement.style, bg = localStorage.getItem('tabulr_boot_bg'), fg = localStorage.getItem('tabulr_boot_fg');
    if (bg && fg) { root.setProperty('--bg', bg); root.setProperty('--fg', fg); }
  } catch (e) {}
  try {
    const key = 'tabulr.offline.week.v1';
    const data = JSON.parse(localStorage.getItem(key));
    if (data && data.days) {
      const week = document.getElementById('week');
      function add(tag, text) {
        const row = document.createElement(tag);
        row.textContent = text;
        week.appendChild(row);
        return row;
      }
      add('h2', data.name + ' · ' + data.campus);
      add('p', 'Saved ' + new Date(data.at).toLocaleString());
      add('p', 'Weekly classes and published exams only. Check changes and cancellations when online.');
      const labels = { M:'Monday', T:'Tuesday', W:'Wednesday', Th:'Thursday', F:'Friday', S:'Saturday' };
      for (const [day, rows] of Object.entries(data.days)) {
        add('h3', labels[day] || day);
        for (const row of rows) add('p', row);
      }
      add('button', 'Forget offline copy').onclick = () => {
        if (!window.confirm('Remove the offline copy from this browser? Your saved timetable will stay in Tabulr.')) return;
        localStorage.removeItem(key);
        week.replaceChildren();
        week.hidden = true;
      };
      week.hidden = false;
    }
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
