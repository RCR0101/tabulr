import { DurableObject } from 'cloudflare:workers';

// Requests a day. Every Worker on the account shares the free plan's 100,000,
// and past that the CGPA calculator stops too, so Acad Drives gets half. A
// person's share covers zipping the biggest courses; PDF viewers fetch a file
// in pieces, and each piece is a request.
export const DAILY = { file: 1500, meta: 300, everyone: 50_000 };

/**
 * Today's counts for everyone, stored as one small row per user + one row for
 * the global total instead of rewriting a growing all-users map on every hit.
 */
export class Meter extends DurableObject {
  #day = null;
  #epoch = 0;
  #total = 0;
  #users = new Map();

  async #ensureDay() {
    const day = new Date().toISOString().slice(0, 10); // resets at 00:00 UTC, as the plan does
    if (this.#day === day) return this.#epoch;
    const [savedDay, savedEpoch] = await Promise.all([
      this.ctx.storage.get('day'),
      this.ctx.storage.get('epoch'),
    ]);
    if (savedDay !== day) {
      this.#day = day;
      this.#epoch = (savedEpoch ?? 0) + 1;
      this.#total = 0;
      this.#users.clear();
      await Promise.all([
        this.ctx.storage.put('day', day),
        this.ctx.storage.put('epoch', this.#epoch),
        this.ctx.storage.put('total', 0),
      ]);
      // Clean up yesterday's per-user rows best-effort so DO storage stays tiny.
      if (this.ctx.storage.list && this.ctx.storage.delete) {
        const prefix = `u:${this.#epoch}:`;
        const old = [];
        for (const k of (await this.ctx.storage.list({ prefix: 'u:' })).keys()) {
          if (!k.startsWith(prefix)) old.push(k);
        }
        // One delete takes 128 keys at most.
        for (let i = 0; i < old.length; i += 128) await this.ctx.storage.delete(old.slice(i, i + 128));
      }
      return this.#epoch;
    }
    this.#day = day;
    this.#epoch = savedEpoch ?? 0;
    this.#total = (await this.ctx.storage.get('total')) ?? 0;
    this.#users.clear();
    return this.#epoch;
  }

  async #userCount(epoch, userId) {
    if (this.#users.has(userId)) return this.#users.get(userId);
    const saved = await this.ctx.storage.get(`u:${epoch}:${userId}`);
    const counts = saved ?? { file: 0, meta: 0 };
    this.#users.set(userId, counts);
    return counts;
  }

  /** Counts one request, or says which limit refuses it: 'you' or 'everyone'. */
  async take(userId, kind) {
    const epoch = await this.#ensureDay();
    const mine = await this.#userCount(epoch, userId);
    if (mine[kind] >= DAILY[kind]) return 'you';
    if (this.#total >= DAILY.everyone) return 'everyone';
    mine[kind]++;
    this.#total++;
    // The free plan writes 100,000 rows a day for the whole account; two a
    // request would have spent them all at this counter's own limit. Every tenth
    // total is enough: a restart forgets nine requests at most.
    await Promise.all([
      this.ctx.storage.put(`u:${epoch}:${userId}`, mine),
      this.#total % 10 === 0 && this.ctx.storage.put('total', this.#total),
    ]);
    return null;
  }

  /** What is left today; the MCP server's usage_left shows it. */
  async left(userId) {
    const epoch = await this.#ensureDay();
    const mine = await this.#userCount(epoch, userId);
    return {
      files: { left: DAILY.file - (mine.file ?? 0), of: DAILY.file },
      everyone: { left: DAILY.everyone - this.#total, of: DAILY.everyone },
    };
  }
}
