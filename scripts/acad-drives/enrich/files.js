// Gets a file from R2 and turns its pages into text or pictures.
// Needs: pdftotext/pdftoppm (poppler), textutil (macOS).
const fs = require('fs');
const path = require('path');
const execFile = require('util').promisify(require('child_process').execFile);

const run = async (cmd, args, opts) => (await execFile(cmd, args, { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024, ...opts })).stdout;

// Speed knobs. 80 dpi scored the same as 110 on the CS F211 labels with images 40% faster; cropping to the header lost papers.
const DPI = +(process.env.ENRICH_DPI || 80);
const CROP = +(process.env.ENRICH_CROP || 1);

// The bucket's public URL is off (workers/acad-drives serves the app), so
// read it with the crawler's R2 keys from the same .env.
let s3;
async function r2Get(key) {
  const { S3Client, GetObjectCommand } = require('@aws-sdk/client-s3');
  s3 ??= new S3Client({
    endpoint: process.env.CLOUDFLARE_R2_ENDPOINT, region: 'auto',
    credentials: { accessKeyId: process.env.CLOUDFLARE_R2_ACCESS_KEY_ID, secretAccessKey: process.env.CLOUDFLARE_R2_SECRET_ACCESS_KEY },
  });
  const res = await s3.send(new GetObjectCommand({ Bucket: process.env.CLOUDFLARE_R2_BUCKET_NAME || 'tabulr-drives', Key: key }),
    { abortSignal: AbortSignal.timeout(120000) });
  return Buffer.from(await res.Body.transformToByteArray());
}

/** Each page's text; a file that isn't a PDF counts as one page. */
async function pageTexts(file) {
  if (path.extname(file).toLowerCase() !== '.pdf') return [await pageOneText(file)];
  try {
    return (await run('pdftotext', ['-f', '1', '-l', '60', '-layout', file, '-'])).split('\f');
  } catch { return ['']; }
}

/** The text of an old binary .ppt, slides in file order. Its text sits in
 * records: type 0x0FA0 (UTF-16) or 0x0FA8 (one byte a letter), then a length. */
function pptText(buf) {
  // ponytail: scans the raw file, so text split across disk sectors can garble; parse the container if that matters.
  const out = new Set(); // slide titles repeat
  for (let i = 2; i + 6 <= buf.length; i++) {
    if (buf[i + 1] !== 0x0f || (buf[i] !== 0xa0 && buf[i] !== 0xa8) || buf[i - 1] || buf[i - 2]) continue;
    const len = buf.readUInt32LE(i + 2);
    if (!len || len > 20000 || i + 6 + len > buf.length) continue;
    const text = buf.toString(buf[i] === 0xa0 ? 'utf16le' : 'latin1', i + 6, i + 6 + len).replace(/[\r\v]/g, '\n');
    if (/[a-z0-9]/i.test(text) && !/^Click to edit Master/i.test(text) && !/[\0\ufffd]/.test(text)) out.add(text.trim());
    i += 5 + len;
  }
  return [...out].join('\n');
}

/** Page one as text, or '' when it has no text layer (a scan or a photo). */
async function pageOneText(file) {
  const ext = path.extname(file).toLowerCase();
  try {
    // textutil (macOS) reads both Word formats; nothing else here does.
    if (ext === '.doc' || ext === '.docx') return (await run('textutil', ['-convert', 'txt', '-stdout', file])).slice(0, 4000);
    // A .pptx is a zip: slide one's text is in ppt/slides/slide1.xml.
    if (ext === '.pptx') return (await run('unzip', ['-p', file, 'ppt/slides/slide1.xml'])).replace(/<a:p>/g, '\n').replace(/<[^>]+>/g, ' ').replace(/[ \t]+/g, ' ').slice(0, 4000);
    if (ext === '.ppt') return pptText(fs.readFileSync(file)).slice(0, 4000);
  } catch { /* unreadable: fall through to the image path */ }
  return '';
}

const xmlText = (xml) => xml.replace(/<\/(?:a:p|si|row)>|<a:br\/>/g, '\n').replace(/<\/(?:c|t)>/g, ' ').replace(/<[^>]+>/g, '')
  .replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&amp;/g, '&').replace(/[ \t]+/g, ' ');

