import { DurableObject } from 'cloudflare:workers';

// Requests a day. Every Worker on the account shares the free plan's 100,000,
// and past that the CGPA calculator stops too, so Acad Drives gets half. A
// person's share covers zipping the biggest courses; PDF viewers fetch a file
// in pieces, and each piece is a request.
export const DAILY = { file: 1500, meta: 300, everyone: 50_000 };

/** Today's counts for everyone, in one object: one request and one row per count. */
export class Meter extends DurableObject {
  async #today() {
    const day = new Date().toISOString().slice(0, 10); // resets at 00:00 UTC, as the plan does
    this.counts ??= await this.ctx.storage.get('counts');
    if (this.counts?.day !== day) this.counts = { day, total: 0, users: {} };
    return this.counts;
  }

  /** Counts one request, or says which limit refuses it: 'you' or 'everyone'. */
  async take(userId, kind) {
    const c = await this.#today();
    const mine = (c.users[userId] ??= { file: 0, meta: 0 });
    if (mine[kind] >= DAILY[kind]) return 'you';
    if (c.total >= DAILY.everyone) return 'everyone';
    mine[kind]++;
    c.total++;
    await this.ctx.storage.put('counts', c);
    return null;
  }

  /** What is left today; the MCP server's usage_left shows it. */
  async left(userId) {
    const c = await this.#today();
    return {
      files: { left: DAILY.file - (c.users[userId]?.file ?? 0), of: DAILY.file },
      everyone: { left: DAILY.everyone - c.total, of: DAILY.everyone },
    };
  }
}
