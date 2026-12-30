// This worker only routes messages between two explicitly paired documents.
// No host grants, cookie access, network requests or persistent storage.
importScripts('catalog.js');

const app = 'https://tabulr.net';
const sis = 'https://sis.erp.bits-pilani.ac.in';
const signIn = sis + '/psp/sisprd/?cmd=login&languageCd=ENG';
const memory = chrome.storage.session;
const get = async () => (await memory.get('pair')).pair;
const save = pair => memory.set({pair});
const validSender = s => s.frameId === 0 && s.documentId && s.tab?.id != null &&
  s.origin === app && new URL(s.url).origin === app;
const expired = pair => !pair || Date.now() >= pair.until;

function send(pair, type, plan) {
  return chrome.tabs.sendMessage(pair.erp, {type, key: pair.key, plan},
    {documentId: pair.frame});
}

async function clear(pair) {
  if (!pair) return;
  await memory.remove('pair');
  if (pair.frame) {
    await send(pair, 'stop').catch(() => {});
    await chrome.action.setBadgeText({tabId: pair.erp, text: ''}).catch(() => {});
  }
}

// Serialize pairing, polling and revocation across tabs. Each read only takes
// a snapshot of local state. Slow ERP page transitions run in the reader.
let queue = Promise.resolve();
function serialize(fn) {
  const result = queue.then(fn);
  queue = result.catch(() => {});
  return result;
}

chrome.runtime.onMessageExternal.addListener((msg, sender, respond) => {
  if (!validSender(sender)) return;
  if (msg?.type === 'ping') {
    respond({ready: true});
    return;
  }
  if (!['start', 'read', 'stop'].includes(msg?.type)) return;
  serialize(async () => {
    let pair = await get();
    if (expired(pair)) {
      await clear(pair);
      pair = null;
    }
    if (msg.type === 'start') {
      // A reload can interrupt the previous document's pagehide message.
      if (pair?.tab === sender.tab.id && pair.doc !== sender.documentId) {
        await clear(pair);
        pair = null;
      }
      if (pair) return {state: 'busy'};
      await save({doc: sender.documentId, tab: sender.tab.id,
        key: crypto.randomUUID(), until: Date.now() + 600000});
      // Only the fixed sign-in page, once for a newly approved setup.
      if (msg.open === true && sender.tab.active) {
        await chrome.tabs.create({url: signIn}).catch(() => {});
      }
      return {state: 'waiting'};
    }
    if (pair?.doc !== sender.documentId || pair.tab !== sender.tab.id) return {state: 'ended'};
    if (msg.type === 'stop') {
      await clear(pair);
      return {state: 'ended'};
    }
    if (!pair.frame) return {state: pair.error || 'waiting'};
    try {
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
});

function chooseTab(tab) {
  return serialize(async () => {
    const pair = await get();
    if (expired(pair)) {
      await clear(pair);
      return {state: 'idle'};
    }
    const status = state => ({state, tab: pair.tab, connected: !!pair.frame});
    if (pair.erp === tab.id) return status('connected');
    if (pair.frame) {
      // A second, explicitly selected tab may contribute one count.
      if (!tab.url || new URL(tab.url).origin !== sis) return status('connected');
      const details = await chrome.scripting.executeScript({
        target: {tabId: tab.id, allFrames: true},
        func: readClassDetail, args: [sis],
      }).catch(() => []);
      const rows = details.filter(r => r.result);
      if (rows.length !== 1) return status('noDetail');
      const accepted = await sendDetail(pair, rows[0].result);
      return status(accepted ? 'added' : 'mismatch');
    }
    if (!tab.url || new URL(tab.url).origin !== sis) return status('waiting');
    const results = await chrome.scripting.executeScript({
      target: {tabId: tab.id, allFrames: true},
      func: installCatalogReader, args: [pair.key, sis],
    }).catch(() => []);
    const frames = results.filter(r => r.result === true);
    if (frames.length !== 1) {
      await save({...pair, error: 'wrongTab'});
      return status('wrongTab');
    }
    await save({...pair, erp: tab.id, frame: frames[0].documentId,
      until: Date.now() + 180000});
    await chrome.action.setBadgeBackgroundColor({tabId: tab.id, color: '#08775C'});
    await chrome.action.setBadgeText({tabId: tab.id, text: 'ON'});
    return {state: 'paired', tab: pair.tab, connected: true};
  });
}

function sendDetail(pair, data) {
  return chrome.tabs.sendMessage(pair.erp, {type: 'detail', key: pair.key, data},
    {documentId: pair.frame}).catch(() => false);
}

// Only the toolbar popup can choose a tab. The website never sees tab IDs.
chrome.runtime.onMessage.addListener((msg, sender, respond) => {
  if (sender.id !== chrome.runtime.id || sender.url !== chrome.runtime.getURL('popup.html')) return;
  async function handle() {
    if (msg.type === 'choose') {
      const [tab] = await chrome.tabs.query({active: true, lastFocusedWindow: true});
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
        const tab = await chrome.tabs.update(pair.tab, {active: true});
        await chrome.windows.update(tab.windowId, {focused: true});
      } else {
        await chrome.tabs.create({url: app});
      }
      return {state: 'opened'};
    }
  }
  handle().then(respond, () => respond({state: 'error'}));
  return true;
});

chrome.tabs.onRemoved.addListener(id => {
  serialize(async () => {
    const pair = await get();
    if (pair && (id === pair.tab || id === pair.erp)) await clear(pair);
  });
});
