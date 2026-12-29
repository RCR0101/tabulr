import { writeFileSync } from 'node:fs';
import type { Page } from '@playwright/test';

export const SLOWER = Number(process.env.SLOWER ?? 4);

/** Records the CPU while [work] runs and [after] ms more, to [file].cpuprofile. */
export async function record(page: Page, file: string, work: () => Promise<unknown>, after = 1500) {
  const cdp = await page.context().newCDPSession(page);
  await cdp.send('Emulation.setCPUThrottlingRate', { rate: SLOWER });
  await cdp.send('Profiler.enable');
  await cdp.send('Profiler.setSamplingInterval', { interval: 250 });
  await cdp.send('Profiler.start');
  await work();
  await page.waitForTimeout(after);
  const { profile } = await cdp.send('Profiler.stop');
  writeFileSync(`${file}.cpuprofile`, JSON.stringify(profile));
  await cdp.send('Emulation.setCPUThrottlingRate', { rate: 1 });
  await cdp.detach();
}

export const wheel = async (page: Page) => {
  await page.mouse.move(760, 450);
  for (let i = 0; i < 25; i++) { await page.mouse.wheel(0, 240); await page.waitForTimeout(30); }
};
