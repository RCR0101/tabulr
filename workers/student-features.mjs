// The web app receives these changes through Firestore snapshots. Workers
// check the same public flags even for signed links and prebuilt snapshots.
const fields = [
  'mcp_off', 'drive_files_off',
  ...['hyderabad', 'pilani', 'goa'].flatMap(c => [`seating_${c}_off`, `degree_audit_${c}_off`]),
];

const local = new Map();
export async function featureFlags(project) {
  if (!project) throw new Error('Missing Firebase project');
  const hit = local.get(project);
  if (hit?.until > Date.now()) return hit.flags;
  const edge = globalThis.caches?.default;
  const key = `https://tabulr.internal/student-switches/v1/${project}`;
  const cached = await edge?.match(key);
  if (cached) {
    const row = await cached.json();
    if (row.until > Date.now()) {
      local.set(project, row);
      return row.flags;
    }
  }
  const url = new URL(`https://firestore.googleapis.com/v1/projects/${project}/databases/(default)/documents/reference/app_config`);
  for (const name of fields) url.searchParams.append('mask.fieldPaths', name);
  const response = await fetch(url.toString(), { signal: AbortSignal.timeout(5000) });
  if (!response.ok) throw new Error(`Student switches unavailable (${response.status})`);
  const doc = await response.json();
  const flags = Object.fromEntries(fields.map(name => [name, doc.fields?.[name]?.booleanValue === true]));
  const row = { flags, until: Date.now() + 60_000 };
  local.set(project, row);
  await edge?.put(key, Response.json(row, { headers: { 'Cache-Control': 'max-age=60' } })).catch(() => {});
  return flags;
}
