// What each course is about, from the Bulletin, and searching by topic.
// The same file the app ships (scripts/extract-bulletin-descriptions.py).
import DATA from '../../../assets/course_descriptions.json' with { type: 'json' };

const lower = new Map(Object.entries(DATA).map(([code, text]) => [code, text.toLowerCase()]));

export const about = (code) => DATA[code] ?? null;

/** Codes whose description mentions every word of [q], those with the whole phrase first. */
export function covering(q) {
  const words = q.toLowerCase().split(/[^a-z0-9+#]+/).filter(Boolean);
  if (words.every((w) => w.length < 3)) return [];
  const starts = (text, w) => { // "art" isn't "start"
    for (let i = text.indexOf(w); i >= 0; i = text.indexOf(w, i + 1)) if (!i || !/[a-z0-9]/.test(text[i - 1])) return true;
    return false;
  };
  const phrase = words.join(' ');
  return [...lower].filter(([, t]) => words.every((w) => starts(t, w)))
    .map(([c, t]) => [starts(t, phrase) ? 0 : 1, c]).sort((a, b) => a[0] - b[0]).map(([, c]) => c);
}
