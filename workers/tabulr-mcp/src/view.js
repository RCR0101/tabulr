// The timetable drawn inside the chat (MCP Apps). One self-contained page: it
// reads the same JSON the assistant gets, so there is nothing extra to send,
// and builds everything with textContent because course and timetable names
// are other people's text.

export const VIEW_URI = 'ui://tabulr/timetable.html';
export const VIEW_MIME = 'text/html;profile=mcp-app';

export const VIEW_HTML = String.raw`<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Tabulr timetable</title>
<style>
:root{color-scheme:light dark;--bg:var(--color-background-primary,light-dark(#fff,#1b1b1a));--soft:var(--color-background-secondary,light-dark(#f4f4f2,#262624));--text:var(--color-text-primary,light-dark(#1a1a19,#f5f4ef));--dim:var(--color-text-secondary,light-dark(#5c5b57,#b8b6ae));--line:var(--color-border-tertiary,light-dark(#dddcd6,#3a3936));--bad:var(--color-text-danger,light-dark(#a32626,#ff9d94))}
*{box-sizing:border-box}html,body{margin:0}body{background:var(--bg);color:var(--text);font:14px/1.4 var(--font-sans,system-ui,sans-serif);padding:12px}
#app:empty{display:none}h1{font-size:15px;margin:0 0 2px}.dim{color:var(--dim)}.small{font-size:12px}
.tabs{display:flex;flex-wrap:wrap;gap:6px;margin:10px 0}button{font:inherit;color:inherit;border:1px solid var(--line);background:var(--bg);border-radius:8px;padding:6px 10px;cursor:pointer;text-align:left}
button[aria-selected=true]{background:var(--soft);border-color:var(--dim);font-weight:600}button:focus-visible{outline:2px solid currentColor;outline-offset:2px}
.open{background:var(--text);color:var(--bg);border-color:var(--text);font-weight:600}
.grid{display:grid;gap:3px;margin:10px 0}.head{font-size:12px;font-weight:600;text-align:center;padding:2px}.hour{font-size:11px;color:var(--dim);text-align:right;padding:2px 4px 0 0;white-space:nowrap}
.cell{background:var(--soft);border-radius:4px;min-height:34px}.block{border-radius:6px;padding:4px 6px;font-size:11.5px;line-height:1.25;overflow:hidden;background:var(--fill);border-left:3px solid var(--edge);color:light-dark(#1a1a19,#f5f4ef);z-index:1}
.block b{display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden}.clash{outline:2px solid var(--bad);outline-offset:-2px}
.day{margin:10px 0}.day h2{font-size:13px;margin:0 0 4px}.row{margin:0 0 4px;font-size:13px}
.warn{color:var(--bad);margin:8px 0;padding-left:18px}.exams{display:grid;grid-template-columns:1fr auto auto;gap:2px 12px;font-size:12px;margin:10px 0}.exams .h{font-weight:600}
@media(max-width:559px){.exams{grid-template-columns:1fr 1fr}.exams>:nth-child(3n+1){grid-column:1/-1;margin-top:4px}}
</style></head><body><main id="app"></main><script>
(() => {
  const app = document.getElementById('app');
  const DAYS = [['M','Monday'],['T','Tuesday'],['W','Wednesday'],['Th','Thursday'],['F','Friday'],['S','Saturday']];
  const HOURS = ['8AM','9AM','10AM','11AM','12PM','1PM','2PM','3PM','4PM','5PM','6PM','7PM'];
  const HUES = [215, 150, 30, 285, 345, 185, 55, 250, 100, 315];
  let data = null, picked = 0, wide = null, next = 1;
  const waiting = new Map();
  const send = (m) => window.parent.postMessage({ jsonrpc: '2.0', ...m }, '*');
  const request = (method, params) => new Promise((ok, no) => { const id = next++; waiting.set(id, [ok, no]); send({ id, method, params }); });
  const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; };

  // "MWF 10AM,11AM" as [day index, first hour, length] blocks.
  function blocks(times) {
    const out = [];
    for (const t of times || []) {
      const cut = t.indexOf(' ');
      const hours = t.slice(cut + 1).split(',').map((h) => HOURS.indexOf(h.trim())).filter((h) => h >= 0).sort((a, b) => a - b);
      for (const d of t.slice(0, cut).match(/Th|[MTWFS]/g) || []) {
        const day = DAYS.findIndex((x) => x[0] === d);
        let run = null;
        for (const h of hours) { if (run && h === run[1] + run[2]) run[2]++; else out.push(run = [day, h, 1]); }
      }
    }
    return out;
  }

  function draw() {
    app.textContent = '';
    if (!data) return report();
    const many = data.options || null;
    const tt = many ? many[picked] : data;
    app.append(el('h1', '', data.name || (many ? 'Timetables' : 'Timetable')));
    if (data.timetable_for) app.append(el('div', 'dim small', data.timetable_for));
    if (many && many.length > 1) {
      const tabs = el('div', 'tabs'); tabs.setAttribute('role', 'tablist');
      many.forEach((o, i) => {
        const b = el('button', 'small', o.best_for || 'Option ' + (i + 1));
        b.setAttribute('role', 'tab'); b.setAttribute('aria-selected', String(i === picked));
        b.onclick = () => { picked = i; draw(); app.querySelectorAll('[role=tab]')[i].focus(); };
        tabs.append(b);
      });
      app.append(tabs);
    }
    const color = new Map();
    const items = [];
    for (const s of tt.sections) {
      if (!color.has(s.course)) color.set(s.course, HUES[color.size % HUES.length]);
      for (const [day, from, len] of blocks(s.times)) items.push({ s, day, from, len });
    }
    const hits = (a) => items.some((b) => b !== a && b.day === a.day && b.from < a.from + a.len && a.from < b.from + b.len);
    const days = DAYS.map((_, i) => i).filter((i) => i < 5 || items.some((x) => x.day === i));
    wide = window.innerWidth >= 560;
    if (items.length && wide) {
      const lo = Math.min(...items.map((x) => x.from)), hi = Math.max(...items.map((x) => x.from + x.len));
      const g = el('div', 'grid');
      g.style.gridTemplateColumns = 'auto repeat(' + days.length + ', minmax(0, 1fr))';
      const put = (e, col, row, span) => { e.style.gridColumn = col; e.style.gridRow = row + ' / span ' + (span || 1); g.append(e); };
      days.forEach((d, i) => put(el('div', 'head', DAYS[d][1].slice(0, 3)), i + 2, 1));
      for (let h = lo; h < hi; h++) { put(el('div', 'hour', HOURS[h]), 1, h - lo + 2); days.forEach((_, i) => put(el('div', 'cell'), i + 2, h - lo + 2)); }
      for (const x of items) {
        const b = el('div', 'block' + (hits(x) ? ' clash' : ''));
        paint(b, color.get(x.s.course));
        b.append(el('b', '', x.s.title || x.s.course), el('span', '', [x.s.section, x.s.room].filter(Boolean).join(' · ')));
        b.title = [x.s.title, x.s.course, x.s.section, x.s.instructor].filter(Boolean).join(' · ');
        put(b, days.indexOf(x.day) + 2, x.from - lo + 2, x.len);
      }
      app.append(g);
    } else for (const d of days) {
      const mine = items.filter((x) => x.day === d).sort((a, b) => a.from - b.from);
      const box = el('section', 'day'); box.append(el('h2', '', DAYS[d][1]));
      if (!mine.length) box.append(el('div', 'dim small', 'Free'));
      for (const x of mine) {
        const r = el('div', 'block row' + (hits(x) ? ' clash' : '')); paint(r, color.get(x.s.course));
        r.append(el('b', '', x.s.title || x.s.course), el('span', '', [HOURS[x.from] + (x.len > 1 ? ', ' + x.len + ' hours' : ''), x.s.section, x.s.room].filter(Boolean).join(' · ')));
        box.append(r);
      }
      app.append(box);
    }
    const warn = [].concat((tt.not_met || []).map((w) => 'Couldn\'t keep ' + w), tt.class_clashes || [], tt.exam_clashes || [], tt.incomplete || []);
    if (warn.length) { const u = el('ul', 'warn small'); warn.forEach((w) => u.append(el('li', '', w))); app.append(u); }
    if (tt.exams) {
      const e = el('div', 'exams');
      for (const h of ['Exams', 'Midsem', 'Compre']) e.append(el('div', 'h', h));
      for (const [c, x] of Object.entries(tt.exams)) e.append(el('div', '', c), el('div', 'dim', x.midsem), el('div', 'dim', x.compre));
      app.append(e);
    }
    const link = String(tt.open_in_tabulr || '');
    if (link.startsWith('https://tabulr.net/s/')) {
      const b = el('button', 'open', 'Open in Tabulr');
      b.onclick = () => request('ui/open-link', { url: link }).catch(() => { b.replaceWith(el('div', 'small', link)); });
      app.append(b);
    }
    report();
  }
  function paint(e, hue) {
    e.style.setProperty('--fill', 'light-dark(hsl(' + hue + ' 70% 92%), hsl(' + hue + ' 30% 24%))');
    e.style.setProperty('--edge', 'light-dark(hsl(' + hue + ' 55% 42%), hsl(' + hue + ' 55% 62%))');
  }
  const report = () => send({ method: 'ui/notifications/size-changed', params: { width: document.documentElement.scrollWidth, height: Math.ceil(document.body.getBoundingClientRect().height) } });
  function theme(ctx) {
    if (!ctx) return;
    if (ctx.theme) document.documentElement.style.colorScheme = ctx.theme;
    for (const [k, v] of Object.entries((ctx.styles && ctx.styles.variables) || {})) if (v && k.startsWith('--')) document.documentElement.style.setProperty(k, v);
  }
  function show(result) {
    let d = null;
    try { d = JSON.parse(result.content.find((c) => c.type === 'text').text); } catch (_) {}
    // A question, an error or a list of names has no week to draw.
    const usable = d && !result.isError && (d.options ? d.options.length && d.options[0].sections : Array.isArray(d.sections) && d.sections[0] && d.sections[0].times);
    data = usable ? d : null; picked = 0; draw();
  }
  window.addEventListener('message', (e) => {
    if (e.source !== window.parent) return;
    const m = e.data || {};
    if (m.id != null && waiting.has(m.id) && !m.method) { const [ok, no] = waiting.get(m.id); waiting.delete(m.id); return m.error ? no(m.error) : ok(m.result); }
    if (m.method === 'ui/notifications/tool-result') show(m.params || {});
    else if (m.method === 'ui/notifications/host-context-changed') theme(m.params);
    else if (m.id != null && (m.method === 'ping' || m.method === 'ui/resource-teardown')) send({ id: m.id, result: {} });
  });
  window.addEventListener('resize', () => { if (data && (window.innerWidth >= 560) !== wide) draw(); else report(); });
  request('ui/initialize', { protocolVersion: '2026-01-26', appInfo: { name: 'Tabulr timetable', version: '1.0.0' }, appCapabilities: { availableDisplayModes: ['inline'] } })
    .then((r) => { theme(r && r.hostContext); send({ method: 'ui/notifications/initialized' }); }, () => {});
})();
</script></body></html>`;
