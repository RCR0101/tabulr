// Course titles as a person would write them. The timetable prints them cut
// short and in capitals ("DISCR STRUC FOR COMP SCI").

// [title, code] pairs parsed from the Bulletin. Some sit against the wrong
// code and some are cut off, so one is used only if it spells out the
// official title word for word.
import BULLETIN from '../../../scripts/acad-drives/bulletin-titles.json' with { type: 'json' };

const bulletin = new Map(BULLETIN.map(([title, code]) => [code, title]));
const SMALL = new Set(['AND', 'OF', 'THE', 'FOR', 'IN', 'TO', 'A', 'AN', 'ON', 'WITH', 'AT', 'BY', 'FROM', 'ITS']);
const KEEP = new Set(['AI', 'IT', 'VLSI', 'CMOS', 'DNA', 'RNA', 'FPGA', 'MEMS', 'IPR', 'RF', 'EM', 'CAD', 'CAM', 'CADD', 'DSP', 'IOT', 'GIS', 'HVDC', 'ODE', 'PDE', 'STEM', 'TV', 'US', 'UV', 'XML', 'SQL', 'ML', 'NLP', 'IC', 'ICS', 'PLC', 'OOP', 'RMIT', 'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII']);
const big = (s) => s.toUpperCase().split(/[^A-Z0-9]+/).filter((w) => w && !SMALL.has(w));

/** "ENGG" for "ENGINEERING": same start, and its letters in order. */
function shortens(short, full) {
  if (short[0] !== full[0] || short.length > full.length) return false;
  let i = 0;
  for (const c of full) if (c === short[i]) i++;
  return i === short.length;
}

// "(EEE)" names a department and stays as it is.
const capitals = (s) => s.replace(/\([A-Z]{2,5}\)|[^\s/,-]+/g, (w, at) => {
  const bare = w.replace(/[^A-Z0-9]/g, '');
  if (w[0] === '(' && w.at(-1) === ')') return w;
  if (KEEP.has(bare)) return w;
  if (at > 0 && SMALL.has(bare)) return w.toLowerCase();
  return w.toLowerCase().replace(/[a-z]/, (c) => c.toUpperCase());
});
// "Discrete structures for Computer Science", as the Bulletin has it.
const evenOut = (s) => s.replace(/(^|[\s/-])([a-z]+)/g, (all, gap, w) => (gap && SMALL.has(w.toUpperCase()) ? all : gap + w[0].toUpperCase() + w.slice(1)));

const cache = new Map();
export function readable(code, official) {
  if (!official) return null;
  official = official.replace(/\bA I\b/, 'AI'); // "GENERATIVE A I"
  const key = `${code}|${official}`;
  if (!cache.has(key)) {
    const full = bulletin.get(code);
    const a = big(official), b = full ? big(full) : [];
    cache.set(key, a.length === b.length && a.every((w, i) => shortens(w, b[i])) ? evenOut(full)
      : official === official.toUpperCase() ? capitals(official.trim()) : official.trim());
  }
  return cache.get(key);
}
