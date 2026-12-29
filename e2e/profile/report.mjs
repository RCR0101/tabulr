/**
 * Turns the .cpuprofile files into one page: a ranked list of paths, a flame
 * graph for each, and the functions that cost the most.
 *
 *   node profile/report.mjs        writes report.html in test-results/profile,
 *                                  test-results/interactions and test-results/firebase
 */
import { SourceMap } from 'node:module';
import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';

const RESULTS = new URL('../test-results/', import.meta.url).pathname;
const BUILD = new URL('../../build/web-profile/', import.meta.url).pathname;
const KINDS = ['Tabulr', 'Flutter', 'Graphics', 'Data', 'Other'];

const maps = {};
/** "file.dart:line" of the function that starts here. Its first map entry sits a few bytes in. */
function sourceOf(file, line, start) {
  maps[file] ??= existsSync(`${BUILD}${file}.map`) ? new SourceMap(JSON.parse(readFileSync(`${BUILD}${file}.map`, 'utf8'))) : { findEntry: () => ({}) };
  for (let i = 0; i <= 96; i += 3) {
    const e = maps[file].findEntry(line, start + i);
    if (e.originalSource && e.generatedColumn >= start) return `${e.originalSource}:${e.originalLine + 1}`;
  }
  return null;
}

const places = new Map();
/** [kind, place] of a frame: whose code it is, and the Dart line where known. */
export function frame({ functionName: name, url, lineNumber, columnNumber }) {
  if (/skwasm|canvaskit/i.test(url) || /ImageBitmap|^(gl|getShader|getProgram|getContext|texImage|compileShader|linkProgram|readPixels)/.test(name)) return ['Graphics', url.split('/').pop()];
  if (/firebase|firestore/.test(url)) return ['Data', url.split('/').pop()];
  const file = /main\.dart\.(wasm|js[^?]*)$/.exec(url)?.[0];
  if (!file) return ['Other', url.split('/').pop().replace(/\?.*/, '') + (lineNumber >= 0 ? `:${lineNumber + 1}` : '')];
  const key = `${file}:${lineNumber}:${columnNumber}`;
  if (!places.has(key)) {
    const source = sourceOf(file, lineNumber, columnNumber) ?? /(?:file|org-dartlang-\w+):\S*?\.dart:\d+/.exec(name)?.[0] ?? '';
    const own = /timetable_maker\/(lib\/.*)/.exec(source)?.[1], pub = /(?:pub\.dev|git)\/([^/]+)\/lib\/(.*)/.exec(source);
    const kind = own ? 'Tabulr' : /firebase|firestore|shared_pref/.test(source) || /lib\/convert\//.test(source) || /json/i.test(name) ? 'Data'
      : /skwasm/.test(source) ? 'Graphics' : pub || /packages\/flutter|web_ui|lib\/ui\/|flutter_web/.test(source) ? 'Flutter' : 'Other';
    places.set(key, [kind, own ?? (pub ? `${pub[1]}/${pub[2]}` : source.replace(/^.*?(?=packages\/|lib\/)/, ''))]);
  }
  return places.get(key);
}

