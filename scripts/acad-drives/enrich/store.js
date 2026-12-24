// What a run keeps on this Mac: every page and raw answer, and the review list.
const fs = require('fs');

/** An append-only file of { key, … } lines; the last line for a key wins. */
function openStore(file, { fresh = false } = {}) {
  const saved = new Map();
  if (!fresh && fs.existsSync(file)) {
    const text = fs.readFileSync(file, 'utf8');
    // A run killed mid-write leaves half a line: end it, so the next one starts clean.
    if (text && !text.endsWith('\n')) fs.appendFileSync(file, '\n');
    for (const line of text.split('\n')) {
      try { const a = JSON.parse(line); saved.set(a.key, a); } catch { /* skip it */ }
    }
  }
  return {
    get: (key) => saved.get(key),
    put: (v) => { saved.set(v.key, v); fs.appendFileSync(file, JSON.stringify(v) + '\n'); },
    values: () => [...saved.values()],
  };
}

/** Appends a row to the review CSV, starting it with a heading. */
function reviewer(file, header = 'why,filed_under,page_says,evidence,drive,path,id') {
  return (cells) => {
    if (!fs.existsSync(file)) fs.writeFileSync(file, `${header}\n`);
    fs.appendFileSync(file, cells.map((c) => `"${String(c ?? '').replace(/"/g, '""')}"`).join(',') + '\n');
  };
}

module.exports = { openStore, reviewer };
