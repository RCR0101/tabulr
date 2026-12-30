// The crawler publishes the exact objects represented in the student index.
// Coalesce parallel downloads so one ZIP doesn't read the manifest per file.
export function publicationCheck(manifestKey) {
  let publication;
  let loading;
  async function loadPublication(bucket, now) {
    const object = await bucket.get(manifestKey);
    const rows = await object?.json();
    if (!Array.isArray(rows) || !rows.every(row => typeof row === 'string' && /^[a-f0-9]{16}$/.test(row))) {
      throw new Error('No valid publication manifest');
    }
    return { at: now, hashes: new Set(rows) };
  }

  return async function isPublished(bucket, key, now = Date.now()) {
    if (!publication || now - publication.at >= 600_000) {
      loading ??= loadPublication(bucket, now).finally(() => { loading = null; });
      publication = await loading;
    }
    return publication.hashes.has(await pathHash(key));
  };
}

export async function pathHash(key) {
  // R2 finds a file under any Unicode spelling of its key; the list has one (pathHash).
  const h = new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(key.normalize('NFC'))));
  return [...h.slice(0, 8)].map((b) => b.toString(16).padStart(2, '0')).join('');
}
