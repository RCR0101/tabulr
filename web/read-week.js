// No image bytes, URLs or recognized text leave the browser.
window.tabulrReadWeek = async function (bytes) {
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
  try {
    await worker.setParameters({tessedit_pageseg_mode: '11'});
    const result = await worker.recognize(new Blob([bytes]));
    return result.data.text;
  } finally {
    await worker.terminate();
  }
};