export function read(name, profile) {
  const nodes = new Map(profile.nodes.map((n) => [n.id, { n, self: 0 }]));
  let busy = 0, block = 0, longest = 0, blocked = 0;
  const end = () => { longest = Math.max(longest, block); if (block > 50_000) blocked += block - 50_000; block = 0; };
  profile.samples.forEach((id, i) => {
    // timeDeltas[i] is the time before sample i, so it belongs to the one before.
    const dt = Math.max(0, profile.timeDeltas[i + 1] ?? 0), node = nodes.get(id);
    node.self += dt;
    if (node.n.callFrame.functionName === '(idle)') return end();
    busy += dt; block += dt;
  });
  end();
  const kinds = {}, functions = new Map();
  /** Calls to the same function from the same place become one bar. */
  const merge = (list, above) => {
    const groups = new Map();
    for (const x of list) {
      const c = x.n.callFrame;
      if (c.functionName === '(idle)') continue;
      const [kind, at] = frame(c), label = c.functionName || '(anonymous)', key = `${label}|${at}`;
      const g = groups.get(key) ?? { label, kind, at, self: 0, kids: [] };
      g.self += x.self; g.kids.push(...(x.n.children ?? []).map((k) => nodes.get(k)));
      groups.set(key, g);
    }
    return [...groups].map(([key, g]) => {
      const kids = merge(g.kids, new Set(above).add(key));
      const total = g.self + kids.reduce((a, k) => a + k.total, 0);
      kinds[g.kind] = (kinds[g.kind] ?? 0) + g.self;
      const f = functions.get(key) ?? { label: g.label, kind: g.kind, at: g.at, self: 0, total: 0 };
      f.self += g.self; if (!above.has(key)) f.total += total; // recursion counts once
      functions.set(key, f);
      return { l: g.label, k: KINDS.indexOf(g.kind), a: g.at, s: g.self, total, c: kids };
    }).sort((a, b) => b.total - a.total);
  };
  const root = nodes.get(profile.nodes[0].id);
  const tree = merge((root.n.children ?? []).map((k) => nodes.get(k)), new Set());
  const slim = (l) => l.filter((x) => x.total > busy / 1500).map(({ c, total, s, ...x }) => ({ ...x, t: +(total / 1e3).toFixed(2), s: +(s / 1e3).toFixed(2), c: slim(c) }));
  const ms = (x) => +(x / 1e3).toFixed(1), all = [...functions.values()].map((f) => ({ ...f, self: ms(f.self), total: ms(f.total) }));
  return {
    name, busy: ms(busy), longest: ms(longest), blocked: ms(blocked), kinds: KINDS.map((k) => ms(kinds[k] ?? 0)), tree: slim(tree),
    self: all.toSorted((a, b) => b.self - a.self).slice(0, 25),
    ours: all.filter((f) => f.kind === 'Tabulr').sort((a, b) => b.total - a.total).slice(0, 25),
  };
}

