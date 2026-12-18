// Every limit on the MCP server, per day unless it says otherwise. The free
// plan is shared by all of the account's Workers: 100,000 requests, and 1,000
// KV writes, of which one new connection takes about 6. Per-minute limits are
// the ratelimits in wrangler.toml; Acad Drives has its own in
// workers/acad-drives/src/meter.js.

/** One student. */
export const STUDENT = { call: 200, gen: 30 };
/** Everyone together. */
export const EVERYONE = { calls: 10_000, authorize: 140, register: 100 };
export const PER_MINUTE = { call: 20, gen: 5 };
/** At or under this many left, an answer mentions it. */
export const LOW = { call: 20, gen: 5 };
export const NAMES = { call: 'lookups', gen: 'timetable builds' };
export const RESETS = '05:30 IST';
