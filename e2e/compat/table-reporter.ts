import type { FullResult, Reporter, TestCase, TestResult } from '@playwright/test/reporter';
import { appendFileSync, writeFileSync } from 'node:fs';

/** Tests down the side, browsers across the top. */
export default class implements Reporter {
  private rows = new Map<string, Map<string, string>>();
  private errors: string[] = [];

  onTestEnd(test: TestCase, result: TestResult) {
    const browser = test.parent.project()!.name;
    if (!this.rows.has(test.title)) this.rows.set(test.title, new Map());
    this.rows.get(test.title)!.set(browser, result.status === 'passed' ? 'ok' : result.status === 'skipped' ? '-' : 'FAIL');
    if (result.status !== 'passed' && result.status !== 'skipped' && result.retry === test.retries) {
      const why = (result.error?.message ?? result.status).replace(/\u001b\[\d+m/g, '').split('\n').filter(Boolean).slice(0, 6).join(' ');
      this.errors.push(`- **${browser}, ${test.title}:** ${why.slice(0, 400)}`);
    }
  }

  onEnd(_: FullResult) {
    const browsers = [...new Set([...this.rows.values()].flatMap((r) => [...r.keys()]))];
    const line = (cells: string[]) => `| ${cells.join(' | ')} |`;
    const table = [
      line(['Test', ...browsers]), line(['---', ...browsers.map(() => '---')]),
      ...[...this.rows].map(([title, r]) => line([title, ...browsers.map((b) => r.get(b) ?? '')])),
      '', ...this.errors, '',
    ].join('\n');
    writeFileSync('compat-results.md', table);
    if (process.env.GITHUB_STEP_SUMMARY) appendFileSync(process.env.GITHUB_STEP_SUMMARY, table);
  }
}
