// node --test build-index.test.js   (no network: fake Firestore and R2)
const test = require('node:test');
const assert = require('node:assert');
const crypto = require('crypto');
const { AcadDriveMaster } = require('./acad-drive-master.js');
const { CourseMatcher } = require('./match.js');

const ts = (iso) => ({ toDate: () => new Date(iso) });
const docs = [
  { id: 'a', data: { name: 'm1.pdf', path: 'PYQ/m1.pdf', storagePath: 'tabulr_drives/CS_F111/D1/PYQ/m1.pdf', size: 10, mimeType: 'application/pdf', driveName: 'D1', contributor: 'Asha', course_codes: ['CS F111'], driveFileId: 'g1', resource_type: 'pyq', uploadedAt: ts('2026-10-01T00:00:00Z') } },
  { id: 'b', data: { name: 'n.pdf', path: 'n.pdf', storagePath: 'tabulr_drives/CS_F111/D2/n.pdf', size: 5, mimeType: 'application/pdf', driveName: 'D2', course_codes: ['CS F111', 'IS F111'] } },
];

function fakeMaster(existingShards, duplicates = {}, overrides = {}) {
  const m = new AcadDriveMaster();
  const sent = [];
  m.matcher = new CourseMatcher({ courses: [], duplicates });
  m.credits = { D1: { properties: { drive_link: 'https://drive/D1' } } };
  const rows = (list) => ({ size: list.length, docs: list.map(d => ({ id: d.id, data: () => d.data })) });
  m.db = { collection: () => ({ get: async () => rows(Object.entries(overrides).map(([id, data]) => ({ id, data }))) }) };
  m.fileRecords = async () => rows(docs); // records.js has its own tests
  m.s3 = { send: async (cmd) => {
    sent.push(cmd);
    if (cmd.constructor.name === 'ListObjectsV2Command') {
      return { Contents: Object.entries(existingShards).filter(([Key]) => Key.startsWith(cmd.input.Prefix)).map(([Key, body]) => ({ Key, ETag: `"${crypto.createHash('md5').update(body).digest('hex')}"` })) };
    }
    return {};
  } };
  console.log = () => {};
  return { m, sent };
}

test('writes changed shards, skips unchanged, deletes stale, index last', async () => {
  const log = console.log;
  let { m, sent } = fakeMaster({});
  await m.buildIndex(false);
  const puts = sent.filter(c => c.constructor.name === 'PutObjectCommand').map(c => c.input);
  assert.deepStrictEqual(puts.map(p => p.Key), [
    'tabulr_meta/acad-drives/files/CS_F111.json', 'tabulr_meta/acad-drives/files/IS_F111.json', 'tabulr_private/blocked.json', 'tabulr_private/published.json', 'tabulr_private/published-text.json', 'tabulr_meta/acad-drives-index.json']);
  const cs = JSON.parse(puts[0].Body);
  assert.deepStrictEqual(cs.drives, { D1: { link: 'https://drive/D1', contributor: 'Asha' }, D2: {} });
  assert.strictEqual(cs.files[0].uploadedAt, '2026-10-01T00:00:00.000Z');
  assert.strictEqual(cs.files[0].url, undefined);
  assert.deepStrictEqual(cs.files[1].course_codes, ['CS F111', 'IS F111']);
  assert.deepStrictEqual(JSON.parse(puts.at(-1).Body).courses, [
    { code: 'CS F111', fileCount: 2, driveCount: 2, pyq: [1] }, { code: 'IS F111', fileCount: 1, driveCount: 1 }]);

  // Second run: CS unchanged, IS changed, an old shard is stale.
  const prev = { [puts[0].Key]: puts[0].Body, [puts[1].Key]: '{}', 'tabulr_meta/acad-drives/files/OLD.json': '{}' };
  ({ m, sent } = fakeMaster(prev));
  await m.buildIndex(false);
  console.log = log;
  const keys = sent.filter(c => c.constructor.name === 'PutObjectCommand').map(c => c.input.Key);
  assert.deepStrictEqual(keys, ['tabulr_meta/acad-drives/files/IS_F111.json', 'tabulr_private/blocked.json', 'tabulr_private/published.json', 'tabulr_private/published-text.json', 'tabulr_meta/acad-drives-index.json']);
  const del = sent.find(c => c.constructor.name === 'DeleteObjectsCommand').input.Delete.Objects;
  assert.deepStrictEqual(del, [{ Key: 'tabulr_meta/acad-drives/files/OLD.json' }]);
});

