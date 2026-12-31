// Firefox MV3 background script. Loaded after catalog.js via background.scripts.
// Only routes messages between one paired Tabulr document and one explicitly
// chosen ERP catalog tab. No host grants, cookies, network fetches or persistent storage.
const ext = globalThis.browser ?? globalThis.chrome;
const app = 'https://tabulr.net';
const sis = 'https://sis.erp.bits-pilani.ac.in';
const signIn = sis + '/psp/sisprd/?cmd=login&languageCd=ENG';
const memory = ext.storage.session;
const get = async () => (await memory.get('pair')).pair;
const save = pair => memory.set({pair});

const validBridgeSender = (msg, sender) => {
  if (sender.id !== ext.runtime.id) return false;
  if (sender.frameId !== 0 || sender.tab?.id == null || !sender.url) return false;
  if (msg?.from !== 'tabulr-bridge' || typeof msg.doc !== 'string' || msg.doc.length < 16) return false;
  try {
    return new URL(sender.url).origin === app;
  } catch (_) {
    return false;
  }
};

const expired = pair => !pair || Date.now() >= pair.until;

function send(pair, type, plan) {
  return ext.tabs.sendMessage(pair.erp, {type, key: pair.key, plan},
    {frameId: pair.frame});
}

async function clear(pair) {
  if (!pair) return;
  await memory.remove('pair');
  if (pair.frame != null) {
    await send(pair, 'stop').catch(() => {});
    await ext.action.setBadgeText({tabId: pair.erp, text: ''}).catch(() => {});
  }
}

// Serialize pairing, polling and revocation across tabs.
let queue = Promise.resolve();
function serialize(fn) {
  const result = queue.then(fn);
  queue = result.catch(() => {});
  return result;
}

ext.runtime.onMessage.addListener((msg, sender, respond) => {
  // Messages from the Tabulr content-script bridge.
  if (validBridgeSender(msg, sender)) {
    if (msg.type === 'ping') {
      respond({ready: true});
      return;
    }
    if (!['start', 'read', 'stop'].includes(msg.type)) return;
    serialize(async () => {
      let pair = await get();
      if (expired(pair)) {
        await clear(pair);
        pair = null;
      }
      if (msg.type === 'start') {
        if (pair?.tab === sender.tab.id && pair.doc !== msg.doc) {
          await clear(pair);
          pair = null;
        }
        if (pair) return {state: 'busy'};
        await save({
          doc: msg.doc,
          tab: sender.tab.id,
          key: crypto.randomUUID(),
          until: Date.now() + 600000,
        });
        if (msg.open === true && sender.tab.active) {
          await ext.tabs.create({url: signIn}).catch(() => {});
        }
        return {state: 'waiting'};
      }
      if (pair?.doc !== msg.doc || pair.tab !== sender.tab.id) return {state: 'ended'};
      if (msg.type === 'stop') {
        await clear(pair);
        return {state: 'ended'};
      }
      if (pair.frame == null) return {state: pair.error || 'waiting'};
      try {
        if (!msg.plan || typeof msg.plan !== 'object') throw Error();
        const {campus, term, codes} = msg.plan;
        const result = await send(pair, 'read', {campus, term, codes});
        if (result && result.state !== 'ended') {
          await save({...pair, until: Date.now() + 180000});
          return result;
        }
      } catch (_) { /* sign-out, navigation, or tab closed */ }
      await clear(pair);
      return {state: 'ended'};
    }).then(respond, () => respond({state: 'ended'}));
    return true;
  }

  // Only the toolbar popup can choose a tab. The website never sees tab IDs.
  if (sender.id !== ext.runtime.id || sender.url !== ext.runtime.getURL('popup.html')) return;
  async function handle() {
    if (msg.type === 'choose') {
      const [tab] = await ext.tabs.query({active: true, lastFocusedWindow: true});
      return tab ? chooseTab(tab) : {state: 'error'};
    }
    if (msg.type === 'disconnect') {
      return serialize(async () => {
        const pair = await get();
        if (pair?.tab === msg.tab) await clear(pair);
        return {state: 'stopped'};
      });
    }
    if (msg.type === 'tabulr') {
      const pair = await get();
      if (!expired(pair) && pair.tab === msg.tab) {
        const tab = await ext.tabs.update(pair.tab, {active: true});
        await ext.windows.update(tab.windowId, {focused: true});
      } else {
        await ext.tabs.create({url: app});
      }
      return {state: 'opened'};
    }
  }
  handle().then(respond, () => respond({state: 'error'}));
  return true;
});

function chooseTab(tab) {
  return serialize(async () => {
    const pair = await get();
    if (expired(pair)) {
      await clear(pair);
      return {state: 'idle'};
    }
    const status = state => ({state, tab: pair.tab, connected: pair.frame != null});
    if (pair.erp === tab.id) return status('connected');
    if (pair.frame != null) {
      if (!tab.url || new URL(tab.url).origin !== sis) return status('connected');
      const details = await ext.scripting.executeScript({
        target: {tabId: tab.id, allFrames: true},
        func: readClassDetail,
        args: [sis],
      }).catch(() => []);
      const rows = details.filter(r => r.result);
      if (rows.length !== 1) return status('noDetail');
      const accepted = await sendDetail(pair, rows[0].result);
      return status(accepted ? 'added' : 'mismatch');
    }
    if (!tab.url || new URL(tab.url).origin !== sis) return status('waiting');
    const results = await ext.scripting.executeScript({
      target: {tabId: tab.id, allFrames: true},
      func: installCatalogReader,
      args: [pair.key, sis],
    }).catch(() => []);
    const frames = results.filter(r => r.result === true);
    if (frames.length !== 1) {
      await save({...pair, error: 'wrongTab'});
      return status('wrongTab');
    }
    await save({
      ...pair,
      erp: tab.id,
      frame: frames[0].frameId,
      until: Date.now() + 180000,
    });
    await ext.action.setBadgeBackgroundColor({tabId: tab.id, color: '#08775C'});
    await ext.action.setBadgeText({tabId: tab.id, text: 'ON'});
    return {state: 'paired', tab: pair.tab, connected: true};
  });
}

function sendDetail(pair, data) {
  return ext.tabs.sendMessage(pair.erp, {type: 'detail', key: pair.key, data},
    {frameId: pair.frame}).catch(() => false);
}

ext.tabs.onRemoved.addListener(id => {
  serialize(async () => {
    const pair = await get();
    if (pair && (id === pair.tab || id === pair.erp)) await clear(pair);
  });
});
