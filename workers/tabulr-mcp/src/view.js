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
#app:empty{display:none}body:has(#app:empty){padding:0}h1{font-size:15px;margin:0 0 2px}.dim{color:var(--dim)}.small{font-size:12px}.meta{margin:4px 0 8px}
.tabs{display:flex;flex-wrap:wrap;gap:6px;margin:10px 0}button{font:inherit;color:inherit;border:1px solid var(--line);background:var(--bg);border-radius:8px;padding:6px 10px;cursor:pointer;text-align:left}
button[aria-selected=true]{background:var(--soft);border-color:var(--dim);font-weight:600}button:focus-visible{outline:2px solid currentColor;outline-offset:2px}
.brand{display:flex;align-items:center;gap:6px;font-weight:700;font-size:16px;letter-spacing:-.6px;margin-bottom:8px}
.mark{display:grid;grid-template-columns:repeat(5,4px);gap:1px}.mark i{width:4px;height:4px;border-radius:1px}
.open{background:light-dark(#243dd5,#a5b7ff);color:light-dark(white,#0c1643);border:none;border-radius:10px;font-weight:600;padding:9px 14px}
.delta{border-left:3px solid light-dark(#243dd5,#a5b7ff);padding:2px 10px;margin:10px 0;overflow-wrap:anywhere}
.cell.freed{background:repeating-linear-gradient(135deg,var(--soft),var(--soft) 3px,var(--line) 3px,var(--line) 5px)}
.block.fixed{background:var(--soft);color:var(--dim);border-color:var(--line)}
body{font-variant-numeric:tabular-nums}
.grid{display:grid;gap:3px;margin:10px 0}.head{font-size:12px;font-weight:600;text-align:center;padding:2px}.hour{font-size:11px;color:var(--dim);text-align:right;padding:2px 4px 0 0;white-space:nowrap}
.cell{background:var(--soft);border-radius:4px;min-height:34px}.block{border-radius:6px;padding:4px 6px;font-size:11.5px;line-height:1.25;overflow:hidden;background:var(--fill);border-left:3px solid var(--edge);color:light-dark(#1a1a19,#f5f4ef);z-index:1}
.block b{display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden}.clash{outline:2px solid var(--bad);outline-offset:-2px}.stack{display:flex;flex-direction:column;gap:2px;z-index:1}
.day{margin:10px 0}.day h2{font-size:13px;margin:0 0 4px}.row{margin:0 0 4px;font-size:13px}
.warn{color:var(--bad);margin:8px 0;padding-left:18px}
.reg{border:1px solid var(--dim);border-radius:10px;margin:14px 0;overflow:hidden}.reg header{display:flex;flex-wrap:wrap;justify-content:space-between;align-items:baseline;gap:2px 12px;background:var(--soft);padding:8px 12px}.reg h2{font-size:14px;margin:0}
.reg table{width:100%;border-collapse:collapse;font-size:12.5px}.reg th{text-align:left;font-size:11px;font-weight:600;color:var(--dim);padding:6px 12px 4px}.reg td{border-top:1px solid var(--line);padding:8px 12px;vertical-align:top}.reg td b{display:block;white-space:nowrap}
.pick{display:inline-block;background:var(--fill);border-left:3px solid var(--edge);border-radius:5px;color:light-dark(#1a1a19,#f5f4ef);font-weight:700;padding:2px 8px;margin:0 5px 3px 0}.when span{display:block;white-space:nowrap}.reg footer{border-top:1px solid var(--line);padding:8px 12px}
@media(max-width:559px){.reg thead{display:none}.reg tbody,.reg tr{display:block}.reg tr{border-top:1px solid var(--line);padding:8px 12px}.reg td{display:block;border:0;padding:2px 0}.when{display:flex!important;gap:8px}.when::before{content:attr(data-exam);color:var(--dim);width:52px;flex:none}.when span{display:inline}}
</style></head><body><main id="app"></main><script>
(() => {
  const app = document.getElementById('app');
  const DAYS = [['M','Monday'],['T','Tuesday'],['W','Wednesday'],['Th','Thursday'],['F','Friday'],['S','Saturday']];
  const HOURS = ['8AM','9AM','10AM','11AM','12PM','1PM','2PM','3PM','4PM','5PM','6PM','7PM'];
  // The same sorted course order and accents as the Tabulr comparison view.
  const ACCENTS = [
    ['276be7','3b8ce4'],['197a82','35cec0'],['9a6700','d19924'],['7e2ea7','be9cfe'],['015813','9cf687'],
    ['da1877','e15fa0'],['074cc1','83c9fe'],['26843b','3ab756'],['a92f57','d96c1b'],['b342a3','feb25e']
  ];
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

  function openButton(link, label) {
    const b = el('button', 'open', label);
    const fallback = () => b.replaceWith(el('div', 'small', link));
    b.onclick = () => request('ui/open-link', { url: link }).then((r) => { if (r && r.isError) fallback(); }, fallback);
    return b;
  }

  function draw() {
    app.textContent = '';
    if (!data) return report();
    const many = data.options || null;
    const tt = many ? many[picked] : data;
    const brand = el('div', 'brand'), mark = el('span', 'mark');
    for (let i = 2; i <= 18; i++) {
      const tile = el('i');
      if (i === 2) tile.style.gridColumn = '3';
      const t = Math.min(1, (i % 5 + (3 - Math.floor(i / 5)) * .5) / 5);
      const rgb = [35 - 4*t, 103 - 59*t, 146 + 95*t];
      tile.style.background = 'light-dark(rgb(' + rgb.join(',') + '),rgb(' + rgb.map((x) => x*.65+89).join(',') + '))';
      mark.append(tile);
    }
    brand.append(mark, el('span', '', 'tabulr')); app.append(brand);
    app.append(el('h1', '', data.name || (many ? 'Timetables' : 'Timetable')));
    if (data.timetable_for) app.append(el('div', 'dim small', data.timetable_for));
    if (data.updated_at) app.append(el('div', 'dim small', 'Updated ' + data.updated_at + (data.snapshot_version ? ' · v' + data.snapshot_version : '')));
    if (!tt || !tt.sections) {
      if (data.note) app.append(el('div', 'dim small meta', data.note));
      for (const change of data.changed || []) app.append(el('div', 'delta', change));
      for (const group of data.changes || []) {
        app.append(el('b', '', [data.course, group.type, group.now].filter(Boolean).join(' · ')));
        for (const row of group.fits) {
          const box = el('div', 'delta');
          box.append(el('div', '', row.times));
          for (const section of row.sections) {
            const id = section.split(' (')[0];
            const link = row.section_links?.[id] || (row.sections.length === 1 ? row.open_in_tabulr : null);
            box.append(link?.startsWith('https://tabulr.net/s/') ? openButton(link, section) : el('div', 'small', section));
          }
          app.append(box);
        }
        for (const row of group.clash) app.append(el('div', 'warn small', row.sections.join(', ') + ' · ' + row.times + ' overlaps ' + row.clashes_with.join(', ')));
      }
      for (const clash of data.exam_clashes || []) app.append(el('div', 'warn small', clash));
      return report();
    }
    for (const change of (tt.changed_since_saved || tt.changed || data.changed || [])) app.append(el('div', 'delta', change));
    if (data.change_history === 'unavailable') app.append(el('div', 'dim small', 'Update history unavailable'));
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
    const meta = [tt.credit_hours != null ? tt.credit_hours + ' credit hours' : tt.units != null ? tt.units + ' units' : null, tt.best_for && !many ? tt.best_for : null].filter(Boolean);
    const facts = tt.week || tt;
    if (facts.free_days?.length) meta.push('Free ' + facts.free_days.join(', '));
    if (facts.days_at_8am != null) meta.push(facts.days_at_8am + ' starts at 8 AM');
    if (facts.gap_hours != null) meta.push(facts.gap_hours + ' gap hours');
    if (tt.gap_hours_change != null) meta.push(tt.gap_hours_change === 0 ? 'Same gap hours' : Math.abs(tt.gap_hours_change) + (tt.gap_hours_change > 0 ? ' more' : ' fewer') + ' gap hours');
    if (tt.gained_free_days?.length) meta.push('Now free on ' + tt.gained_free_days.join(', '));
    if (tt.lost_free_days?.length) meta.push('No longer free on ' + tt.lost_free_days.join(', '));
    if (meta.length) app.append(el('div', 'dim small meta', meta.join(' · ')));
    if (tt.study) {
      app.append(el('b', '', 'Common free time · ' + tt.study.duration + ' h'));
      const rows = Object.entries(tt.study.dates || tt.study.windows).filter(([, slots]) => slots.length);
      if (!rows.length) app.append(el('div', 'small', 'No shared time found'));
      for (const [day, slots] of rows) app.append(el('div', 'small', day + ' · ' + slots.join(', ')));
      if (tt.study.unknown_times) app.append(el('div', 'warn small', 'Some class times are missing'));
      app.append(el('div', 'small dim', tt.study.note));
    }
    const changes = tt.moves || data.differences;
    const source = [];
    if (changes) {
      if (data.differences) app.append(el('b', '', changes.length ? 'Plan A → Plan B' : 'Same sections'));
      for (const move of changes) {
        const line = el('div', 'delta');
        line.append(el('b', '', move.course + ' · ' + (move.from || 'Added') + ' → ' + (move.to || 'Removed')));
        if (move.was) {
          source.push(...blocks(move.was));
          line.append(el('div', 'small', move.was.join(', ') + ' → ' + move.now.join(', ')));
        }
        if (move.instructor_changed) line.append(el('div', 'dim small', move.previous_instructor && move.instructor ?
          move.previous_instructor + ' → ' + move.instructor : 'Instructor changes'));
        app.append(line);
      }
    }
    if (data.note) app.append(el('div', 'dim small', data.note));
    if (data.search_limited) app.append(el('div', 'dim small', 'Search limit reached. More repairs may exist.'));
    const all = (many || [tt]).flatMap((o) => o.sections);
    const color = new Map([...new Set(all.map((s) => s.course))].sort().map((c, i) => [c, ACCENTS[i % ACCENTS.length]]));
    const extent = [...all.flatMap((s) => blocks(s.times)), ...source];
    const items = tt.sections.flatMap((s) => blocks(s.times).map(([day, from, len]) => ({ s, day, from, len })));
    const before = data.differences ? many[1 - picked].sections.flatMap((s) => blocks(s.times)) : source;
    const freed = (day, h) => before.some(([d, start, n]) => day === d && h >= start && h < start + n)
      && !items.some((x) => x.day === day && h >= x.from && h < x.from + x.len);
    const hits = (a) => items.some((b) => b !== a && b.day === a.day && b.from < a.from + a.len && a.from < b.from + b.len);
    const card = (x, cls, extra) => {
      const fixed = changes && !changes.some((m) => m.course === x.s.course && (m.to === x.s.section || m.from === x.s.section));
      const b = el('div', 'block' + cls + (hits(x) ? ' clash' : fixed ? ' fixed' : ''));
      paint(b, color.get(x.s.course));
      b.append(el('b', '', (hits(x) ? '⚠ ' : '') + (x.s.title || x.s.course)), el('span', '', [...extra, x.s.section, x.s.room].filter(Boolean).join(' · ')));
      b.title = [x.s.title, x.s.course, x.s.section, x.s.instructor, x.s.same_time ? 'Same time: ' + x.s.same_time.join(', ') : null].filter(Boolean).join(' · ');
      return b;
    };
    const days = DAYS.map((_, i) => i).filter((i) => i < 5 || extent.some(([d]) => d === i));
    wide = window.innerWidth >= 560;
    if (items.length && wide) {
      const lo = Math.min(...extent.map((x) => x[1])), hi = Math.max(...extent.map((x) => x[1] + x[2]));
      if (changes?.length) app.append(el('div', 'dim small', 'Grey classes stay put. Stripes mark newly free hours.'));
      const g = el('div', 'grid');
      g.style.gridTemplateColumns = 'auto repeat(' + days.length + ', minmax(0, 1fr))';
      const put = (e, col, row, span) => { e.style.gridColumn = col; e.style.gridRow = row + ' / span ' + (span || 1); g.append(e); };
      days.forEach((d, i) => put(el('div', 'head', DAYS[d][1].slice(0, 3)), i + 2, 1));
      for (let h = lo; h < hi; h++) { put(el('div', 'hour', HOURS[h]), 1, h - lo + 2); days.forEach((_, i) => put(el('div', freed(i, h) ? 'cell freed' : 'cell'), i + 2, h - lo + 2)); }
      for (let ci = 0; ci < days.length; ci++) {
        const mine = items.filter((x) => x.day === days[ci]).sort((a, b) => a.from - b.from);
        for (let i = 0; i < mine.length; ) {
          let end = mine[i].from + mine[i].len, j = i + 1;
          while (j < mine.length && mine[j].from < end) { end = Math.max(end, mine[j].from + mine[j].len); j++; }
          if (j === i + 1) put(card(mine[i], '', []), ci + 2, mine[i].from - lo + 2, mine[i].len);
          else {
            const box = el('div', 'stack');
            for (let k = i; k < j; k++) box.append(card(mine[k], '', []));
            put(box, ci + 2, mine[i].from - lo + 2, end - mine[i].from);
          }
          i = j;
        }
      }
      app.append(g);
    } else for (const d of days) {
      const mine = items.filter((x) => x.day === d).sort((a, b) => a.from - b.from);
      const box = el('section', 'day'); box.append(el('h2', '', DAYS[d][1]));
      if (!mine.length) box.append(el('div', 'dim small', 'Free'));
      for (const x of mine) box.append(card(x, ' row', [HOURS[x.from] + (x.len > 1 ? ', ' + x.len + ' hours' : '')]));
      app.append(box);
    }
    const warn = [].concat(
      tt.draft ? ['Draft · Check these issues before registration'] : [],
      (tt.times_unknown || []).map((s) => 'Time unknown for ' + s),
      (tt.not_met || []).map((w) => 'Couldn\'t keep ' + w),
      tt.not_in_current_timetable || [], tt.class_clashes || [], tt.exam_clashes || [], tt.incomplete || [],
      data.compulsory_missing ? [data.compulsory_missing] : [],
      (data.left_out || []).map((w) => 'Left out: ' + w),
      (data.compulsory_but_not_running || []).length ? ['Not running: ' + data.compulsory_but_not_running.join(', ')] : []
    );
    if (warn.length) { const u = el('ul', 'warn small'); warn.forEach((w) => u.append(el('li', '', w))); app.append(u); }
    if (tt.with_friend && tt.with_friend.classes_together && tt.with_friend.classes_together.length) {
      app.append(el('div', 'dim small meta', 'Together: ' + tt.with_friend.classes_together.join(', ')));
    }
    if (tt.registration && tt.registration.length) app.append(register(tt.registration, color, tt.exam_crunch || []));
    const link = String(tt.open_in_tabulr || '');
    if (link.startsWith('https://tabulr.net/s/')) {
      app.append(openButton(link, tt.moves ? 'Review a copy in Tabulr' : tt.draft ? 'Open draft in Tabulr' : 'Open in Tabulr'));
    }
    report();
  }
  // What to type in at course registration, colored like the week above it.
  function register(rows, color, crunch) {
    const box = el('section', 'reg'), top = el('header'), table = el('table'), head = el('tr'), body = el('tbody');
    const inHours = rows.some((r) => 'credit_hours' in r);
    const load = rows.reduce((n, r) => n + (r.credit_hours || r.units || 0), 0);
    top.append(el('h2', '', 'Course registration list'), el('span', 'dim small', rows.length + (rows.length === 1 ? ' course' : ' courses') + ' · ' + load + (inHours ? ' credit hours' : ' units')));
    for (const h of ['Course', 'Sections', 'Midsem', 'Compre']) { const th = el('th', '', h); th.scope = 'col'; head.append(th); }
    for (const r of rows) {
      const tr = el('tr'), course = el('td'), picks = el('td');
      course.append(el('b', '', r.code), el('span', 'dim', r.title));
      for (const id of r.sections) { const p = el('span', 'pick', id); paint(p, color.get(r.code)); picks.append(p); }
      for (const [id, to] of Object.entries(r.if_full || {})) picks.append(el('div', 'dim small', id + ' full? ' + to.join(', ')));
      tr.append(course, picks);
      for (const [name, at] of [['Midsem', r.midsem], ['Compre', r.compre]]) {
        // "Wed 7 Oct, 4:00PM-5:30PM": the day over the time.
        const td = el('td', 'when'); td.dataset.exam = name;
        String(at).split(', ').forEach((part, i) => td.append(el('span', i ? 'dim' : '', part)));
        tr.append(td);
      }
      body.append(tr);
    }
    const thead = el('thead'); thead.append(head); table.append(thead, body); box.append(top, table);
    if (crunch.length) { const f = el('footer', 'small'); crunch.forEach((c) => f.append(el('div', '', c))); box.append(f); }
    return box;
  }
  function paint(e, pair) {
    e.style.setProperty('--edge', 'light-dark(#' + pair[0] + ',#' + pair[1] + ')');
    e.style.setProperty('--fill', 'color-mix(in srgb, var(--edge) 15%, var(--bg))');
  }
  const report = () => send({ method: 'ui/notifications/size-changed', params: { width: document.documentElement.scrollWidth, height: data ? Math.ceil(document.body.getBoundingClientRect().height) : 0 } });
  function theme(ctx) {
    if (!ctx) return;
    if (ctx.theme) document.documentElement.style.colorScheme = ctx.theme;
    for (const [k, v] of Object.entries((ctx.styles && ctx.styles.variables) || {})) if (v && k.startsWith('--')) document.documentElement.style.setProperty(k, v);
  }
  function show(result) {
    let d = null;
    try { d = JSON.parse(result.content.find((c) => c.type === 'text').text); } catch (_) {}
    // A question, an error or a list of names has no week to draw.
    const usable = d && !result.isError && (Array.isArray(d.changes) || (d.options ? d.options.length && d.options[0].sections : Array.isArray(d.sections) && d.sections[0] && d.sections[0].times));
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
