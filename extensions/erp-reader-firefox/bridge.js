// Same-origin bridge replacing Chromium's externally_connectable on Firefox.
// Runs only in the top-level Tabulr document; never runs on ERP.
(() => {
  'use strict';
  const ext = globalThis.browser ?? globalThis.chrome;
  const app = 'https://tabulr.net';
  const doc = crypto.randomUUID();
  const allowed = new Set(['ping', 'start', 'read', 'stop']);

  if (window.top !== window || location.origin !== app) return;

  window.addEventListener('message', event => {
    if (event.source !== window || event.origin !== app) return;
    const data = event.data;
    if (!data || data.channel !== 'tabulr-erp-request') return;
    const {id, message} = data;
    if (typeof id !== 'string' || !message || !allowed.has(message.type)) return;

    const payload = {
      from: 'tabulr-bridge',
      doc,
      type: message.type,
      open: message.open === true,
      plan: message.plan,
    };
    const reply = response => {
      window.postMessage({channel: 'tabulr-erp-response', id, response}, app);
    };
    try {
      Promise.resolve(ext.runtime.sendMessage(payload)).then(reply, () => reply(null));
    } catch (_) {
      reply(null);
    }
  });

  window.addEventListener('pagehide', () => {
    try {
      Promise.resolve(
        ext.runtime.sendMessage({from: 'tabulr-bridge', doc, type: 'stop'}),
      ).catch(() => {});
    } catch (_) {}
  });
})();
