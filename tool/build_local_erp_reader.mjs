// Build outside the hosted app. Production packages stay restricted to
// tabulr.net, and these local copies accept exactly one loopback origin.
// Pass --firefox to build build/erp-reader-firefox-local/ for about:debugging.
import { copyFile, mkdir, readFile, writeFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const source = fileURLToPath(new URL('../extensions/erp-reader/', import.meta.url));
const firefoxSource = fileURLToPath(new URL('../extensions/erp-reader-firefox/', import.meta.url));
const output = fileURLToPath(new URL('../build/erp-reader-local/', import.meta.url));
const firefoxOutput = fileURLToPath(new URL('../build/erp-reader-firefox-local/', import.meta.url));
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

export async function buildLocalFirefoxReader(dir = firefoxOutput) {
  const manifest = JSON.parse(await readFile(join(firefoxSource, 'manifest.json'), 'utf8'));
  const production = "const app = 'https://tabulr.net';";
  manifest.name += ' (localhost:8080)';
  manifest.browser_specific_settings.gecko.id = 'erp-reader-local@tabulr.net';
  manifest.content_scripts[0].matches = ['http://localhost/*'];
  await mkdir(dir, { recursive: true });
  for (const file of ['catalog.js', 'icon.png', 'popup.html', 'popup.js', 'popup.css']) {
    await copyFile(join(source, file), join(dir, file));
  }
  for (const file of ['worker.js', 'bridge.js']) {
    const src = await readFile(join(firefoxSource, file), 'utf8');
    if (!src.includes(production)) throw new Error(`Check the origin in Firefox ${file}.`);
    await writeFile(join(dir, file), src.replace(production, `const app = '${localOrigin}';`));
  }
  await writeFile(join(dir, 'manifest.json'), JSON.stringify(manifest, null, 2) + '\n');
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  if (process.argv.includes('--firefox')) {
    await buildLocalFirefoxReader();
    console.log(`Load temporary add-on in Firefox (about:debugging) from ${firefoxOutput}manifest.json and open ${localOrigin}`);
  } else {
    await buildLocalReader();
    console.log(`Load unpacked in Chrome or Edge from ${output} and open ${localOrigin}`);
  }
}