/** Everything a file says, for search and the privacy check. '' for scans and pictures. */
async function fullText(file, max = 200000) {
  const ext = path.extname(file).toLowerCase();
  const unzip = (inside) => run('unzip', ['-p', file, inside], { timeout: 60000 });
  const parts = async () => {
    if (ext === '.pdf') return run('pdftotext', ['-l', '400', '-layout', file, '-'], { timeout: 60000 });
    if (/^\.(docx?|rtf|odt)$/.test(ext)) return run('textutil', ['-convert', 'txt', '-stdout', file], { timeout: 60000 });
    if (/^\.(pptx|ppsx)$/.test(ext)) return xmlText(await unzip('ppt/slides/slide*.xml'));
    if (/^\.(ppt|pps)$/.test(ext)) return pptText(fs.readFileSync(file));
    if (/^\.xls[xm]$/.test(ext)) {
      // Rows, with each shared string back in its cell, so ids sit beside their marks.
      const shared = await unzip('xl/sharedStrings.xml').catch(() => '');
      const strings = [...shared.matchAll(/<si\b[^>]*>([\s\S]*?)<\/si>/g)].map((m) => xmlText(m[1]).trim());
      const sheets = (await unzip('xl/worksheets/sheet*.xml')).replace(/<f\b[^>]*>[\s\S]*?<\/f>|<f\b[^>]*\/>/g, '');
      return xmlText(sheets.replace(/<c\b([^>]*)>([\s\S]*?)<\/c>/g, (_, a, v) => ` ${/t="s"/.test(a) ? strings[+(/<v>(\d+)/.exec(v) || [])[1]] ?? '' : v} </c>`));
    }
    const buf = fs.readFileSync(file);
    if (ext === '.xls') return [...buf.toString('latin1').matchAll(/[\x20-\x7e]{4,}/g), ...buf.toString('utf16le').matchAll(/[\x20-\x7e]{4,}/g)].map((m) => m[0]).join('\n');
    if (/^\.html?$/.test(ext)) return buf.toString('utf8').replace(/<(script|style)[\s\S]*?<\/\1>/gi, '').replace(/<(br|\/p|\/div|\/tr|\/li)[^>]*>/gi, '\n').replace(/<[^>]+>/g, ' ');
    if (/^\.(csv|tsv|txt|md)$/.test(ext)) return buf.toString('utf8');
    return '';
  };
  try { return (await parts()).replace(/[^\S\n]+/g, ' ').replace(/\n\s*\n+/g, '\n').replace(/\0/g, '').slice(0, max); } catch { return ''; }
}

/** One page as a picture (base64) for the vision model. */
async function pageImage(file, tmp, page = 1, dpi = DPI) {
  const ext = path.extname(file).toLowerCase();
  // Sized as an A4 page at this dpi: phone scans claim pages a metre tall, and took a minute each.
  const size = String(Math.round(11.7 * dpi));
  const stem = path.join(tmp, `${path.basename(file, ext)}-p${page}-${dpi}`);
  try {
    if (/\.(jpe?g|png)$/.test(ext)) return fs.readFileSync(file).toString('base64');
    if (ext === '.pdf') {
      // ENRICH_CROP keeps the top fraction of the page (the header), so the model reads fewer image tokens.
      const crop = CROP < 1 ? ['-H', String(Math.round(11.7 * dpi * CROP))] : [];
      await run('pdftoppm', ['-f', String(page), '-l', String(page), '-scale-to', size, ...crop, '-png', '-singlefile', file, stem]);
    } else return null;
    return fs.readFileSync(`${stem}.png`).toString('base64');
  } catch { return null; } finally { fs.rmSync(`${stem}.png`, { force: true }); }
}

let recogniser;
/** The text in a scan or photo, first [pages] pages, read by macOS. */
async function scanText(file, tmp, pages = 3) {
  recogniser ??= (async () => {
    const out = path.join(tmp, 'ocr');
    await run('swiftc', ['-O', path.join(__dirname, 'ocr.swift'), '-o', out]);
    return out;
  })();
  const tool = await recogniser;
  const stem = `${file}-scan`;
  let images = [file];
  try {
    if (path.extname(file).toLowerCase() === '.pdf') {
      // Sized as an A4 page at 150 dpi, whatever size the scan claims to be.
      await run('pdftoppm', ['-l', String(pages), '-scale-to', '1755', '-gray', '-jpeg', file, stem], { timeout: 60000 });
      images = fs.readdirSync(tmp).map((n) => path.join(tmp, n)).filter((p) => p.startsWith(stem)).sort();
    }
    if (!images.length) return '';
    const lines = (await run(tool, images, { timeout: 120000 })).trim().split('\n');
    return lines.map((l) => JSON.parse(l).text).join('\n\n').trim();
  } finally { for (const p of images) if (p !== file) fs.rmSync(p, { force: true }); }
}

module.exports = { scanText, fullText, r2Get, pageTexts, pageImage, pptText };
