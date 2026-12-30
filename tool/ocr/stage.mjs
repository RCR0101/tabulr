// Stage after the Flutter build. Only the import button loads these assets.
import { fileURLToPath } from 'node:url';
import { copyFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
const out = join(process.argv[2] || 'build/web', 'ocr');
mkdirSync(out, {recursive:true});
for (const [from, to] of [
  ['tesseract.js/dist/tesseract.min.js', 'tesseract.min.js'],
  ['tesseract.js/dist/worker.min.js', 'worker.min.js'],
  ['tesseract.js-core/tesseract-core-lstm.wasm.js', 'core.js'],
  ['@tesseract.js-data/eng/4.0.0_best_int/eng.traineddata.gz','eng.traineddata.gz'],
  ['tesseract.js/dist/tesseract.min.js.LICENSE.txt','tesseract.min.js.LICENSE.txt'],
  ['tesseract.js/dist/worker.min.js.LICENSE.txt','worker.min.js.LICENSE.txt'],
  ['tesseract.js/LICENSE.md','LICENSE.md'],
  ['tesseract.js-core/LICENSE','LICENSE-core.txt'],
  // Named .js so any server sends them as scripts.
  ['pdfjs-dist/legacy/build/pdf.min.mjs','pdf.js'],
  ['pdfjs-dist/legacy/build/pdf.worker.min.mjs','pdf.worker.js'],
  ['pdfjs-dist/LICENSE','LICENSE-pdf.txt'],
]) copyFileSync(fileURLToPath(new URL('./node_modules/'+from, import.meta.url)), join(out,to));
