// node score.js run.jsonl [labels.json] -> accuracy for now / header / model / proposed
const fs = require('fs');
const L = require(process.argv[3] || __dirname + '/labels-CS_F211.json');
const rows = fs.readFileSync(process.argv[2], 'utf8').trim().split('\n').map(JSON.parse);
// A term is right only when both the academic year and the semester match.
const term = (g) => (g.acad_year ? `${g.acad_year}/${g.semester ?? '?'}` : null);
const pick = {
  now: (r) => ({ exam: r.now.exam, term: term(r.now), paper: null }),
  header: (r) => ({ exam: r.header.exam, term: term(r.header), paper: null }),
  model: (r) => r.model && !r.model.error ? { exam: r.model.exam, term: term(r.model), paper: r.model.is_paper } : {},
  proposed: (r) => ({ exam: r.proposed.exam, term: term(r.proposed), paper: r.proposed.is_paper }),
};
for (const [name, f] of Object.entries(pick)) {
  const c = { term: [0, 0, 0], exam: [0, 0, 0], paper: [0, 0, 0] }; // right, wrong, none
  for (const r of rows) {
    const l = L[r.id], g = f(r);
    if (l.paper && l.acad_year) c.term[g.term == null ? 2 : g.term === term(l) ? 0 : 1]++;
    if (l.paper && l.exam) c.exam[g.exam == null ? 2 : g.exam === l.exam ? 0 : 1]++;
    c.paper[g.paper == null ? 2 : g.paper === l.paper ? 0 : 1]++;
  }
  const fmt = ([a, b, n]) => `${a} right / ${b} wrong / ${n} none`;
  console.log(`${name.padEnd(9)} term: ${fmt(c.term)}   exam: ${fmt(c.exam)}   paper?: ${fmt(c.paper)}`);
}
const ms = rows.map((r) => r.ms).filter((m) => m > 50);
if (ms.length) console.log(`model time: median ${ms.sort((a, b) => a - b)[ms.length >> 1]} ms over ${ms.length} calls`);
