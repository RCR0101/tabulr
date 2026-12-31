// Exercise the shipped companion with synthetic rows. All requests stay in the test context.
const { chromium, firefox, webkit } = require('../../e2e/node_modules/playwright');
const { resolve } = require('node:path');
const model = require('../../test/fixtures/registration_companion.json');
const out = resolve('build/interaction-audit/companion');
require('node:fs').mkdirSync(out, { recursive: true });
const ids = ['CS F303 L1','CS F303 T1','CS F303 P1','CS F363 L1','CS F363 P2','CS F364 L1','CS F364 T4','AN F312 L1','BIOT F422 L1'];
model.rows = ids.map((id,i) => ({
  ...model.rows[i%2], id, course: id.substring(0, id.lastIndexOf(' ')),
  title:['Computer Networks','Compiler Construction','Formal Languages and Automata Theory','Design Studio','Nanobiotechnology'][i<3?0:i<5?1:i<7?2:i-4], instructor:'Prof. Venkataraman Subramanian',
  state: i<5 ? 'registered' : i===5?'full':'open', code:10980+i,
  availability: i===5?'Closed · 8 min ago':'Open · 125/200 left · 2 min ago',
  recovery:i===5?'L3 moves BIOT F422 to L2':null,
}));
(async()=>{
  for(const [name, engine] of Object.entries({chromium,firefox,webkit})){
    const browser=await engine.launch();
    try{
      const page=await browser.newPage();
      await page.route('**/*', r=>r.fulfill({contentType:'text/html',body:'<button>Open</button>'}));
      await page.goto('https://tabulr.test/');
      await page.addScriptTag({path:resolve('web/registration-companion.js')});
      await page.evaluate(m=>document.querySelector('button').onclick=()=>window.tabulrRegistration.open(JSON.stringify(m),()=>{},true),model);
      const [win]=await Promise.all([page.waitForEvent('popup'),page.click('button')]);
      win.setDefaultTimeout(3500);
      for(const [width,height,tab,label] of [[320,150,'','compact'],[400,540,'Focus','focus'],[400,540,'All','all'],[400,540,'Summary','summary'],[320,400,'Summary','narrow']]){
        await win.setViewportSize({width,height});
        if(tab) await win.locator('.tabs button').filter({hasText:tab}).click();
        await win.screenshot({path:resolve(out,name+'_'+label+'.png')});
        const counts=await win.evaluate(()=>{
          const panel=document.querySelector('.scroll');
          if (!panel || !panel.clientHeight) return null;
          const rows=Array.from(panel.querySelectorAll('.sec-row'));
          const clipped=rows.filter(row=>row.getBoundingClientRect().bottom>row.closest('.group').getBoundingClientRect().bottom+1);
          return {rows:rows.length, clippedByGroup:clipped.length, scrollRange:panel.scrollHeight-panel.clientHeight};
        });
        if(tab){
          const assert=require('node:assert/strict');
          assert.equal(counts?.rows,ids.length);
          assert.equal(counts.clippedByGroup,0);
          assert.ok(counts.scrollRange>0);
          if(tab==='All'){
            for(let i=0;i<ids.length;i++){
              await win.keyboard.press('ArrowDown');
              assert.ok(await win.locator('.sec-row.current').evaluate(row=>{
                const panel=row.closest('.scroll').getBoundingClientRect();
                const bounds=row.getBoundingClientRect();
                return bounds.top>=panel.top-1 && bounds.bottom<=panel.bottom+1;
              }),name+' keyboard navigation must reveal the active row');
            }
          }
          const last=win.locator('.scroll .sec-row').last();
          await last.scrollIntoViewIfNeeded();
          assert.ok(await last.evaluate(row=>{
            const panel=row.closest('.scroll').getBoundingClientRect();
            const bounds=row.getBoundingClientRect();
            return bounds.top>=panel.top-1 && bounds.bottom<=panel.bottom+1;
          }), name+' '+label+' last section must be reachable');
          await win.locator('.scroll').evaluate(panel=>panel.scrollTop=0);
        }
        console.log(name,label,JSON.stringify(counts));
      }
    }finally{await browser.close();}
  }
})().catch(e=>{console.error(e);process.exitCode=1;});
