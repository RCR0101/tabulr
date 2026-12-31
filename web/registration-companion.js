// Self-contained view of the live registration session. No second Flutter app,
// storage or ERP access. Scales from a tiny floating strip (320×150) up to a
// full companion panel (400×540) with checklist, copy tools, swaps and review.
(() => {
  const css = `
    * { box-sizing: border-box }
    html, body { height: 100%; margin: 0 }
    body {
      padding: 12px 14px;
      background: var(--bg);
      color: var(--ink);
      font: 13.5px/1.4 Inter, system-ui, -apple-system, sans-serif;
      font-variant-numeric: tabular-nums;
      display: flex;
      flex-direction: column;
      gap: 8px;
      --wash: color-mix(in srgb, var(--ink) 7%, transparent);
      --wash-hi: color-mix(in srgb, var(--ink) 12%, transparent);
      --card: color-mix(in srgb, var(--ink) 4.5%, var(--bg));
      --border: color-mix(in srgb, var(--ink) 14%, transparent);
      --muted: color-mix(in srgb, var(--ink) 66%, transparent);
      --ok: var(--success, #16a34a);
      --warn: var(--warning, #d97706);
    }
    header, nav, footer, article, .row { display: flex; align-items: center; gap: 8px }
    header {
      font-size: 12px;
      justify-content: space-between;
      flex-shrink: 0;
      min-height: 24px;
    }
    .brand-group { display: flex; align-items: center; gap: 7px; min-width: 0 }
    .meta-group { display: flex; align-items: center; gap: 8px; flex-shrink: 0 }
    .pill {
      display: inline-flex;
      align-items: center;
      gap: 4px;
      font-size: 11px;
      font-weight: 600;
      padding: 2px 7px;
      border-radius: 999px;
      background: var(--wash);
      color: var(--muted);
      white-space: nowrap;
    }
    .pill.ok { background: color-mix(in srgb, var(--ok) 15%, transparent); color: var(--ok) }
    .pill.full { background: color-mix(in srgb, var(--danger) 15%, transparent); color: var(--danger) }
    .pill.accent { background: color-mix(in srgb, var(--accent) 14%, transparent); color: var(--accent) }
    small { font-size: 11.5px; color: var(--muted) }
    .track {
      height: 5px;
      background: var(--wash);
      border-radius: 999px;
      overflow: hidden;
      flex-shrink: 0;
    }
    .track div {
      background: var(--accent);
      height: 100%;
      border-radius: 999px;
      transition: width .18s ease;
    }
    .tabs {
      display: grid;
      grid-template-columns: repeat(3, 1fr);
      gap: 4px;
      padding: 3px;
      border-radius: 10px;
      background: var(--wash);
      flex-shrink: 0;
    }
    .tabs button {
      min-height: 28px;
      padding: 4px 8px;
      font-size: 12px;
      font-weight: 600;
      border-radius: 7px;
      background: transparent;
      color: var(--muted);
    }
    .tabs button.active {
      background: var(--bg);
      color: var(--ink);
      box-shadow: 0 1px 2px color-mix(in srgb, #000 18%, transparent);
    }
    button, select {
      font: inherit;
      font-weight: 600;
      color: inherit;
      background: var(--wash);
      cursor: pointer;
      border: 1px solid transparent;
      border-radius: 9px;
      padding: 6px 10px;
      min-height: 34px;
      transition: background .12s ease, border-color .12s ease;
    }
    button:hover:not(:disabled), select:hover:not(:disabled) {
      background: var(--wash-hi);
      border-color: var(--border);
    }
    :focus-visible { outline: 2px solid var(--accent); outline-offset: 2px }
    :disabled { opacity: .5; cursor: default }
    .card {
      background: var(--card);
      border: 1px solid var(--border);
      border-radius: 12px;
      padding: 10px 12px;
      display: flex;
      flex-direction: column;
      gap: 8px;
      flex-shrink: 0;
    }
    select {
      min-width: 0;
      flex: 1;
      width: 100%;
      font-size: 15px;
      letter-spacing: -.015em;
      border-color: var(--border);
      background: var(--bg);
      padding: 5px 8px;
    }
    select.dense { font-size: 11px; padding-inline: 2px }
    option { background: var(--bg); color: var(--ink) }
    nav button {
      font-size: 19px;
      line-height: 1;
      width: 34px;
      padding: 0;
      flex-shrink: 0;
    }
    article {
      justify-content: space-between;
      align-items: flex-start;
      gap: 8px;
      min-height: 32px;
    }
    article > div:first-child { min-width: 0; flex: 1; display: flex; flex-direction: column; gap: 2px }
    .title-line { font-weight: 600; font-size: 13.5px; color: var(--ink) }
    .truncate { white-space: nowrap; overflow: hidden; text-overflow: ellipsis; display: block }
    .copies { display: flex; flex-wrap: nowrap; gap: 5px; flex-shrink: 0; align-items: center }
    .copies button {
      min-height: 28px;
      padding: 3px 8px;
      font-size: 12px;
      white-space: nowrap;
      color: var(--accent);
      background: color-mix(in srgb, var(--accent) 11%, transparent);
      border-color: color-mix(in srgb, var(--accent) 24%, transparent);
    }
    .copies button.done {
      color: var(--ok);
      background: color-mix(in srgb, var(--ok) 13%, transparent);
      border-color: color-mix(in srgb, var(--ok) 28%, transparent);
    }
    .callout {
      padding: 7px 9px;
      border-radius: 8px;
      font-size: 12px;
      background: color-mix(in srgb, var(--warn) 11%, transparent);
      border: 1px solid color-mix(in srgb, var(--warn) 28%, transparent);
      color: var(--ink);
    }
    footer { flex-shrink: 0 }
    footer button { flex: 1 }
    .primary {
      background: var(--accent);
      color: var(--on);
      flex: 2;
      border-color: transparent;
    }
    .primary:hover:not(:disabled) {
      background: color-mix(in srgb, var(--accent) 88%, var(--ink));
      border-color: transparent;
    }
    .full {
      color: var(--danger);
      background: color-mix(in srgb, var(--danger) 10%, transparent);
      border-color: color-mix(in srgb, var(--danger) 28%, transparent);
    }
    .full:hover:not(:disabled) {
      background: color-mix(in srgb, var(--danger) 17%, transparent);
      border-color: color-mix(in srgb, var(--danger) 42%, transparent);
    }
    .link {
      background: none;
      border-color: transparent;
      color: var(--accent);
      font-size: 12px;
      padding: 2px 4px;
      min-height: 22px;
      border-radius: 6px;
    }
    .link:hover:not(:disabled) { background: var(--wash); border-color: transparent }
    .undo-mark { font-size: 11.5px; white-space: nowrap }
    .scroll {
      flex: 1;
      min-height: 0;
      overflow-y: auto;
      display: flex;
      flex-direction: column;
      gap: 10px;
      padding-right: 2px;
    }
    .group {
      flex-shrink: 0;
      background: var(--card);
      border: 1px solid var(--border);
      border-radius: 11px;
      overflow: hidden;
    }
    .group-head {
      display: flex;
      justify-content: space-between;
      align-items: center;
      padding: 6px 10px;
      font-size: 12px;
      font-weight: 700;
      background: var(--wash);
      border-bottom: 1px solid var(--border);
    }
    .group-head span:first-child { overflow: hidden; text-overflow: ellipsis; white-space: nowrap }
    .sec-row {
      display: flex;
      align-items: center;
      gap: 8px;
      padding: 7px 10px;
      border-bottom: 1px solid var(--border);
      cursor: pointer;
    }
    .sec-row:last-child { border-bottom: 0 }
    .sec-row:hover { background: var(--wash) }
    .sec-row.current {
      background: color-mix(in srgb, var(--accent) 9%, transparent);
      box-shadow: inset 3px 0 0 var(--accent);
    }
    .dot { width: 8px; height: 8px; border-radius: 50%; flex-shrink: 0; background: var(--muted) }
    .dot.registered { background: var(--ok) }
    .dot.full { background: var(--danger) }
    .sec-main { min-width: 0; flex: 1 }
    .sec-id { font-weight: 700; font-size: 12.5px }
    .sec-sub { font-size: 11.5px; color: var(--muted); white-space: nowrap; overflow: hidden; text-overflow: ellipsis }
    .mini-btn {
      min-height: 26px;
      padding: 2px 7px;
      font-size: 11px;
      border-radius: 7px;
      flex-shrink: 0;
    }
    .mini-btn.ok { color: var(--ok) }
    .kpis { display: grid; grid-template-columns: repeat(3, 1fr); gap: 8px; flex-shrink: 0 }
    .kpi {
      background: var(--card);
      border: 1px solid var(--border);
      border-radius: 10px;
      padding: 8px 10px;
      text-align: center;
    }
    .kpi strong { display: block; font-size: 19px; line-height: 1.15 }
    .kpi.ok strong { color: var(--ok) }
    .kpi.full strong { color: var(--danger) }
    .kpi small { font-size: 11px }
    .report { font-size: 11px; line-height: 1.2 }
    .tools { display: flex; gap: 6px; flex-wrap: wrap }
    .tools button { flex: 1; font-size: 12px; min-height: 32px }
    .hints {
      font-size: 11px;
      color: var(--muted);
      text-align: center;
      flex-shrink: 0;
      padding-top: 2px;
    }
    @media (pointer: coarse) {
      button, select, .link { min-height: 44px }
      nav button { width: 44px }
    }
    @media (max-width: 290px) {
      body { padding: 8px }
      article { flex-wrap: wrap }
      article > div:first-child { flex-basis: 100% }
      footer { flex-wrap: wrap }
      nav, footer { gap: 4px }
    }
    /* Compact strip mode (e.g., 356×204 or 320×150): keep Focus card crisp with zero scroll. */
    @media (max-height: 250px) {
      body { padding: 8px 10px; gap: 6px }
      .tabs, .scroll, .hints, .status-pill { display: none }
      .callout { padding: 3px 7px; font-size: 11px }
      .card { padding: 0; background: none; border: 0; gap: 5px }
    }
    @media (max-height: 170px) and (min-width: 291px) {
      header > :not(.meta-group),
      .meta-group > :not(.undo-mark),
      header:not(:has(.undo-mark)),
      .track,
      article > div:first-child { display: none }
      header { margin: 0; position: absolute; top: 47px; right: 10px; z-index: 2 }
      header:has(.undo-mark) ~ .card article { padding-right: 54px }
      article { margin: 0 }
      .copies { flex: 1 }
      .copies button { flex: 1 }
    }
  `;
  let panel, version = 0, data;

  function close() {
    ++version;
    const old = panel;
    panel = data = null;
    if (old && !old.win.closed) old.win.close();
  }

  function render(json) {
    data = JSON.parse(json);
    if (panel && !panel.win.closed) panel.paint();
  }

  async function open(json, send, usePopup) {
    if (panel && !panel.win.closed) {
      render(json);
      panel.win.focus();
      return 'active';
    }
    const token = ++version;
    data = JSON.parse(json);
    const floating = !usePopup && !!window.documentPictureInPicture?.requestWindow;
    let win;
    try {
      win = floating
        ? await window.documentPictureInPicture.requestWindow({width: 400, height: 500})
        : window.open('', '_blank', 'popup,width=410,height=540,resizable=yes');
    } catch (_) {
      return floating ? 'retry' : 'blocked';
    }
    if (!win) return 'blocked';
    if (token !== version) { win.close(); return 'cancelled'; }

    const doc = win.document;
    doc.title = 'Tabulr · Registration';
    doc.documentElement.lang = 'en';
    const el = (tag, text = '', cls = '') => {
      const item = doc.createElement(tag);
      item.textContent = text;
      item.className = cls;
      return item;
    };
    doc.head.append(el('style', css));
    const button = (label, run, cls = '', title = '') => {
      const item = el('button', label, cls);
      item.onclick = run;
      if (title) {
        item.title = title;
        item.setAttribute('aria-label', title);
      }
      return item;
    };

    const picker = el('select', '', 'picker');
    picker.setAttribute('aria-label', 'Jump to section');
    let current, advance, swapped, previousView, previousId, view = 'focus';
    const pending = row => row.state === 'open';
    const shortCodeOf = row => {
      const tail = row.course?.trim().split(/\s+/).pop();
      return tail ? (tail.match(/[a-z]\d{3}[a-z]?$/i)?.[0] || tail) : '';
    };
    const grouped = rows => {
      const map = new Map();
      for (const r of rows) {
        if (!map.has(r.course)) map.set(r.course, []);
        map.get(r.course).push(r);
      }
      return map;
    };
    async function writeClipboard(value, btn, idleText, doneText) {
      try {
        await win.navigator.clipboard.writeText(value);
        if (!btn.isConnected) return;
        btn.textContent = doneText;
        btn.classList.add('done');
        win.setTimeout(() => {
          btn.textContent = idleText;
          btn.classList.remove('done');
        }, 1500);
      } catch (_) {
        const input = el('input');
        input.readOnly = true;
        input.value = value;
        input.size = Math.min(20, Math.max(8, value.length));
        btn.replaceWith(input);
        input.select();
      }
    }
    function choose(id, nextView) {
      current = id;
      advance = null;
      if (nextView) view = nextView;
      paint();
    }
    function move(step) {
      const rows = data.rows;
      const index = rows.findIndex(r => r.id === current);
      choose(rows[(index + rows.length + step) % rows.length].id);
    }
    picker.onchange = () => choose(picker.value);
    function mark(row, state) {
      if (panel?.win !== win || data.busy || !data.rows.includes(row)) return;
      if (row.id === current) advance = state === 'registered' ? row.id : null;
      send(row.id, state);
    }
    function swap(row) {
      if (panel?.win !== win || data.busy || !data.rows.includes(row)) return;
      swapped = row.swap.id;
      send(row.id, 'swap');
    }
    function undo() {
      if (!data?.undo || data.busy || panel?.win !== win) return;
      current = data.undo;
      advance = null;
      send(current, 'undo');
    }
    doc.addEventListener('keydown', event => {
      if (panel?.win !== win || event.altKey || event.isComposing || event.target.tagName === 'INPUT') return;
      const key = event.key.toLowerCase();
      if (event.ctrlKey || event.metaKey) {
        if (key === 'z' && !event.shiftKey && data.undo) {
          event.preventDefault();
          if (!event.repeat) undo();
        }
        return;
      }
      // Summary has no active row. Leave scrolling to the browser and
      // avoid marking an invisible section with a single key.
      if (view === 'summary') return;
      if (event.target === picker && !['arrowleft', 'arrowright'].includes(key)) return;
      const row = data.rows.find(r => r.id === current);
      if (!row) return;
      if (['arrowright', 'arrowdown', 'arrowleft', 'arrowup'].includes(key)) {
        event.preventDefault();
        move(['arrowright', 'arrowdown'].includes(key) ? 1 : -1);
      } else if (!event.repeat && !event.shiftKey) {
        if (key === 's' && pending(row)) mark(row, 'registered');
        if (key === 'f' && pending(row)) mark(row, 'full');
        if (key === 'r' && !pending(row)) mark(row, 'open');
      }
    });

    function buildChecklist(rows, activeId, busy) {
      const box = el('div', '', 'scroll');
      for (const [course, list] of grouped(rows)) {
        const group = el('section', '', 'group');
        const head = el('div', '', 'group-head');
        const doneCount = list.filter(r => r.state === 'registered').length;
        head.append(el('span', list[0].title || course), el('small', doneCount + '/' + list.length));
        group.append(head);
        for (const r of list) {
          const item = el('div', '', 'sec-row' + (r.id === activeId ? ' current' : ''));
          item.onclick = () => choose(r.id, 'focus');
          const dot = el('span', '', 'dot ' + r.state);
          const main = el('div', '', 'sec-main');
          const sub =
            view === 'focus' && r.id === activeId
              ? r.schedule || r.instructor || ''
              : r.swap
              ? 'Swap: ' + r.swap.label
              : r.recovery || r.schedule || r.instructor || '';
          main.append(
            el('div', r.id + (r.state === 'full' ? ' · Full' : r.state === 'registered' ? ' ✓' : ''), 'sec-id'),
            el('div', sub, 'sec-sub'),
          );
          if (r.availability) main.append(el('div', r.availability, 'sec-sub'));
          item.append(dot, main);
          if (r.code) {
            const com = button(
              String(r.code) + ' ⧉',
              e => {
                e.stopPropagation();
                writeClipboard(String(r.code), com, String(r.code) + ' ⧉', '✓');
              },
              'mini-btn',
              'Quick copy COM ' + r.code,
            );
            item.append(com);
          }
          const quick = button(
            r.state === 'registered' ? '↩' : '✓',
            e => {
              e.stopPropagation();
              mark(r, r.state === 'registered' ? 'open' : 'registered');
            },
            'mini-btn' + (r.state === 'registered' ? '' : ' ok'),
            r.state === 'registered' ? 'Reopen ' + r.id : 'Mark ' + r.id + ' selected',
          );
          quick.disabled = busy;
          item.append(quick);
          group.append(item);
        }
        box.append(group);
      }
      return box;
    }

    function buildSummary(rows) {
      const box = el('div', '', 'scroll');
      box.tabIndex = 0;
      box.setAttribute('role', 'region');
      box.setAttribute('aria-label', 'Section summary');
      const selectedRows = rows.filter(r => r.state === 'registered');
      const fullRows = rows.filter(r => r.state === 'full');
      const openRows = rows.filter(pending);

      const kpis = el('div', '', 'kpis');
      const kpi = (n, label, cls = '') => {
        const card = el('div', '', 'kpi ' + cls);
        card.append(el('strong', String(n)), el('small', label));
        return card;
      };
      kpis.append(
        kpi(selectedRows.length, 'Selected', 'ok'),
        kpi(fullRows.length, 'Full', fullRows.length ? 'full' : ''),
        kpi(openRows.length, 'Pending'),
      );
      box.append(kpis);

      const tools = el('div', '', 'tools');
      const comText = selectedRows.filter(r => r.code).map(r => r.code).join('\n');
      if (comText) {
        const copyComs = button(
          'Copy selected COMs',
          () => writeClipboard(comText, copyComs, 'Copy selected COMs', 'Copied COMs ✓'),
        );
        tools.append(copyComs);
      }
      const reviewText = [
        data.name + ' · ' + selectedRows.length + '/' + rows.length + ' selected',
        ...rows.map(r => {
          const tag = r.state === 'registered' ? '[Selected]' : r.state === 'full' ? '[Full]' : '[Pending]';
          const code = r.code ? ' (COM ' + r.code + ')' : '';
          const note = r.swap ? ' → Swap: ' + r.swap.label : r.recovery ? ' → ' + r.recovery : '';
          return tag + ' ' + r.id + code + note;
        }),
      ].join('\n');
      const copyReview = button(
        'Copy review',
        () => writeClipboard(reviewText, copyReview, 'Copy review', 'Copied ✓'),
      );
      tools.append(copyReview);
      box.append(tools);

      const addSection = (title, list) => {
        if (!list.length) return;
        const group = el('section', '', 'group');
        const head = el('div', '', 'group-head');
        head.append(el('span', title), el('small', String(list.length)));
        group.append(head);
        for (const r of list) {
          const item = el('div', '', 'sec-row');
          item.onclick = () => choose(r.id, 'focus');
          const main = el('div', '', 'sec-main');
          main.append(
            el('div', r.id + (r.code ? ' · COM ' + r.code : ''), 'sec-id'),
            el('div', r.swap ? 'Swap: ' + r.swap.label + ' · ' + r.swap.detail : r.recovery || r.schedule || r.title, 'sec-sub'),
          );
          if (r.availability) main.append(el('div', r.availability, 'sec-sub'));
          item.append(el('span', '', 'dot ' + r.state), main);
          group.append(item);
        }
        box.append(group);
      };
      addSection('Needs attention (Full)', fullRows);
      addSection('Still pending', openRows);
      addSection('Selected', selectedRows);

      const openTabulr = button(
        'Open full editor in Tabulr ↗',
        () => window.focus(),
        'link',
      );
      box.append(openTabulr);
      return box;
    }

    function paint() {
      const {rows, theme, name, sync, busy} = data;
      if (!rows.length) { close(); send('', 'closed'); return; }
      if (data.undo && !rows.some(r => r.id === data.undo)) data.undo = null;
      if (advance && !rows.some(r => r.id === advance)) advance = null;
      const active = doc.activeElement?.className;
      const style = doc.body.style;
      for (const [key, value] of Object.entries(theme)) style.setProperty('--' + key, value);

      let row = rows.find(r => r.id === current);
      if (advance && row?.id === advance && row.state === 'registered') {
        const i = rows.indexOf(row);
        row = rows.slice(i + 1).concat(rows.slice(0, i)).find(pending) ||
          rows.find(r => r.state === 'full') || row;
        advance = null;
      }
      if (swapped && !row) row = rows.find(r => r.id === swapped);
      if (row?.id === swapped) swapped = null;
      row ||= rows.find(pending) || rows[0];
      current = row.id;

      const selected = rows.filter(r => r.state === 'registered').length;
      const fullCount = rows.filter(r => r.state === 'full').length;

      const head = el('header');
      const brandGroup = el('div', '', 'brand-group');
      const brand = button('Tabulr ↗', () => window.focus(), 'link', 'Return to Tabulr · ' + name);
      brandGroup.append(brand, el('span', selected + ' / ' + rows.length + ' selected'));
      const metaGroup = el('div', '', 'meta-group');
      metaGroup.append(el('span', sync, 'pill'));
      if (data.undo) {
        const target = data.undo;
        const back = button('↶ Undo', () => {
          if (data?.undo === target) undo();
        }, 'link undo-mark', 'Undo mark for ' + target);
        back.disabled = busy;
        metaGroup.append(back);
      }
      head.append(brandGroup, metaGroup);
      head.setAttribute('aria-live', 'polite');

      const track = el('div', '', 'track');
      const bar = el('div');
      bar.style.width = (selected * 100 / rows.length) + '%';
      track.append(bar);

      const tabs = el('div', '', 'tabs');
      for (const [id, label] of [
        ['focus', 'Focus'],
        ['list', 'All (' + rows.length + ')'],
        ['summary', fullCount ? 'Summary (' + fullCount + ')' : 'Summary'],
      ]) {
        const tab = button(label, () => { view = id; paint(); }, view === id ? 'active' : '');
        tabs.append(tab);
      }

      const courses = grouped(rows);
      const optgroups = [];
      for (const [course, list] of courses) {
        const group = el('optgroup');
        group.label = list[0].title || course;
        for (const r of list) {
          const suffix = r.state === 'registered' ? ' ✓' : r.state === 'full' ? ' · Marked full' : '';
          const report = r.availability?.split(' · ')[0];
          const status = report ? ' · ' + (report === 'Out of date' ? 'Stale' : report) : '';
          const option = el('option', r.id + suffix + status);
          option.title = r.id + suffix + (r.availability ? ' · Reported ' + r.availability : '');
          option.value = r.id;
          group.append(option);
        }
        optgroups.push(group);
      }
      picker.replaceChildren(...optgroups);
      picker.value = current;
      picker.title = picker.selectedOptions[0]?.title || current;
      picker.classList.toggle('dense', (picker.selectedOptions[0]?.text.length || 0) > 25);

      const card = el('div', '', 'card');
      const nav = el('nav');
      nav.append(
        button('‹', () => move(-1), 'prev', 'Previous section'),
        picker,
        button('›', () => move(1), 'next', 'Next section'),
      );
      const info = el('article');
      const details = el('div');
      const statusText = row.state === 'registered' ? 'Selected ✓' : row.state === 'full' ? 'Marked full' : 'Pending';
      const statusCls = row.state === 'registered' ? 'ok' : row.state === 'full' ? 'full' : '';
      const heading = el('div', '', 'row');
      heading.append(
        el('div', row.schedule || row.title, 'title-line truncate'),
        el('span', statusText, 'pill status-pill ' + statusCls),
      );
      details.append(
        heading,
        el('small', row.instructor || row.title, 'truncate'),
      );
      if (row.availability) details.append(el('small', row.availability.startsWith('Out of date') ? row.availability : 'Reported ' + row.availability, 'report'));
      details.title = [row.title, row.schedule, row.instructor, row.availability].filter(Boolean).join('\n');
      info.append(details);

      const copies = el('div', '', 'copies');
      const shortCode = shortCodeOf(row);
      if (shortCode) {
        const copy = button(shortCode + ' ⧉', () =>
          writeClipboard(shortCode, copy, shortCode + ' ⧉', shortCode + ' ✓'),
          'copy-course',
          'Copy ' + shortCode,
        );
        copies.append(copy);
      }
      if (row.code) {
        const codeStr = String(row.code);
        const copy = button('COM ' + codeStr + ' ⧉', () =>
          writeClipboard(codeStr, copy, 'COM ' + codeStr + ' ⧉', 'COM ' + codeStr + ' ✓'),
          'copy-com',
          'Copy COM ' + codeStr,
        );
        copies.append(copy);
      }
      info.append(copies);

      const actions = el('footer');
      actions.title = '← → Move · S Selected · F Full · R Reopen · Ctrl/⌘ Z Undo mark';
      if (pending(row)) {
        actions.append(
          button('✓ Selected', () => mark(row, 'registered'), 'primary'),
          button('Full', () => mark(row, 'full'), 'full'),
        );
      } else {
        actions.append(
          button(row.state === 'full' ? 'Reopen' : 'Undo selected', () => mark(row, 'open'), 'undo'),
        );
        if (row.swap) {
          actions.append(button('Swap to ' + row.swap.label, () => swap(row), 'primary'));
        } else if (row.state === 'full') {
          actions.append(
            button(
              row.recovery ? 'Review ↗' : 'Repairs ↗',
              () => { view = 'summary'; paint(); },
              'primary',
            ),
          );
        } else if (rows.some(pending)) {
          actions.append(button('Next pending', () => choose(rows.find(pending).id), 'primary'));
        }
      }
      for (const action of actions.children) action.disabled = busy;

      card.append(nav, info);
      if (row.swap) {
        card.append(el('div', 'Backup swap: ' + row.swap.label + ' · ' + row.swap.detail, 'callout'));
      } else if (row.recovery) {
        card.append(el('div', row.recovery, 'callout'));
      }
      card.append(actions);

      const nodes = [head, track, tabs];
      if (view === 'list') {
        nodes.push(buildChecklist(rows, current, busy));
      } else if (view === 'summary') {
        nodes.push(buildSummary(rows));
      } else {
        nodes.push(card, buildChecklist(rows, current, busy));
      }
      if (view !== 'summary') nodes.push(el('div', '← → Move · S Selected · F Full · R Reopen · Ctrl/⌘ Z Undo', 'hints'));
      const oldTop = doc.querySelector('.scroll')?.scrollTop || 0;
      doc.body.replaceChildren(...nodes);
      const list = doc.querySelector('.scroll');
      if (view === previousView) list.scrollTop = oldTop;
      if (view !== previousView || current !== previousId) {
        list.querySelector('.current')?.scrollIntoView({block: 'nearest'});
      }
      previousView = view;
      previousId = current;
      if (active) doc.getElementsByClassName(active)[0]?.focus({preventScroll: true});
    }

    panel = {win, paint};
    win.addEventListener('pagehide', () => {
      if (panel?.win === win) { panel = data = null; send('', 'closed'); }
    }, {once: true});
    paint();
    return floating ? 'floating' : 'popup';
  }

  window.addEventListener('pagehide', close);
  window.tabulrRegistration = {open, render, close};
})();
