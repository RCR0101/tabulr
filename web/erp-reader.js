// This public ID identifies the Chromium extension. Firefox uses the same-origin
// content-script bridge on this page. No ERP requests originate here.
(() => {
  'use strict';
  const id = 'nhomekiljlliadpkfjhoedbkjbepekca';
  let seq = 0;
  const pending = new Map();
  window.addEventListener('message', event => {
    if (event.source !== window || event.origin !== window.location.origin) return;
    const data = event.data;
    if (!data || data.channel !== 'tabulr-erp-response') return;
    const finish = pending.get(data.id);
    if (!finish) return;
    pending.delete(data.id);
    finish(data.response);
  });
  const bridgeRequest = message => new Promise(resolve => {
    const reqId = `tabulr-${++seq}`;
    const timeout = setTimeout(() => {
      pending.delete(reqId);
      resolve(undefined);
    }, message.type === 'ping' ? 1200 : 5000);
    pending.set(reqId, response => {
      clearTimeout(timeout);
      resolve(response);
    });
    window.postMessage(
      {channel: 'tabulr-erp-request', id: reqId, message},
      window.location.origin,
    );
  });
  const request = message =>
    window.chrome?.runtime?.sendMessage
      ? window.chrome.runtime.sendMessage(id, message)
      : bridgeRequest(message);
  let active;
  function disconnect() {
    if (!active) return;
    clearTimeout(active.timer);
    active = undefined;
    try { request({type: 'stop'}).catch(() => {}); } catch (_) {}
  }
  async function available() {
    try { return (await request({type: 'ping'}))?.ready === true; }
    catch (_) { return false; }
  }
  function connect(json, callback, open = false) {
    disconnect();
    const session = active = {plan: JSON.parse(json)};
    async function tick(start) {
      if (active !== session) return;
      session.timer = undefined;
      let result;
      try {
        result = await request(start ? {type: 'start', open} : {type: 'read', plan: session.plan});
      } catch (_) {}
      if (active !== session) return;
      result ||= {state: start ? 'missing' : 'ended'};
      const repeat = ['checking', 'waiting', 'wrongTab', 'connected'].includes(result.state);
      if (repeat) session.timer = setTimeout(() => tick(false), result.state === 'connected' ? 15000 : 2500);
      else active = undefined;
      callback(JSON.stringify(result));
    }
    session.refresh = () => {
      if (session.timer === undefined) return;
      clearTimeout(session.timer);
      tick(false);
    };
    tick(true);
  }
  document.addEventListener('visibilitychange', () => {
    if (!document.hidden) active?.refresh();
  });
  window.addEventListener('pagehide', disconnect);
  window.tabulrErp = Object.freeze({available, connect, disconnect});
})();
