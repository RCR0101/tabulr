import test from 'node:test';
import assert from 'node:assert/strict';
import { runInNewContext } from 'node:vm';
import { VIEW_HTML } from '../src/view.js';

// Run the embedded page with only the small DOM surface it needs. Exercise
// the actual postMessage handler and click callbacks without a live MCP host.
function render(data, width = 900) {
  const listeners = {}, messages = [];
  class Element {
    constructor(tag) { this.tag = tag; }
    children = [];
    style = { setProperty: (k, v) => { this.style[k] = v; } };
    dataset = {};
    set textContent(s) { this.children = []; this.text = s; }
    append(...items) { this.children.push(...items); }
    setAttribute(k, v) { this[k] = v; }
    focus() {}
    get all() { return [this, ...this.children.flatMap((c) => c.all)]; }
    get words() { return this.all.map((e) => e.text).join(' '); }
    querySelectorAll() { return this.all.filter((e) => e.role === 'tab'); }
  }
  const app = new Element('main');
  const window = { innerWidth: width, parent: { postMessage: (m) => messages.push(m) }, addEventListener: (k, fn) => { listeners[k] = fn; } };
  const document = { createElement: (t) => new Element(t), getElementById: () => app,
    documentElement: { scrollWidth: width }, body: { getBoundingClientRect: () => ({ height: 640 }) } };
  runInNewContext(VIEW_HTML.split('<script>')[1].split('</script>')[0], { document, window });
  listeners.message({ source: window.parent, data: { method: 'ui/notifications/tool-result',
    params: { content: [{ type: 'text', text: JSON.stringify(data) }] } } });
  return { app, messages };
}

const link = 'https://tabulr.net/s/test';
const a = { course: 'A', section: 'P1', times: ['T 1PM,2PM'] };
const b = { course: 'B', section: 'L1', times: ['M 10AM'] };
test('switching tabs preserves course colour, marks freed hours and opens the selected copy', () => {
  const { app, messages } = render({
    options: [{ sections: [a, b] }, { sections: [b, { ...a, section: 'P2', times: ['Th 1PM,2PM'] }], open_in_tabulr: link }],
    differences: [{ course: 'A', from: 'P1', to: 'P2', instructor_changed: true }],
  });
  const color = () => app.all.find((e) => e.className === 'block' && e.words.includes('A')).style['--edge'];
  const first = color();
  app.querySelectorAll()[1].onclick();
  assert.equal(first, color());
  assert.match(app.words, /P1 → P2/);
  assert.equal(app.all.filter((e) => e.className === 'cell freed').length, 2);
  app.all.find((e) => e.className === 'open').onclick();
  assert.equal(messages.at(-1).params.url, link);
});

test('a compact view names unknowns, moves, exam warnings and the study window', () => {
  const { app } = render({ sections: [a], draft: true, changes: [], study: { dates: { '2026-10-05': ['1PM–3PM'] }, duration: 2 },
    moves: [{ course: 'A', from: 'P2', to: 'P1', was: ['Th 1PM'], now: ['T 1PM'] }],
    exam_crunch: ['2 midsems'], registration: [{ code: 'A', sections: ['P1'], units: 4 }], times_unknown: ['B'] }, 320);
  for (const text of ['Time unknown for B', 'Draft', 'P2 → P1', '2 midsems', '1PM–3PM']) assert.ok(app.words.includes(text));
});

test('no-repair answers show the blocking meetings and direct fits open exact instructor links', () => {
  const changes = [{ type: 'lab', fits: [], clash: [{ sections: ['P2'], times: 'Th 1PM', clashes_with: ['OOP P3'] }] }];
  assert.match(render({ options: [], changes }).app.words, /overlaps OOP P3/);
  changes[0].fits.push({ sections: ['P4 (One)', 'P5 (Two)'], section_links: { P4: link, P5: link + '5' } });
  const { app, messages } = render({ changes });
  app.all.find((e) => e.text === 'P5 (Two)').onclick();
  assert.equal(messages.at(-1).params.url, link + '5');
});
