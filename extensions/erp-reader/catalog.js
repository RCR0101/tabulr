// Chrome serializes this function into an isolated world in the chosen tab.
// Keep it self-contained. Only use visible catalog controls. Never replay a
// request, inspect form secrets, or interact with planner/enrollment actions.
function installCatalogReader(key, origin) {
  if (location.origin !== origin || window.top.location.origin !== origin) return false;
  const visible = selector => [...document.querySelectorAll(selector)]
    .filter(e => e.getClientRects().length && !e.disabled);
  const text = e => (e?.innerText || '').trim().replace(/\s+/g, ' ');
  const body = () => text(document.body);
  const headings = () => visible('a[id*="GROUP_BOX_1$"]');
  const list = () => visible('a[id*="SSR_ALPHANUM_"]').length > 0 &&
    /Select subject code to display or hide course information|no courses offered for this selection/i.test(body());
  if (!list() || !/Birla Institute of Tech & Sci/i.test(body())) return false;
  const institution = visible('select').find(s =>
    [...s.options].some(o => o.text.trim() === 'Birla Institute of Tech & Sci'));
  if (institution && institution.selectedOptions[0]?.text.trim() !== 'Birla Institute of Tech & Sci') return false;

  const period = 15 * 60 * 1000;
  let live = true, busy = false, next = 0, lastContact = Date.now(), spec;
  let snapshots = [], skipped = [], current;
  globalThis.tabulrStopReader?.();
  function stop() {
    live = false;
    snapshots = [];
    clearInterval(watchdog);
    chrome.runtime.onMessage.removeListener(message);
    for (const name of events) window.removeEventListener(name, interrupt, true);
    window.removeEventListener('pagehide', stop);
    if (globalThis.tabulrStopReader === stop) delete globalThis.tabulrStopReader;
  }
  globalThis.tabulrStopReader = stop;
  // Avoid contending with the student's own clicks or form edits.
  const events = ['pointerdown', 'keydown'];
  const interrupt = e => { if (e.isTrusted) stop(); };
  for (const name of events) window.addEventListener(name, interrupt, true);
  window.addEventListener('pagehide', stop);
  const expired = () => Date.now() - lastContact > 180000;
  const watchdog = setInterval(() => { if (expired()) stop(); }, 30000);

  function check() {
    if (!live || expired() || !chrome.runtime.id || !document.body ||
        visible('input[type=password], [role=alertdialog]').length) throw Error();
  }
  function click(control) {
    check();
    if (!control?.isConnected || !control.getClientRects().length) throw Error();
    control.click();
  }
  const delay = ms => new Promise(resolve => setTimeout(resolve, ms));
  async function waitFor(test) {
    const deadline = Date.now() + 45000;
    do {
      await delay(450);
      check();
      if (test()) return;
    } while (Date.now() < deadline);
    throw Error();
  }
  const link = label => visible('a').find(a => text(a) === label);
  const byId = prefix => visible('a[id^="' + prefix + '$"]');
  const offerings = () => body().includes('Select Course Offering') && !!link('Return to Course List') &&
    !body().includes('Terms Offered');
  const terms = () => visible('select[id*="TERM_ALT"]')[0];
  async function back() {
    if (terms() && link('Return to Select Course Offering')) {
      click(link('Return to Select Course Offering'));
      await waitFor(offerings);
    }
    if (!list()) {
      click(link('Return to Course List'));
      await waitFor(list);
    }
  }

  async function course(code, campus, term) {
    const [sub, num] = code.split(' ');
    if (!list()) throw Error();
    const group = () => headings().find(a => text(a).split(' - ')[0] === sub);
    if (!group()) {
      const alpha = visible('a[id*="SSR_ALPHANUM_"]').find(a => text(a) === sub[0]);
      if (!alpha) return;
      click(alpha);
      await waitFor(() => headings().some(a => text(a).startsWith(sub[0])) ||
        /no subjects|no courses offered for this selection/i.test(body()));
    }
    if (!group()) return;
    // Course numbers repeat across departments and sometimes within one
    // department. Never infer campus or identity from the first matching row.
    function subjectRows() {
      let inGroup = false;
      const rows = [];
      for (const a of visible('a[id*="GROUP_BOX_1$"],a[id^="CRSE_NBR$"]')) {
        if (a.id.includes('GROUP_BOX')) inGroup = text(a).split(' - ')[0] === sub;
        else if (inGroup) rows.push(a);
      }
      return rows;
    }
    if (!subjectRows().length) {
      click(group());
      await waitFor(() => subjectRows().length || body().includes('No active courses offered'));
    }
    const count = () => subjectRows().filter(a => text(a) === num);
    // Disambiguate legacy catalog entries by campus and term. More than one
    // applicable entry is ambiguous, even if the section labels coincide.
    const candidates = count().length;
    if (!candidates || candidates > 8) return;
    let result;
    for (let i = 0; i < candidates; i++) {
      click(count()[i]);
      await waitFor(() => offerings() || terms() || link('Return to Course List') && body().includes('Course Detail'));
      const titleMatches = () => body().includes(code + ' - ');
      if (!titleMatches()) throw Error();
      if (offerings()) {
        const matches = byId('CAMPUS').filter(a => text(a) === campus + ' Campus');
        if (matches.length > 1) { await back(); return; }
        if (!matches.length) { await back(); continue; }
        click(matches[0]);
        await waitFor(() => !offerings() && (terms() || link('Return to Select Course Offering')));
      }
      const sameCampus = () => body().includes('Campus ' + campus + ' Campus');
      const select = terms();
      const option = select && [...select.options].find(o => o.text.trim().toUpperCase() === term);
      if (option && titleMatches() && sameCampus()) {
        if (result) { await back(); return; }
        check();
        select.value = option.value;
        select.dispatchEvent(new Event('change', {bubbles: true}));
        await delay(800);
        const show = visible('input[type=button]').find(b => b.value === 'Show Sections');
        click(show);
        const expected = code + ' Sections for ' + term;
        await waitFor(() => body().toUpperCase().includes(expected.toUpperCase()) && byId('CLASS_SECTION').length);
        if (!sameCampus() || !titleMatches()) throw Error();
        const sections = [];
        for (const a of byId('CLASS_SECTION')) {
          const parts = /^([A-Z]+\d+[A-Z]?)-[A-Z]+\s*\((\d+)\)$/i.exec(text(a));
          const status = a.closest('tr')?.querySelector('[id*="CLASS_STATUS"] img')?.alt;
          if (!parts || !['Open', 'Closed', 'Wait List'].includes(status)) continue;
          const id = code + ' ' + parts[1];
          if (sections.some(s => s.id === id)) throw Error();
          sections.push({id, status, number: parts[2]});
        }
        if (sections.length) result = {code, sections, at: Date.now()};
      }
      await back();
    }
    return result;
  }

  async function run(plan) {
    busy = true;
    const started = Date.now();
    snapshots = [];
    skipped = [];
    try {
      for (const code of plan.codes) {
        current = code;
        const data = await course(code, plan.campus, plan.term);
        check();
        if (data) snapshots.push(data);
        else skipped.push(code);
        await delay(900);
      }
      next = Math.max(started + period, Date.now() + 60000);
    } catch (_) {
      stop();
    } finally {
      busy = false;
      current = null;
    }
  }

  function message(msg, sender, reply) {
    if (sender.id !== chrome.runtime.id || sender.tab || msg.key !== key) return;
    if (!live || expired() || msg.type === 'stop') {
      stop();
      reply({state: 'ended'});
      return;
    }
    lastContact = Date.now();
    if (msg.type === 'detail') {
      const s = msg.data;
      const row = snapshots.flatMap(x => x.sections).find(x => x.id === s.id && x.number === s.number);
      if (row && s.campus === spec.campus && s.term === spec.term && row.status === s.status) {
        row.seats = s.seats;
        row.capacity = s.capacity;
        reply(true);
      } else reply(false);
      return;
    }
    const p = msg.plan;
    if (msg.type !== 'read' || !p || !['Pilani','Hyderabad','Goa'].includes(p.campus) ||
        typeof p.term !== 'string' || !/^(FIRST|SECOND) SEMESTER 20\d\d-20\d\d$/.test(p.term) ||
        !Array.isArray(p.codes) || !p.codes.length || p.codes.length > 40 ||
        !p.codes.every(c => typeof c === 'string' && /^[A-Z]{2,8} [A-Z]\d{3}(?:[A-Z]|-\d)?$/.test(c)) ||
        new Set(p.codes).size !== p.codes.length ||
        (spec && JSON.stringify(spec) !== JSON.stringify(p))) {
      stop();
      reply({state: 'ended'});
      return;
    }
    spec = p;
    if (!busy && Date.now() >= next) run(p);
    // Keep ERP class numbers inside the reader for matching detail pages.
    const results = snapshots.map(({code, at, sections}) => ({
      code, at, sections: sections.map(({id, status, seats, capacity}) => ({id, status, seats, capacity})),
    }));
    reply({state: busy ? 'checking' : 'connected', current, next, snapshots: results, skipped});
  }
  chrome.runtime.onMessage.addListener(message);
  return true;
}