test("an admin's correction wins over the crawler, and can move a file to another course", async () => {
  const log = console.log;
  const { m, sent } = fakeMaster({}, {}, { a: { resource_type: 'solutions', exam: 'midsem', acad_year: 2023, semester: 1, course_codes: ['MATH F111'], tags: ['Makeup'] } });
  await m.buildIndex(false);
  console.log = log;
  const shard = (code) => JSON.parse(sent.find(c => c.input.Key === AcadDriveMaster.shardKey(code) && c.input.Body).input.Body);
  assert.deepStrictEqual(shard('CS F111').files.map(f => f.id), ['b']);
  const [f] = shard('MATH F111').files;
  assert.deepStrictEqual([f.id, f.resource_type, f.exam, f.acad_year, f.semester, f.tags], ['a', 'solutions', 'midsem', 2023, 1, ['Makeup']]);
  assert.strictEqual(f.storagePath, docs[0].data.storagePath); // the stored object doesn't move
  // Null clears what the crawler guessed; fields it doesn't name stay.
  const cleared = AcadDriveMaster.applyOverride({ name: 'x', exam: 'quiz', year: 2019, resource_type: 'pyq' }, { exam: null, acad_year: null });
  assert.deepStrictEqual(cleared, { name: 'x', exam: null, year: null, acad_year: null, resource_type: 'pyq' });
});

test('the Worker is told which private files to refuse, by hash, never one still shown', async () => {
  const log = console.log;
  const extra = [
    { id: 'c', data: { ...docs[0].data, storagePath: 'tabulr_drives/CS_F111/D1/marks.xlsx', duplicateOf: 'private' } },
    { id: 'd', data: { ...docs[0].data, duplicateOf: 'private' } }, // same object as 'a', which is still shown
    { id: 'e', data: { ...docs[0].data, storagePath: 'tabulr_drives/x.pdf', duplicateOf: 'a' } }, // an ordinary copy
    { id: 'f', data: { ...docs[0].data, storagePath: 'tabulr_drives/CS_F111/D2/marks.xlsx', duplicateOf: 'g' } }, // a copy of a copy of a private file
    { id: 'g', data: { ...docs[0].data, storagePath: 'tabulr_drives/CS_F111/D1/marks.xlsx', duplicateOf: 'c' } },
    { id: 'h', data: { ...docs[0].data, storagePath: 'tabulr_drives/y.pdf', duplicateOf: 'h' } }, // copies in a ring
  ];
  docs.push(...extra);
  const text = id => `tabulr_meta/acad-drives/text/${id}.txt`;
  const stored = { [text('a')]: 'A', [text('c')]: 'C', [text('e')]: 'E', [text('f')]: 'F' };
  const { m, sent } = fakeMaster(stored);
  const dry = fakeMaster(stored);
  await m.buildIndex(false);
  await dry.m.buildIndex(true);
  console.log = log;
  docs.splice(-extra.length);
  const { Body } = sent.find(c => c.input.Key === AcadDriveMaster.BLOCKED_KEY).input;
  const hidden = ['tabulr_drives/CS_F111/D1/marks.xlsx', 'tabulr_drives/CS_F111/D2/marks.xlsx', ...['c', 'd', 'f', 'g'].map(text)];
  assert.deepStrictEqual(JSON.parse(Body), hidden.map(AcadDriveMaster.pathHash).sort());
  const publication = sent.find(c => c.input.Key === AcadDriveMaster.PUBLISHED_KEY).input;
  const published = JSON.parse(publication.Body);
  const expected = [...docs.map(d => d.data.storagePath),
    ...['CS F111', 'IS F111'].flatMap(code => {
      const key = AcadDriveMaster.shardKey(code);
      return [key, key.replace('/files/', '/words/')];
    })];
  assert.deepStrictEqual(published, expected.map(AcadDriveMaster.pathHash).sort());
  const texts = sent.find(c => c.input.Key === AcadDriveMaster.PUBLISHED_TEXT_KEY).input;
  assert.deepStrictEqual(JSON.parse(texts.Body), docs.map(d => AcadDriveMaster.pathHash(text(d.id))).sort());
  // Their text goes too, once the list that refuses it is up. Other files keep theirs.
  const del = sent.find(c => c.constructor.name === 'DeleteObjectsCommand');
  assert.deepStrictEqual(del.input.Delete.Objects, [{ Key: text('c') }, { Key: text('f') }]);
  assert.ok(sent.findIndex(c => c.input.Key === AcadDriveMaster.BLOCKED_KEY) < sent.indexOf(del));
  assert.ok(dry.sent.every(c => c.constructor.name === 'ListObjectsV2Command'));
});

