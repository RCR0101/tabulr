// Offline extension integration. Only the two .test hosts in the fixture have
// a standing grant. Production uses the student's toolbar click (activeTab).
import {test} from 'node:test';
import assert from 'node:assert/strict';
import {chromium} from 'playwright';
import {readFile,writeFile,mkdtemp,rm,copyFile} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {buildLocalReader, localOrigin} from '../tool/build_local_erp_reader.mjs';
const root = fileURLToPath(new URL('../', import.meta.url));
const reader = path.join(root,'extensions','erp-reader');
const web = await readFile(path.join(root,'web','erp-reader.js'),'utf8');
const manifest = JSON.parse(await readFile(path.join(reader,'manifest.json'),'utf8'));

test('the website has no SIS addresses, secrets or network adapter', () => {
  assert.deepEqual(manifest.permissions,['activeTab','scripting','storage']);
  assert.equal(manifest.host_permissions,undefined);
  assert.deepEqual(manifest.externally_connectable.matches,['https://tabulr.net/*']);
  assert.doesNotMatch(web,/fetch\(|\.GBL|sis\.erp|cookie|localStorage|sessionStorage|console\./i);
});

test('the local package accepts only the selected localhost port', async t => {
  const dir = await mkdtemp(path.join(tmpdir(), 'tabulr-local-reader-'));
  t.after(() => rm(dir, {recursive: true, force: true}));
  await buildLocalReader(dir);
  const local = JSON.parse(await readFile(path.join(dir, 'manifest.json'), 'utf8'));
  assert.deepEqual(local.externally_connectable.matches, ['http://localhost/*']);
  assert.deepEqual(local.permissions, manifest.permissions);
  assert.equal(local.host_permissions, undefined);
  const context = await chromium.launchPersistentContext('', {
    channel: 'chromium', headless: true,
    args: ['--disable-extensions-except=' + dir, '--load-extension=' + dir],
  });
  t.after(() => context.close());
  await context.route('**/*', route => route.fulfill({contentType: 'text/html', body: '<body></body>'}));
  const page = await context.newPage();
  for (const origin of ['http://localhost:8081', 'https://tabulr.net', localOrigin]) {
    await page.goto(origin);
    await page.addScriptTag({content: web});
    assert.equal(await page.evaluate(() => window.tabulrErp.available()), origin === localOrigin);
    const state = await page.evaluate(() => new Promise(resolve => {
      window.tabulrErp.connect('{}', raw => resolve(JSON.parse(raw).state));
    }));
    assert.equal(state, origin === localOrigin ? 'waiting' : 'missing', origin);
  }
  await page.evaluate(() => window.tabulrErp.disconnect());
});

test('reader pairs to one document, reads only matching sections and revokes access', {timeout:90000}, async t => {
  const dir = await mkdtemp(path.join(tmpdir(),'tabulr-reader-'));
  t.after(()=>rm(dir,{recursive:true,force:true}));
  const mock = {...manifest,host_permissions:['https://sis.test/*'],
    externally_connectable:{matches:['https://planner.test/*']}};
  await writeFile(path.join(dir,'manifest.json'),JSON.stringify(mock));
  for (const file of ['popup.html','popup.js','popup.css','icon.png']) {
    await copyFile(path.join(reader,file),path.join(dir,file));
  }
  for(const file of ['worker.js','catalog.js']){
    let source = await readFile(path.join(reader,file),'utf8');
    source = source.replaceAll('tabulr.net','planner.test').replaceAll('sis.erp.bits-pilani.ac.in','sis.test');
    await writeFile(path.join(dir,file),source);
  }
  const context=await chromium.launchPersistentContext('',{channel:'chromium',headless:true,
    args:['--disable-extensions-except='+dir,'--load-extension='+dir]});
  t.after(()=>context.close());
  const worker=context.serviceWorkers()[0] || await context.waitForEvent('serviceworker');
  const hits=[];
  await context.route('**/*', route=>{
    const url=new URL(route.request().url());
    if (url.protocol === 'chrome-extension:') return route.continue();
    hits.push(url.hostname);
    return route.fulfill({contentType:'text/html',body:'<!doctype html><body></body>'});
  });
  const page=await context.newPage();
  await page.goto('https://planner.test/');
  await page.addScriptTag({content:web});
  // A real extension popup document in a background tab, so the selected
  // fixture stays active. Fixture hosts are intercepted above, even for login.
  const popup = async (target, expected) => {
    await target.bringToFront();
    const opened = context.waitForEvent('page');
    await worker.evaluate(() => chrome.tabs.create({active:false, url:chrome.runtime.getURL('popup.html')}));
    const view = await opened;
    await view.waitForFunction(() => document.querySelector('h1')?.textContent !== 'Checking this tab…' && document.querySelector('h1'), null, {timeout: 4000});
    assert.equal(await view.locator('h1').innerText(), expected);
    return view;
  };
  const idle = await popup(page, 'Start in Registration');
  await idle.close();
  const signIn = context.waitForEvent('page');
  await page.evaluate(()=>{
    window.received=[];
    window.tabulrErp.connect(JSON.stringify({
      campus:'Hyderabad',term:'SECOND SEMESTER 2026-2027',codes:['CS F212']
    }), s=>window.received.push(JSON.parse(s)), true);
  });
  await page.waitForFunction(()=>window.received.length);
  assert.equal(await page.evaluate(()=>window.received[0].state),'waiting');
  const login = await signIn;
  await login.waitForURL('https://sis.test/psp/sisprd/**');
  const guide = await popup(login, 'Find the subject list');
  assert.equal(await guide.locator('ol li').count(), 3);
  await guide.close();
  await login.close();
  const second=await context.newPage();
  await second.goto('https://planner.test/other');
  const id = new URL(worker.url()).hostname;
  assert.equal(await second.evaluate(async id=>(await chrome.runtime.sendMessage(id,{type:'start'})).state,id),'busy');
  const erp=await context.newPage();
  await erp.goto('https://sis.test/catalog');
  await erp.evaluate(()=>{
    const show = () => {
      document.body.innerHTML = 'Birla Institute of Tech & Sci Select subject code to display or hide course information '+
        '<a id="SSR_ALPHANUM_C">C</a><a id="GROUP_BOX_1$1">CS - CS</a><a id="CRSE_NBR$0">F212</a>';
      document.querySelector('[id^=CRSE_NBR]').onclick=()=>{
        document.body.innerHTML='Course Detail CS F212 - DATABASE SYSTEMS Campus Hyderabad Campus '+
          '<a>Return to Course List</a> Terms Offered <select id="TERM_ALT"><option value="first">FIRST SEMESTER 2026-2027</option><option value="second">SECOND SEMESTER 2026-2027</option></select>'+
          '<input type=button value="Add to Planner"><input type=button value="Show Sections">';
        document.querySelector('a').onclick=show;
        document.querySelector('input').onclick=()=>window.modified=true;
        document.querySelector('input:last-child').onclick=()=>{
          const term = document.querySelector('#TERM_ALT').selectedOptions[0];
          window.requestedTerm = term.value;
          document.body.insertAdjacentHTML('beforeend','CS F212 Sections for ' + term.text +
            '<table><tr><td><a id="CLASS_SECTION$0">L1-LEC (100)</a></td><td id="CLASS_STATUS$0"><img alt="Open"></td></tr></table>');
        };
      };
    };
    show();
  });
  const choose = async url => worker.evaluate(async url=>{
    const [tab]=await chrome.tabs.query({url});
    await globalThis.chooseTab(tab);
  },url);
  const other=await context.newPage();
  await other.goto('https://sis.test/other');
  await choose('https://sis.test/other');
  await page.waitForFunction(()=>window.received.at(-1)?.state==='wrongTab');
  const paired = await popup(erp, 'Catalog connected');
  assert.equal(await paired.locator('#stop').innerText(), 'Disconnect');
  await paired.close();
  const again = await popup(erp, 'Checks are on');
  await again.close();
  await page.waitForFunction(()=>window.received.at(-1)?.state==='connected',null,{timeout:22000});
  const result=await page.evaluate(()=>window.received.at(-1));
  assert.equal(await erp.evaluate(()=>window.requestedTerm),'second');
  assert.deepEqual(result.snapshots[0].sections,[{id:'CS F212 L1',status:'Open'}]);
  assert.ok(Math.abs(result.next-result.snapshots[0].at-900000) < 15000);
  assert.equal(await erp.evaluate(()=>window.modified),undefined);
  const detail=await context.newPage();
  await detail.goto('https://sis.test/detail');
  const details='Class Details CS F212 - L1 | SECOND SEMESTER 2026-2027 | Status Open Class Number 100 Campus Hyderabad Campus '+
    '<span id="SSR_CLS_DTL_WRK_AVAILABLE_SEATS">4</span><span id="SSR_CLS_DTL_WRK_ENRL_CAP">25</span>';
  await detail.setContent(details.replace('Hyderabad','Goa'));
  await choose('https://sis.test/detail');
  const read=()=>page.evaluate(async id=>chrome.runtime.sendMessage(id,{type:'read',
    plan:{campus:'Hyderabad',term:'SECOND SEMESTER 2026-2027',codes:['CS F212']}}),id);
  assert.equal((await read()).snapshots[0].sections[0].seats,undefined);
  await detail.setContent(details.replace('SECOND SEMESTER','FIRST SEMESTER'));
  await choose('https://sis.test/detail');
  assert.equal((await read()).snapshots[0].sections[0].seats,undefined);
  await detail.setContent(details);
  const added = await popup(detail, 'Seat count added');
  await added.close();
  assert.equal((await read()).snapshots[0].sections[0].seats,4);
  const stop = await popup(erp, 'Checks are on');
  await stop.locator('#stop').click();
  await stop.getByRole('heading', {name:'Disconnected', exact:true}).waitFor();
  await stop.close();
  assert.equal((await read()).state,'ended');
  await page.evaluate(()=>window.tabulrErp.disconnect());
  assert.deepEqual(await worker.evaluate(()=>chrome.storage.session.get()),{});
  // A disconnect while the catalog is loading must cancel subsequent clicks.
  await page.evaluate(async id=>chrome.runtime.sendMessage(id,{type:'start'}),id);
  await choose('https://sis.test/catalog');
  assert.equal((await read()).state,'checking');
  await page.evaluate(async id=>chrome.runtime.sendMessage(id,{type:'stop'}),id);
  await erp.waitForTimeout(1800);
  assert.equal(await erp.locator('[id^=CLASS_SECTION]').count(),0);
  assert.equal((await read()).state,'ended');
  // Simulate an interrupted pagehide with a start made outside the bridge.
  const start = () => page.evaluate(async id=>
    (await chrome.runtime.sendMessage(id,{type:'start'})).state,id);
  assert.equal(await start(),'waiting');
  await page.reload();
  assert.equal(await start(),'waiting');
  await page.evaluate(async id=>chrome.runtime.sendMessage(id,{type:'stop'}),id);
  assert.ok(hits.every(h=>['planner.test','sis.test'].includes(h)));
});
