// The Acad Drives day counter (acad-drives/src/meter.js), which tabulr-mcp reads
// too. Cloudflare puts an object near whoever asks first, for good: the one
// called "all" landed in Marseille, and every request from India waited for it.
export const driveMeter = (meters) => meters.get(meters.idFromName('all-apac'), { locationHint: 'apac' });