const PAGE = String.raw`<!doctype html><meta charset="utf-8"><title>Tabulr profile</title><style>
:root{color-scheme:light;--bg:#fff;--ink:#191919;--ink2:#666;--line:#e7e7e7;--k0:#257de0;--k1:#c9c9c9;--k2:#f47230;--k3:#00b894;--k4:#e4e4e4;--on:#191919}
@media(prefers-color-scheme:dark){:root{color-scheme:dark;--bg:#191919;--ink:#efefef;--ink2:#9c9c9c;--line:#303030;--k0:#338ced;--k1:#5c5c5c;--k2:#e76624;--k3:#00a888;--k4:#3d3d3d;--on:#fff}}
body{font:14px/1.5 system-ui;background:var(--bg);color:var(--ink);margin:24px auto;padding:0 24px;max-width:1500px}h1{font-size:22px}h2{font-size:16px;margin:28px 0 8px}
p{color:var(--ink2);max-width:80ch}table{border-collapse:collapse;width:100%}td,th{padding:4px 10px;border-bottom:1px solid var(--line);text-align:right;font-variant-numeric:tabular-nums;white-space:nowrap}
td:first-child,th:first-child{text-align:left}th{color:var(--ink2);font-weight:500}td.at{color:var(--ink2);text-align:left;max-width:520px;overflow:hidden;text-overflow:ellipsis}
#paths button{all:unset;cursor:pointer;text-decoration:underline;text-underline-offset:3px}#paths tr[aria-current=true]{background:var(--line)}
.stack{display:flex;gap:2px;height:10px;width:260px}.stack i{border-radius:2px}.key span{margin-right:18px}.key i{display:inline-block;width:11px;height:11px;border-radius:2px;margin-right:6px}
#flame{position:relative;overflow:hidden}#flame b{position:absolute;height:19px;box-sizing:border-box;border:0 solid var(--bg);border-width:0 1px 1px 0;border-radius:2px;font:12px/18px system-ui;padding:0 4px;overflow:hidden;white-space:nowrap;cursor:pointer;color:var(--on)}
#flame b:hover,#flame b:focus{outline:2px solid var(--ink);z-index:1}#tip{min-height:42px;color:var(--ink2)}#tip strong{color:var(--ink)}.two{display:grid;grid-template-columns:repeat(auto-fit,minmax(560px,1fr));gap:28px}.wrap{overflow-x:auto}#list{max-height:45vh;overflow-y:auto}
</style><h1>Where Tabulr spends its time</h1><p id="how"></p><div class="key" id="key"></div>
<div class="wrap" id="list"><table id="paths"></table></div><h2 id="title"></h2><div id="tip"></div><div id="flame"></div><div class="two"><div class="wrap"><h2>Tabulr functions, with everything they call</h2><table id="ours"></table></div><div class="wrap"><h2>Busiest functions by themselves</h2><table id="self"></table></div></div>
<script>const D=/*DATA*/;const K=['Tabulr','Flutter','Graphics','Data and Firebase','Browser and other'],$=(i)=>document.getElementById(i),el=(t,x,p)=>{const e=document.createElement(t);if(x!=null)e.textContent=x;p?.append(e);return e};
$('how').textContent=D.how;K.forEach((k,i)=>{const s=el('span',null,$('key')),b=el('i',null,s);b.style.background='var(--k'+i+')';s.append(k)});
const head=(t,l)=>{t.replaceChildren();const r=el('tr',null,t);l.forEach(x=>el('th',x,r))};
head($('paths'),['Path','Busy ms','Longest freeze ms','Time frozen ms','Where']);let cur,zoom;
const ranked=[...D.paths].sort((a,b)=>b.longest-a.longest||b.busy-a.busy);ranked.forEach(p=>{const r=el('tr',null,$('paths'));p.row=r;const b=el('button',p.name,el('td',null,r));b.onclick=()=>show(p);[p.busy,p.longest,p.blocked].forEach(x=>el('td',Math.round(x),r));const s=el('div',null,el('td',null,r));s.className='stack';s.title=K.map((k,i)=>k+' '+Math.round(p.kinds[i])+' ms').join(', ');p.kinds.forEach((v,i)=>{if(v/p.busy<.01)return;const e=el('i',null,s);e.style.cssText='flex:'+v+';background:var(--k'+i+')'})});
const fn=(t,l)=>{head(t,['Function','Itself ms','With calls ms','Line']);l.forEach(f=>{const r=el('tr',null,t);el('td',f.label.slice(0,70),r);el('td',f.self,r);el('td',f.total,r);el('td',f.at,r).className='at'})};
function tree(i,x){Object.assign(D.paths[i],x);show(D.paths[i])}
function show(p){if(!p.tree){el('script',null,document.body).src='flames/'+D.paths.indexOf(p)+'.js';return}D.paths.forEach(x=>x.row.setAttribute('aria-current',x===p));cur=p;$('title').textContent=p.name+': click a bar to zoom in, click the top bar to go back';fn($('ours'),p.ours);fn($('self'),p.self);draw({l:p.name,k:4,a:'',t:p.busy,s:0,c:p.tree})}
function draw(top,up){const F=$('flame');F.replaceChildren();const W=F.clientWidth;let deep=0;const put=(x,left,d)=>{const w=x.t/top.t*W;if(w<2)return;deep=Math.max(deep,d);const b=el('b',w>30?x.l:'',F);b.tabIndex=0;b.style.cssText='left:'+left+'px;top:'+d*20+'px;width:'+w+'px;background:var(--k'+x.k+')';
b.onmouseenter=b.onfocus=()=>{$('tip').replaceChildren();el('strong',x.l,$('tip'));$('tip').append('  '+x.t.toFixed(1)+' ms with calls, '+x.s.toFixed(1)+' ms itself, '+(x.t/cur.busy*100).toFixed(1)+'% of this path');el('div',K[x.k]+(x.a?' · '+x.a:''),$('tip'))};b.onclick=()=>x===top?(up&&draw(...up)):draw(x,[top,up]);b.onkeydown=e=>e.key==='Enter'&&b.onclick();let at=left;x.c.forEach(c=>{put(c,at,d+1);at+=c.t/top.t*W})};put(top,0,0);F.style.height=(deep+1)*20+'px';zoom=[top,up]}
onresize=()=>zoom&&draw(...zoom);show(ranked[0])</script>`;