test('an address hashes the same however its accents are spelled', () => {
  assert.strictEqual(AcadDriveMaster.pathHash('marks e\u0301.xlsx'), AcadDriveMaster.pathHash('marks \u00e9.xlsx'));
});

test('dry run writes nothing', async () => {
  const log = console.log;
  const { m, sent } = fakeMaster({});
  await m.buildIndex(true);
  console.log = log;
  assert.ok(sent.every(c => c.constructor.name === 'ListObjectsV2Command'));
});

test('shard key matches the app (AcadDrivesService.shardUrl)', () => {
  assert.strictEqual(AcadDriveMaster.shardKey('CS  F111'), 'tabulr_meta/acad-drives/files/CS_F111.json');
  assert.strictEqual(AcadDriveMaster.shardKey('BITS F/A'), 'tabulr_meta/acad-drives/files/BITS_F-A.json');
});

test('files a course under its cross-listings, so a duplicate_courses edit needs no rescore', async () => {
  const log = console.log;
  const { m, sent } = fakeMaster({}, { 'CS F111': ['TA C162'] });
  await m.buildIndex(false);
  console.log = log;
  const keys = sent.filter(c => c.constructor.name === 'PutObjectCommand').map(c => c.input.Key);
  assert.ok(keys.includes('tabulr_meta/acad-drives/files/TA_C162.json'), keys.join(', '));
});

test('pyq summary: count and year range, junk years ignored', () => {
  const f = (resource_type, year) => ({ resource_type, year });
  assert.deepStrictEqual(AcadDriveMaster.pyqSummary([f('pyq', 2019), f('pyq', 2016), f('pyq', '2024'), f('pyq', 3021), f('pyq', new Date().getFullYear() + 1), f('notes', 2010)]), [5, 2016, 2024]);
  assert.deepStrictEqual(AcadDriveMaster.pyqSummary([f('pyq'), f('pyq')]), [2]);
  assert.strictEqual(AcadDriveMaster.pyqSummary([f('notes', 2020)]), null);
  // A term dates by its exams: Sem 2 of 2015-16 sat in 2016, Sem 1 of 2023-24 in 2023.
  const t = (acad_year, semester) => ({ resource_type: 'pyq', acad_year, semester });
  assert.deepStrictEqual(AcadDriveMaster.pyqSummary([t(2015, 2), t(2023, 1), f('pyq', 2019)]), [3, 2016, 2023]);
});

test('codes with exactly the same files are listed once, under a current code', () => {
  const shard = (code, ...ids) => ({ code, files: ids.map(id => ({ id })) });
  const { aliases, hidden } = AcadDriveMaster.groupSameCourses([
    shard('IS F211', 'a', 'b'), shard('CS F211', 'b', 'a'), shard('CS C363', 'a', 'b'),
    shard('MATH F112', 'm'), shard('MATH F211', 'n', 'm'), // overlap is not sameness
    shard('unclassified', 'u'), shard('XYZ F101', 'u'),
  ], new Set(['CS F211', 'IS F211']));
  assert.deepStrictEqual(aliases.get('CS F211'), ['IS F211', 'CS C363']);
  assert.deepStrictEqual([...hidden].sort(), ['CS C363', 'IS F211']);
  assert.strictEqual(aliases.has('MATH F112') || aliases.has('MATH F211'), false);
  assert.strictEqual(aliases.has('XYZ F101'), false);
});
