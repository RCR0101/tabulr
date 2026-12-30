// This public ID identifies the local extension. No ERP requests originate here.
(() => {
  'use strict';
  const id = 'nhomekiljlliadpkfjhoedbkjbepekca';
  const request = message => window.chrome.runtime.sendMessage(id, message);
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