/** Documents read and written, as a flame graph: visit, page, then where the documents sit. */
function firebase() {
  const dir = new URL('../test-results/firebase/', import.meta.url).pathname;
  if (!existsSync(`${dir}rows.json`)) return;
  const node = (l, k, a = '') => ({ l, k, a, s: 0, t: 0, c: [] });
  const paths = new Map();
  for (const { path, kind, what, n } of JSON.parse(readFileSync(`${dir}rows.json`, 'utf8'))) {
    const p = paths.get(path) ?? { name: path, busy: 0, longest: 0, blocked: 0, kinds: [0, 0, 0, 0, 0], tree: [], self: [], ours: [] };
    paths.set(path, p);
    const k = kind === 'read' ? 0 : 2;
    p.busy += n; p.kinds[k] += n; p[kind === 'read' ? 'longest' : 'blocked'] += n;
    let list = p.tree;
    for (const l of [kind === 'read' ? 'reads' : 'writes', ...what.split('/')]) {
      let at = list.find((x) => x.l === l);
      if (!at) list.push(at = node(l, k, what));
      at.t += n; list = at.c;
    }
  }
  const all = [...paths.values()].sort((a, b) => b.busy - a.busy);
  const html = PAGE.replaceAll('Where Tabulr spends its time', 'What Tabulr reads and writes in Firebase').replace('Tabulr profile', 'Tabulr Firebase use')
    .replace("['Path','Busy ms','Longest freeze ms','Time frozen ms','Where']", "['Path','Documents','Read','Written','Mix']")
    .replace("['Tabulr','Flutter','Graphics','Data and Firebase','Browser and other']", "['Reads',,'Writes']")
    .replace("x.t.toFixed(1)+' ms with calls, '+x.s.toFixed(1)+' ms itself, '+(x.t/cur.busy*100).toFixed(1)+'% of this path'", "x.t+' documents'")
    .replace('<div class="two">', '<div class="two" hidden style="display:none">');
  const how = "One made-up student, on data the size of Hyderabad's. Counted as Firebase bills: each document sent to the app is a read, and a query that finds nothing still costs one. The checks inside the security rules are not included.";
  writeFileSync(`${dir}report.html`, html.replace('/*DATA*/', () => JSON.stringify({ how, paths: all }).replace(/</g, '\\u003c')));
  console.log('\nreads writes');
  for (const p of all) console.log(`${String(p.longest).padStart(5)} ${String(p.blocked).padStart(6)}  ${p.name}`);
  console.log(`\n${dir}report.html`);
}

/** One page for the recordings under [dir]. Each flame graph is a file of its own, loaded when picked. */
function cpu(dir) {
  if (!existsSync(dir)) return;
  const files = readdirSync(dir, { recursive: true }).filter((f) => f.endsWith('.cpuprofile')).sort();
  if (!files.length) return;
  const how = readdirSync(dir, { recursive: true }).find((f) => f.endsWith('how.txt'));
  rmSync(`${dir}flames`, { recursive: true, force: true });
  mkdirSync(`${dir}flames`);
  const paths = files.map((f, i) => {
    const { tree, self, ours, ...row } = read(f.replace(/^.*\//, '').slice(0, -11).replace(/^\d+ /, ''), JSON.parse(readFileSync(dir + f, 'utf8')));
    writeFileSync(`${dir}flames/${i}.js`, `tree(${i},${JSON.stringify({ tree, self, ours })})`);
    return row;
  });
  // The files are numbered before sorting, so the page keeps that order and only the table is ranked.
  const data = { how: how ? readFileSync(dir + how, 'utf8') : '', paths };
  writeFileSync(`${dir}report.html`, PAGE.replace('/*DATA*/', () => JSON.stringify(data).replace(/</g, '\\u003c')));
  for (const p of paths.toSorted((a, b) => b.longest - a.longest).slice(0, 40)) console.log(`${String(Math.round(p.busy)).padStart(6)} ms busy ${String(Math.round(p.longest)).padStart(5)} longest  ${p.name.padEnd(28)} ${KINDS.map((k, i) => `${k} ${Math.round(p.kinds[i])}`).join(', ')}`);
  console.log(`\n${paths.length} recordings: ${dir}report.html\n`);
}

if (process.argv[1]?.endsWith('report.mjs')) {
  firebase();
  cpu(`${RESULTS}profile/`);
  cpu(`${RESULTS}interactions/`);
}
