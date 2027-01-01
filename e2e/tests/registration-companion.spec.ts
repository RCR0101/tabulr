import { readFileSync } from 'node:fs';
import { test, expect } from '@playwright/test';
import { resolve } from 'node:path';

for (const mode of ['popup', 'floating', 'blocked']) {
  test('registration companion · ' + mode, async ({ page, browserName }) => {
    test.skip(mode === 'floating' && browserName !== 'chromium');
    await page.route('https://tabulr.test/', r => r.fulfill({
      contentType: 'text/html', body: '<button>Open</button>',
    }));
    await page.goto('https://tabulr.test/');
    await page.addScriptTag({ path: resolve(__dirname, '../../web/registration-companion.js') });
    const fixture = readFileSync(resolve(__dirname, '../../test/fixtures/registration_companion.json'), 'utf8');
    await page.evaluate(({mode, fixture}) => {
      const api = (window as any).tabulrRegistration;
      const model = JSON.parse(fixture);
      model.rows[0].availability = 'Open · 3/60 left · 2 min ago';
      model.rows[1].availability = 'Closed · 8 min ago';
      (window as any).expire = () => {
        model.rows[0].availability = 'Out of date · 15 min ago';
        api.render(JSON.stringify(model));
      };
      (window as any).sync = (busy: boolean) => {
        model.busy = busy;
        model.undo = null;
        model.sync = busy ? 'Saving…' : 'Synced';
        api.render(JSON.stringify(model));
      };
      if (mode === 'blocked') window.open = () => null;
      (window as any).recover = () => {
        model.rows[1].recovery = 'Try L3';
        api.render(JSON.stringify(model));
      };
      (window as any).replace = () => {
        delete model.rows[1].recovery;
        model.rows[1].id = 'CS F213 L3';
        model.rows[1].code = 0;
        model.rows[1].state = 'open';
        api.render(JSON.stringify(model));
      };
      document.querySelector('button')!.onclick = async () => {
        const result = await api.open(JSON.stringify(model), (id: string, state: string) => {
          if (state === 'closed') { document.title = 'closed'; return; }
          model.rows.find((r: {id: string}) => r.id === id)!.state = state === 'undo' ? 'open' : state;
          model.undo = state === 'undo' ? null : id;
          api.render(JSON.stringify(model));
          document.title = id + ' ' + state;
        }, mode !== 'floating');
        document.body.dataset.result = result;
      };
    }, {mode, fixture});
    await page.getByText('Open').click();
    await expect(page.locator('body')).toHaveAttribute('data-result', mode, { timeout: 5000 });
    if (mode === 'blocked') return;
    // Chromium's PiP does not always surface as a Playwright Page.
    if (mode === 'floating') {
      const read = () => page.evaluate(() =>
        (window as any).documentPictureInPicture.window.document.body.innerText);
      expect(await read()).toContain('COM 1234');
      expect(await read()).toContain('F112 ⧉');
      await page.evaluate(() =>
        (window as any).documentPictureInPicture.window.document.querySelector('.primary').click());
      expect(await read()).toContain('COM 1235');
    } else {
      const win = page.context().pages().find(p => p !== page)!;
      await win.setViewportSize({width: 356, height: 204});
      await win.evaluate(() => {
        Object.defineProperty(navigator, 'clipboard', {value:{
          writeText: async (value: string) => { document.body.dataset.copied = value; },
        }});
      });
      await expect(win.getByRole('combobox')).toHaveValue('MATH F112 P1');
      await expect(win.locator('select optgroup')).toHaveCount(2);
      await expect(win.locator('article')).toContainText('Open · 3/60 left · 2 min ago');
      await page.evaluate(() => (window as any).expire());
      await expect(win.locator('article')).toContainText('Out of date · 15 min ago');
      await expect(win.locator('body')).not.toContainText('3/60 left');
      await expect(win.getByText('COM 1234', {exact:false})).toBeVisible();
      expect(await win.evaluate(() => document.documentElement.scrollHeight <= innerHeight)).toBeTruthy();
      await win.screenshot({ path: test.info().outputPath('companion.png') });
      await win.getByRole('button', {name:'Copy F112'}).click();
      await expect(win.locator('body')).toHaveAttribute('data-copied', 'F112');
      await win.getByRole('button', {name:'Copy COM 1234'}).click();
      await expect(win.locator('body')).toHaveAttribute('data-copied', '1234');
      await win.setViewportSize({width: 320, height: 150});
      await expect(win.getByRole('button', {name:'Full'})).toBeInViewport();
      await win.getByRole('button', {name: '✓ Got it'}).click();
      await expect(page).toHaveTitle('MATH F112 P1 registered');
      await expect(win.getByRole('combobox')).toHaveValue('CS F213 L2');
      const undo = win.getByRole('button', {name:'Undo mark for MATH F112 P1'});
      await expect(undo).toBeInViewport();
      await undo.click();
      await expect(page).toHaveTitle('MATH F112 P1 undo');
      await expect(win.getByRole('combobox')).toHaveValue('MATH F112 P1');
      await win.keyboard.press('s');
      await expect(win.getByRole('combobox')).toHaveValue('CS F213 L2');
      await win.keyboard.press('f');
      await win.keyboard.press('Control+z');
      await expect(page).toHaveTitle('CS F213 L2 undo');
      await win.setViewportSize({width:320,height:150});
      await win.getByRole('button', {name:'Full'}).click();
      await expect(page).toHaveTitle('CS F213 L2 full');
      await expect(win.locator('select option:checked')).toContainText('Marked full · Closed');
      await expect(win.getByRole('combobox')).toHaveAttribute('title', /Marked full · Reported Closed/);
      await expect(win.getByText('Repairs ↗')).toBeVisible();
      await win.setViewportSize({width:356,height:204});
      await page.evaluate(() => (window as any).recover());
      await expect(win.getByText('Try L3')).toBeVisible();
      await expect(win.getByText('Review ↗')).toBeVisible();
      await win.setViewportSize({width:320,height:150});
      await win.evaluate(() => { (window as any).oldUndo = document.querySelector('.undo-mark'); });
      await page.evaluate(() => (window as any).replace());
      await expect(win.locator('.undo-mark')).toHaveCount(0);
      await win.evaluate(() => (window as any).oldUndo.click());
      await win.keyboard.press('Control+z');
      await expect(page).toHaveTitle('CS F213 L2 full');
      await expect(win.getByRole('combobox')).toHaveValue('CS F213 L3');
      await win.getByRole('button', {name:'Copy F213'}).click();
      await expect(win.locator('body')).toHaveAttribute('data-copied', 'F213');
      expect(await win.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBeTruthy();
      await expect(win.getByRole('button', {name:'Full'})).toBeInViewport();
      await win.getByRole('button', {name:'Previous section'}).click();
      await win.getByRole('button', {name:'Undo', exact:true}).click();
      await expect(page).toHaveTitle('MATH F112 P1 open');
      await expect(win.locator('.undo-mark')).toBeVisible();
      await page.evaluate(() => (window as any).sync(true));
      await expect(win.locator('.undo-mark')).toHaveCount(0);
      await expect(win.getByRole('button', {name:'Full'})).toBeDisabled();
      await win.keyboard.press('f');
      await expect(page).toHaveTitle('MATH F112 P1 open');
      await page.evaluate(() => (window as any).sync(false));
      await expect(win.getByRole('button', {name:'Full'})).toBeEnabled();
      await win.close();
      await expect(page).toHaveTitle('closed');
      await page.evaluate(() => (window as any).sync(false));
    }
    await page.evaluate(() => (window as any).tabulrRegistration.close());
    await expect.poll(() => page.context().pages().length).toBe(1);
  });
}
