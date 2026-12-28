// Source inventory for a design review. No Flutter build or package install.
// Counts call sites, not live widget instances. Custom painters and wrappers
// built inside the foundation are intentionally excluded from consumer totals.
import { readdirSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { sep } from 'node:path';

const root = fileURLToPath(new URL('../lib/', import.meta.url));
const files = ['screens', 'widgets'].flatMap(dir =>
  readdirSync(root + dir, {recursive: true}).map(name => dir + '/' + name.split(sep).join('/'))
).filter(path => path.endsWith('.dart') && !path.startsWith('widgets/common/')).sort();

const groups = {
  Actions: ['AppButton', 'AppInlineAction', 'AppRemoveButton', 'FilledButton', 'ElevatedButton', 'OutlinedButton', 'TextButton', 'IconButton'],
  Containers: ['TabulrSurface', 'AccentPanel', 'Card', 'AppTappable', 'AppActionRow', 'InkWell'],
  Feedback: ['AppNotice', 'AppNoticeBar', 'InlineErrorCard', 'EmptyStateWidget', 'TileLoader', 'CircularProgressIndicator', 'LinearProgressIndicator'],
  Structure: ['SectionHeader', 'AppTabBar', 'TabBar', 'ListTile', 'ExpansionTile'],
  Selection: ['AppDropdown', 'AppChoiceButton', 'AppSearchField', 'AppMenuChoice', 'AppSortButton', 'FilterChip', 'ChoiceChip', 'DropdownButton', 'TextField', 'TextFormField'],
  Features: ['SectionPinButton', 'SectionFacts', 'CopyFactButton', 'AdminEditGuard', 'AdminSaveAction'],
  Dialogs: ['AppDialog', 'AppDialogFrame', 'AppDialogOption', 'showDialog', 'showGeneralDialog', 'showModalBottomSheet', 'AlertDialog'],
};
const hits = new Map(Object.values(groups).flat().map(name => [name, new Map()]));
const patterns = {
  'AppDesign.inputDecoration': /\bAppDesign\.inputDecoration\s*\(/g,
  'InputDecoration': /\bInputDecoration\s*\(/g,
  'AppButtonStyles': /\bAppButtonStyles\.\w+/g,
  'AppDesign.pillBorderRadius': /\bAppDesign\.pillBorderRadius\b/g,
  'Button.styleFrom': /\b(?:Elevated|Text|Icon|Filled|Outlined)Button\.styleFrom\s*\(/g,
  'BorderRadius.circular': /\bBorderRadius\.circular\s*\(/g,
  'AppDesign.*BorderRadius': /\bAppDesign\.\w+BorderRadius\s*\(/g,
};
const variants = new Map();
const styles = new Map(Object.keys(patterns).map(name => [name, new Map()]));
function record(map, name, path, amount = 1) {
  if (!amount) return;
  if (!map.has(name)) map.set(name, new Map());
  const counts = map.get(name);
  counts.set(path, (counts.get(path) ?? 0) + amount);
}
const calls = new RegExp('\\b(' + [...hits.keys()].join('|') +
  ')(?:\\.(?!styleFrom\\b)([a-zA-Z_]\\w*))?(?:<[^;(){}]*?>)?\\s*\\(', 'g');
for (const path of files) {
  const code = readFileSync(root + path, 'utf8')
    .replace(/\/\*[\s\S]*?\*\/|\/\/[^\n]*|'''[\s\S]*?'''|"""[\s\S]*?"""|'(?:\\.|[^'\\\n])*'|"(?:\\.|[^"\\\n])*"/g, ' ');
  // Feature widgets live inside the consumer tree. Ignore declarations of
  // their constructors without dropping the calls made by other features.
  const defined = new Set([...code.matchAll(/\bclass\s+(\w+)/g)].map(m => m[1]));
  for (const match of code.matchAll(calls)) {
    const [, name, method] = match;
    if (defined.has(name) && /^\s*(?:\{|this\.|super\.|required\s)/.test(
      code.slice(match.index + match[0].length))) continue;
    record(hits, name, path);
    if (method && ['AppDialog', 'SectionHeader', 'AppNotice'].includes(name)) {
      record(variants, name + '.' + method, path);
    }
  }
  for (const [name, pattern] of Object.entries(patterns)) {
    record(styles, name, path, [...code.matchAll(pattern)].length);
  }
}

console.log('Scanned ' + files.length + ' UI files outside widgets/common.\n');
console.log('| Family | Component | Calls | Files | Most calls in |');
console.log('| --- | --- | ---: | ---: | --- |');
function row(group, name, counts) {
  const rows = [...counts].sort((a,b) => b[1] - a[1]);
  const total = rows.reduce((n, [,count]) => n + count, 0);
  const top = rows.length ? rows[0][0] + ' (' + rows[0][1] + ')' : '—';
  console.log('| ' + [group, name, total, rows.length, top].join(' | ') + ' |');
}
for (const [group, names] of Object.entries(groups)) {
  for (const name of names) row(group, name, hits.get(name));
}
for (const name of [...variants.keys()].sort()) row('Of which', name, variants.get(name));
for (const [name, counts] of styles) row('Style', name, counts);
