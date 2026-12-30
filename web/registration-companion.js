// A view of the live editor session. No second Flutter app, storage or ERP access.
(() => {
  const css = `
    * { box-sizing: border-box }
    body { margin: 0; padding: 10px 14px; background: var(--bg); color: var(--ink);
      font: 14px/1.35 system-ui, sans-serif; font-variant-numeric: tabular-nums }
    header, nav, footer, article { display:flex; align-items:center; gap:8px }
    header { font-size: 12px; justify-content:space-between; margin-bottom:8px }
    small { font-size:12px; opacity:.82 }
    .track { height:3px; background:var(--wash); margin-bottom:10px }
    .track div { background:var(--accent); height:100% }
    button, select { font:inherit; font-weight:600; color:inherit; background:var(--wash);
      cursor:pointer; border:0; border-radius:9px; padding:7px 10px; min-height:34px }
    button:hover { box-shadow:inset 0 0 0 1px currentColor }
    :focus-visible { outline:2px solid var(--accent); outline-offset:2px }
    :disabled { opacity:.55; cursor:default }
    select { min-width:0; flex:1; width:100%; font-size:16px; letter-spacing:-.025em }
    option { background:var(--bg); color:var(--ink) }
    nav button { font-size:20px; line-height:1; width:34px }
    article { justify-content:space-between; margin:8px 0; min-height:32px }
    article div { min-width:0; flex:1 }
    .truncate { white-space:nowrap; overflow:hidden; text-overflow:ellipsis; display:block }
    article button { color:var(--accent); font-size:13px }
    footer button { flex:1 }
    .primary { background:var(--accent); color:var(--on); flex:2 }
    .full { color:var(--danger) }
    .link { background:none; color:var(--accent); font-size:12px; padding:3px 0; min-height:24px }
    @media (pointer:coarse) { button, select, .link { min-height:44px } nav button { width:44px } }
    @media (max-width:290px) {
      body { padding:8px } article { flex-wrap:wrap } article div { flex-basis:100% }
      footer { flex-wrap:wrap } nav, footer { gap:4px }
    }
    @media (max-height:170px) and (min-width:291px) {
      header > :not(.undo-mark), header:not(:has(.undo-mark)), .track, article div { display:none }
      header { margin:0; position:absolute; top:51px; right:12px }
      header:has(.undo-mark) ~ article { padding-right:54px }
      article { margin:6px 0 } article button { flex:1 }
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
        ? await window.documentPictureInPicture.requestWindow({width:356, height:204})
        : window.open('', '_blank', 'popup,width=356,height=215,resizable=yes');
    } catch (_) {
      // A failed request may have consumed the activation. Ask for a fresh click.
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
    const button = (label, run, cls, title) => {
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
    let current, advance, swapped;
    const pending = row => row.state === 'open';
    function choose(id) {
      current = id;
      advance = null;
      paint();
    }
    function move(step) {
      const rows = data.rows;
      const index = rows.findIndex(r => r.id === current);
      choose(rows[(index + rows.length + step) % rows.length].id);
    }
    picker.onchange = () => choose(picker.value);
    function mark(row, state) {
      if (panel?.win !== win || data.busy || row.id !== current || !data.rows.includes(row)) return;
      advance = state === 'registered' ? row.id : null;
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
      if (event.target === picker && !['arrowleft', 'arrowright'].includes(key)) return;
      const row = data.rows.find(r => r.id === current);
      if (!row) return;
      if (['arrowright','arrowdown','arrowleft','arrowup'].includes(key)) {
        event.preventDefault();
        move(['arrowright','arrowdown'].includes(key) ? 1 : -1);
      } else if (!event.repeat && !event.shiftKey) {
        if (key === 's' && pending(row)) mark(row, 'registered');
        if (key === 'f' && pending(row)) mark(row, 'full');
        if (key === 'r' && !pending(row)) mark(row, 'open');
      }
    });
    function paint() {
      const {rows, theme, name, sync, busy} = data;
      if (!rows.length) { close(); send('', 'closed'); return; }
      if (data.undo && !rows.some(r => r.id === data.undo)) data.undo = null;
      if (advance && !rows.some(r => r.id === advance)) advance = null;
      const active = doc.activeElement?.className;
      const style = doc.body.style;
      for (const [key, value] of Object.entries(theme)) style.setProperty('--' + key, value);
      style.setProperty('--wash', 'color-mix(in srgb, var(--ink) 9%, transparent)');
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
      const head = el('header');
      const brand = button('Tabulr ↗', () => window.focus(), 'link', 'Return to Tabulr · ' + name);
      head.append(brand, el('span', selected + ' / ' + rows.length + ' selected'), el('small', sync));
      if (data.undo) {
        const target = data.undo;
        const back = button('↶ Undo', () => {
          if (data?.undo === target) undo();
        }, 'link undo-mark', 'Undo mark for ' + target);
        back.disabled = busy;
        head.append(back);
      }
      head.setAttribute('aria-live', 'polite');
      const track = el('div', '', 'track');
      const bar = el('div');
      bar.style.width = (selected * 100 / rows.length) + '%';
      track.append(bar);
      const nav = el('nav');
      const courses = new Map();
      for (const r of rows) {
        if (!courses.has(r.course)) {
          const group = el('optgroup');
          group.label = r.title || r.course;
          courses.set(r.course, group);
        }
        const suffix = r.state === 'registered' ? ' ✓' : r.state === 'full' ? ' · Full' : '';
        const option = el('option', r.id + suffix);
        option.value = r.id;
        courses.get(r.course).append(option);
      }
      picker.replaceChildren(...courses.values());
      picker.value = current;
      nav.append(button('‹', () => move(-1), 'prev', 'Previous section'), picker,
        button('›', () => move(1), 'next', 'Next section'));
      const info = el('article');
      const details = el('div');
      details.append(el('div', row.schedule || row.title, 'truncate'),
        el('small', (row.swap && row.swap.label + ' · ' + row.swap.detail) || row.recovery || row.instructor || row.title, 'truncate'));
      details.title = [row.title, row.schedule, row.instructor].filter(Boolean).join('\n');
      info.append(details);
      function addCopy(value, label, cls) {
        const copy = button(label + ' ⧉', async () => {
          try {
            await win.navigator.clipboard.writeText(value);
            if (!copy.isConnected) return;
            copy.textContent = label + ' ✓';
            win.setTimeout(() => { copy.textContent = label + ' ⧉'; }, 1500);
          } catch (_) {
            const input = el('input');
            input.readOnly = true;
            input.value = value;
            input.size = 8;
            copy.replaceWith(input);
            input.select();
          }
        }, cls, 'Copy ' + label);
        info.append(copy);
      }
      const course = row.course?.trim().split(/\s+/).pop();
      if (course) {
        const shortCode = course.match(/[a-z]\d{3}[a-z]?$/i)?.[0] || course;
        addCopy(shortCode, shortCode, 'copy-course');
      }
      if (row.code) addCopy(String(row.code), 'COM ' + row.code, 'copy-com');
      const actions = el('footer');
      actions.title = '← → Move · S Selected · F Full · R Reopen · Ctrl/⌘ Z Undo mark';
      if (pending(row)) {
        actions.append(button('✓ Selected', () => mark(row, 'registered'), 'primary'),
          button('Full', () => mark(row, 'full'), 'full'));
      } else {
        actions.append(button(row.state === 'full' ? 'Reopen' : 'Undo selected',
          () => mark(row, 'open'), 'undo'));
        if (row.swap) actions.append(button('Swap to ' + row.swap.label, () => swap(row), 'primary'));
        else if (row.state === 'full') actions.append(button(row.recovery ? 'Review ↗' : 'Repairs ↗', () => window.focus(), 'primary'));
        else if (rows.some(pending)) actions.append(button('Next pending', () =>
          choose(rows.find(pending).id), 'primary'));
      }
      for (const action of actions.children) action.disabled = busy;
      doc.body.replaceChildren(head, track, nav, info, actions);
      if (active) doc.getElementsByClassName(active)[0]?.focus({preventScroll:true});
    }
    panel = {win, paint};
    win.addEventListener('pagehide', () => {
      if (panel?.win === win) { panel = data = null; send('', 'closed'); }
    }, {once:true});
    paint();
    return floating ? 'floating' : 'popup';
  }
  window.addEventListener('pagehide', close);
  window.tabulrRegistration = {open, render, close};
})();
