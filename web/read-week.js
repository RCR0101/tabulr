// No image bytes, URLs or recognized text leave the browser.
async function tabulrTextReader(layout) {
  if (!window.Tesseract) {
    await new Promise((resolve,reject) => {
      const script = document.createElement('script');
      script.src = '/ocr/tesseract.min.js';
      script.onload = resolve;
      script.onerror = reject;
      document.head.appendChild(script);
    });
  }
  const base = location.origin + '/ocr';
  const worker = await window.Tesseract.createWorker('eng', 1, {
    workerPath: base + '/worker.min.js', corePath: base + '/core.js',
    langPath: base, workerBlobURL: false, cacheMethod: 'none',
  });
  await worker.setParameters({tessedit_pageseg_mode: layout});
  return worker;
}

window.tabulrReadWeek = async function (bytes) {
  const worker = await tabulrTextReader('11');
  try {
    const result = await worker.recognize(new Blob([bytes]));
    return result.data.text;
  } finally {
    await worker.terminate();
  }
};

// The lines of a table touch its letters: "|A-" and "[NC". Any dark run longer
// than a letter is one.
function tabulrEraseRules(context, width, height) {
  const image = context.getImageData(0, 0, width, height), px = image.data;
  const dark = new Uint8Array(width * height);
  for (let i = 0; i < dark.length; i++) dark[i] = px[4 * i] + px[4 * i + 1] + px[4 * i + 2] < 480 ? 1 : 0;
  const wipe = (x, y) => {
    if (x < 0 || y < 0 || x >= width || y >= height) return;
    const i = 4 * (y * width + x);
    px[i] = px[i + 1] = px[i + 2] = 255;
  };
  const runs = (lines, length, at, longest, erase) => {
    for (let a = 0; a < lines; a++) {
      for (let b = 0, from = -1; b <= length; b++) {
        if (b < length && dark[at(a, b)]) { if (from < 0) from = b; continue; }
        if (from >= 0 && b - from > longest) for (let c = from; c < b; c++) erase(a, c);
        from = -1;
      }
    }
  };
  runs(height, width, (y, x) => y * width + x, 130, (y, x) => { wipe(x, y - 1); wipe(x, y); wipe(x, y + 1); });
  runs(width, height, (x, y) => y * width + x, 75, (x, y) => { wipe(x - 1, y); wipe(x, y); wipe(x + 1, y); });
  context.putImageData(image, 0, 0);
}

// For a PDF with no text in it: draws each page and reads the picture. Returns
// JSON, [text, page, left, top, right, bottom] in points for each word.
window.tabulrReadPdf = async function (bytes) {
  const pdfjs = await import('/ocr/pdf.js');
  pdfjs.GlobalWorkerOptions.workerSrc = '/ocr/pdf.worker.js';
  const task = pdfjs.getDocument({ data: bytes, isEvalSupported: false });
  let reader;
  try {
    const pdf = await task.promise;
    reader = await tabulrTextReader('4');
    const words = [];
    // The courses are on the first page or two; a long file is something else.
    for (let n = 1; n <= Math.min(pdf.numPages, 4); n++) {
      const page = await pdf.getPage(n);
      const paper = page.getViewport({ scale: 1 });
      // About 300 dots an inch, within what a phone's canvas can hold.
      const scale = Math.min(300 / 72, Math.sqrt(12e6 / (paper.width * paper.height)));
      const viewport = page.getViewport({ scale });
      const canvas = document.createElement('canvas');
      canvas.width = Math.floor(viewport.width);
      canvas.height = Math.floor(viewport.height);
      const context = canvas.getContext('2d', { willReadFrequently: true });
      await page.render({ canvas, canvasContext: context, viewport, background: '#fff' }).promise;
      tabulrEraseRules(context, canvas.width, canvas.height);
      const { data } = await reader.recognize(canvas, {}, { blocks: true, text: false });
      canvas.width = canvas.height = 0; // phones are slow to give the memory back
      for (const block of data.blocks ?? [])
        for (const paragraph of block.paragraphs)
          for (const line of paragraph.lines)
            for (const { text, bbox } of line.words)
              words.push([text, n - 1, bbox.x0 / scale, bbox.y0 / scale, bbox.x1 / scale, bbox.y1 / scale]);
    }
    return JSON.stringify(words);
  } finally {
    await reader?.terminate();
    await task.destroy();
  }
};
