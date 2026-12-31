const messages = {
  idle: ['Start in Tabulr', 'Choose Account → Section availability in Tabulr. Select assigned courses and connect to ERP. Use this browser profile for both sites.'],
  waiting: ['Choose a catalog tab', 'Open a separate ERP tab for checks. Keep your registration tab free.'],
  wrongTab: ['Find the subject list', 'Finish signing in if needed, then follow these steps in a dedicated ERP tab.'],
  paired: ['Catalog connected', 'Leave this tab open and untouched. Switch back to Tabulr to see section status. Use another ERP tab to register.'],
  connected: ['Checks are on', 'Tabulr publishes assigned sections every 15 minutes. Keep the catalog tab open and use another tab to register.'],
  noDetail: ['No seat count here', 'To add a count, open Class Details for a section in your assignment and click the reader there. Automatic checks will continue.'],
  mismatch: ['Count not added', 'Wait for the section to appear in Tabulr. Check the campus, term and section, then refresh Class Details and try again.'],
  added: ['Seat count added', 'You’ll see it in Tabulr shortly. Counts clear when the next automatic status check starts.'],
  stopped: ['Disconnected', 'Checks stopped. You’re still signed in to ERP. To start again, use Connect reader in Section availability.'],
  error: ['Try opening the reader again', 'If this keeps happening, return to Section availability and reconnect.'],
};
const el = id => document.getElementById(id);
const send = (type, tab) => chrome.runtime.sendMessage({type, tab});
function show({state, tab, connected} = {}) {
  [el('title').textContent, el('description').textContent] = messages[state] || messages.error;
  const setup = state === 'waiting' || state === 'wrongTab';
  el('badge').textContent = connected ? 'Connected' : setup ? 'Setup' : 'Off';
  el('badge').classList.toggle('active', !!connected);
  document.querySelector('ol').hidden = !setup;
  const back = el('back'), stop = el('stop');
  back.hidden = state === 'stopped' || state === 'error';
  back.textContent = tab == null ? 'Open Tabulr' : 'Back to Tabulr';
  back.onclick = () => send('tabulr', tab).then(() => window.close()).catch(() => show({state:'error'}));
  stop.hidden = tab == null;
  stop.textContent = connected ? 'Disconnect' : 'Cancel setup';
  stop.onclick = () => send('disconnect', tab).then(show).catch(() => show({state:'error'}));
}
send('choose').then(show).catch(() => show({state:'error'}));
