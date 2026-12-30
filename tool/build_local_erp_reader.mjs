// Build outside the hosted app. The production package stays restricted to
// tabulr.net, and this unpacked copy accepts exactly one loopback origin.
import { copyFile, mkdir, readFile, writeFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const source = fileURLToPath(new URL('../extensions/erp-reader/', import.meta.url));
const output = fileURLToPath(new URL('../build/erp-reader-local/', import.meta.url));
export const localOrigin = 'http://localhost:8080';

export async function buildLocalReader(dir = output) {
  const manifest = JSON.parse(await readFile(join(source, 'manifest.json'), 'utf8'));
  const worker = await readFile(join(source, 'worker.js'), 'utf8');
  const production = "const app = 'https://tabulr.net';";
  if (!worker.includes(production)) throw new Error('Check the reader origin before building.');
  manifest.name += ' (localhost:8080)';
  // The worker also checks the sender's origin, including the port.
  manifest.externally_connectable.matches = ['http://localhost/*'];
  await mkdir(dir, { recursive: true });
  for (const file of ['catalog.js', 'icon.png', 'popup.html', 'popup.js', 'popup.css']) {
    await copyFile(join(source, file), join(dir, file));
  }
  await writeFile(join(dir, 'worker.js'), worker.replace(production, `const app = '${localOrigin}';`));
  await writeFile(join(dir, 'manifest.json'), JSON.stringify(manifest, null, 2) + '\n');
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  await buildLocalReader();
  console.log(`Load unpacked in Chrome or Edge from ${output} and open ${localOrigin}`);
}