// An optional, separate class-detail tab supplies the exact count. Only run
// after a toolbar click. Don't send the title, instructor, student or source URL.
function readClassDetail(origin) {
  if (location.origin !== origin || window.top.location.origin !== origin) return null;
  const value = suffix => {
    const field = document.getElementById('SSR_CLS_DTL_WRK_' + suffix);
    if (!field?.getClientRects().length || !/^\d{1,5}$/.test(field.innerText.trim())) return null;
    return Number(field.innerText.trim());
  };
  const seats = value('AVAILABLE_SEATS'), capacity = value('ENRL_CAP');
  if (seats === null || capacity === null || seats > capacity) return null;
  const body = document.body.innerText.replace(/\s+/g, ' ');
  const course = /Class Details ([A-Z]{2,8} [A-Z]\d{3}(?:[A-Z]|-\d)?) - ([A-Z]+\d+[A-Z]?)\b/.exec(body);
  const term = /\| ((?:FIRST|SECOND) SEMESTER 20\d\d-20\d\d) \|/i.exec(body);
  const campus = /Campus (Hyderabad|Pilani|Goa) Campus/.exec(body);
  const section = /Status (Open|Closed|Wait List) Class Number (\d+)/.exec(body);
  if (!course || !campus || !section || !term) return null;
  return {id: course[1] + ' ' + course[2], campus: campus[1], term: term[1].toUpperCase(),
    status: section[1], number: section[2], seats, capacity};
}
