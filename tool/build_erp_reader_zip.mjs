// Package the production Tabulr ERP readers outside the hosted web/ directory.
// Creates:
//   - build/tabulr-erp-reader.zip (+ .sha256)          Chromium (single wrapper folder)
//   - build/tabulr-erp-reader-firefox.zip (+ .sha256)  Firefox (manifest.json at root for about:debugging)
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { copyFile, mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const chromiumSource = join(root, 'extensions/erp-reader');
const firefoxSource = join(root, 'extensions/erp-reader-firefox');
const stagingRoot = join(root, 'build/erp-reader-pkg');

const sharedAssets = ['catalog.js', 'icon.png', 'popup.html', 'popup.js', 'popup.css', 'README.md'];
const chromiumFiles = ['manifest.json', 'worker.js', ...sharedAssets];
const firefoxOnlyFiles = ['manifest.json', 'worker.js', 'bridge.js'];

async function validateVersion(chromiumManifest, firefoxManifest) {
  const version = chromiumManifest.version;
  if (!/^\d+\.\d+\.\d+$/.test(version ?? '')) {
    throw new Error(`Invalid manifest version: ${version}`);
  }
  if (firefoxManifest.version !== version) {
    throw new Error(
      `Firefox manifest version (${firefoxManifest.version}) must match Chromium (${version}).`,
    );
  }
  return version;
}

async function readManifests() {
  const chromium = JSON.parse(await readFile(join(chromiumSource, 'manifest.json'), 'utf8'));
  const matches = chromium.externally_connectable?.matches;
  if (!Array.isArray(matches) || matches.length !== 1 || matches[0] !== 'https://tabulr.net/*') {
    throw new Error('Chromium production manifest must allow only https://tabulr.net/*.');
  }
  const firefox = JSON.parse(await readFile(join(firefoxSource, 'manifest.json'), 'utf8'));
  const fxMatches = firefox.content_scripts?.[0]?.matches;
  if (!Array.isArray(fxMatches) || fxMatches.length !== 1 || fxMatches[0] !== 'https://tabulr.net/*') {
    throw new Error('Firefox production manifest must allow only https://tabulr.net/*.');
  }
  const version = await validateVersion(chromium, firefox);
  return { version, chromium, firefox };
}

async function writeZipAndChecksum(archiveName, cwd, target) {
  const archivePath = join(root, 'build', archiveName);
  const checksumPath = `${archivePath}.sha256`;
  await rm(archivePath, { force: true });
  execFileSync('zip', ['-r', '-X', '-q', archivePath, ...target], { cwd });
  const digest = createHash('sha256')
    .update(await readFile(archivePath))
    .digest('hex');
  await writeFile(checksumPath, `${digest}  ${archiveName}\n`);
  return { archivePath, checksumPath, digest };
}

export async function buildReaderZips() {
  const { version } = await readManifests();
  const chromiumWorker = await readFile(join(chromiumSource, 'worker.js'), 'utf8');
  if (!chromiumWorker.includes("const app = 'https://tabulr.net';")) {
    throw new Error('Chromium production worker must target https://tabulr.net.');
  }
  for (const file of ['worker.js', 'bridge.js']) {
    const src = await readFile(join(firefoxSource, file), 'utf8');
    if (!src.includes("const app = 'https://tabulr.net';")) {
      throw new Error(`Firefox production ${file} must target https://tabulr.net.`);
    }
  }

  await rm(stagingRoot, { recursive: true, force: true });

  // Chromium package: single tabulr-erp-reader/ folder for Load unpacked.
  const chromiumDir = join(stagingRoot, 'tabulr-erp-reader');
  await mkdir(chromiumDir, { recursive: true });
  for (const file of chromiumFiles) {
    await copyFile(join(chromiumSource, file), join(chromiumDir, file));
  }
  const chromium = await writeZipAndChecksum(
    'tabulr-erp-reader.zip',
    stagingRoot,
    ['tabulr-erp-reader'],
  );

  // Firefox package: manifest.json at zip root so about:debugging can load the .zip directly.
  const firefoxDir = join(stagingRoot, 'firefox-root');
  await mkdir(firefoxDir, { recursive: true });
  for (const file of sharedAssets) {
    await copyFile(join(chromiumSource, file), join(firefoxDir, file));
  }
  for (const file of firefoxOnlyFiles) {
    await copyFile(join(firefoxSource, file), join(firefoxDir, file));
  }
  const firefox = await writeZipAndChecksum(
    'tabulr-erp-reader-firefox.zip',
    firefoxDir,
    ['.'],
  );

  await rm(stagingRoot, { recursive: true, force: true });
  return { version, chromium, firefox };
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  if (process.argv.includes('--print-version')) {
    const { version } = await readManifests();
    console.log(version);
  } else {
    const { version, chromium, firefox } = await buildReaderZips();
    console.log(`Built build/tabulr-erp-reader.zip (v${version})  SHA-256: ${chromium.digest}`);
    console.log(`Built build/tabulr-erp-reader-firefox.zip (v${version})  SHA-256: ${firefox.digest}`);
  }
}
