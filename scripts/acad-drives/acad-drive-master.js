#!/usr/bin/env node

const admin = require('firebase-admin');
const { S3Client, ListObjectsV2Command, DeleteObjectsCommand, PutObjectCommand, GetObjectCommand, DeleteObjectCommand, CopyObjectCommand } = require('@aws-sdk/client-s3');
const { google } = require('googleapis');
const fs = require('fs').promises;
const fsSync = require('fs');
const path = require('path');
const readline = require('readline');
const crypto = require('crypto');
const { execFile } = require('child_process');
const { promisify } = require('util');
require('dotenv').config({ path: path.join(__dirname, '.env') });
const { classifyResource } = require('./classify');
const { CourseMatcher, crossValidate } = require('./match');
const { review } = require('./review');
const { reviewer } = require('./enrich/store');
const { FileRecords, stamped } = require('./records');

const execFileAsync = promisify(execFile);

class AcadDriveMaster {
  constructor() {
    this.db = null;
    this.s3 = null;
    this.drive = null;
    this.courses = [];       // [{ code, name }] from courses_master
    this.nicknames = {};     // nicknames.json as written
    this.matcher = null;     // CourseMatcher (match.js), built in initialize()
    this.duplicateCourses = {};
    this.courseAliases = {};
    this.branches = [];      // reference/branches/data: semester CDCs, DELs, HUELs
    this.credits = {};

    this.config = {
      serviceAccountPath: process.env.SERVICE_ACCOUNT_PATH || path.join(__dirname, 'serviceAccountKey.json'),
      nicknamesFile: path.join(__dirname, 'nicknames.json'),
      tokenPath: process.env.GDRIVE_TOKEN_PATH || path.join(__dirname, 'gdrive-token.json'),
      downloadsDir: process.env.DOWNLOADS_DIR || path.join(__dirname, 'downloads'),
      r2: {
        accountId: process.env.CLOUDFLARE_ACCOUNT_ID,
        accessKeyId: process.env.CLOUDFLARE_R2_ACCESS_KEY_ID,
        secretAccessKey: process.env.CLOUDFLARE_R2_SECRET_ACCESS_KEY,
        bucketName: process.env.CLOUDFLARE_R2_BUCKET_NAME,
        endpoint: process.env.CLOUDFLARE_R2_ENDPOINT,
        publicUrl: process.env.CLOUDFLARE_R2_PUBLIC_URL,
        customDomain: process.env.CLOUDFLARE_R2_CUSTOM_DOMAIN
      },
      compressionThreshold: 500 * 1024 * 1024,
      basePath: 'tabulr_drives',
      concurrency: 3,
      driveConcurrency: 2,
    };

    this.SCOPES = ['https://www.googleapis.com/auth/drive.readonly'];
    this.stats = { processed: 0, uploaded: 0, skipped: 0, errors: [] };
    this.driveStats = {};
    this.verbose = process.argv.includes('--verbose');
    this.ignoredExtensions = new Set(['.ini', '.tmp', '.log', '.bak', '.cache', '.lock', '.crdownload', '.part', '.partial', '.pyc', '.pyo', '.class', '.o', '.obj', '.dll', '.so', '.dylib']);
    this.ignoredFiles = new Set(['.ds_store', 'thumbs.db', 'desktop.ini', '.gitkeep', '.gitignore']);
    // Names ending in "~" (and ".bak" above) are editor backups: run.par~ next to run.par.
    this.ignoredFolders = new Set(['completed', '.git', '__macosx']);
    // Code-environment folders students sync along with an assignment. One
    // drive's .venv alone put ~19k pandas/numpy files into the catalogue.
    this.junkFolders = new Set(['.venv', 'venv', 'site-packages', '__pycache__', 'node_modules',
      '.ipynb_checkpoints', '.idea', '.vscode', '.git', '__macosx']);
    for (const f of this.junkFolders) this.ignoredFolders.add(f);
    this.nonAcademicExtensions = new Set([
      '.exe', '.msi', '.hlp', '.dat', '.shk', '.dll', '.sys', '.bat',
      '.bin', '.iso', '.dmg',
    ]);
  }

  async runBatch(tasks, concurrency) {
    const results = [];
    let i = 0;
    async function next() {
      const idx = i++;
      if (idx >= tasks.length) return;
      try {
        results[idx] = await tasks[idx]();
      } catch (err) {
        results[idx] = { error: err };
      }
      await next();
    }
    const workers = Array.from({ length: Math.min(concurrency, tasks.length) }, () => next());
    await Promise.all(workers);
    return results;
  }

  // Logging helpers
  dim(text) { return `\x1b[2m${text}\x1b[0m`; }
  green(text) { return `\x1b[32m${text}\x1b[0m`; }
  red(text) { return `\x1b[31m${text}\x1b[0m`; }
  yellow(text) { return `\x1b[33m${text}\x1b[0m`; }
  cyan(text) { return `\x1b[36m${text}\x1b[0m`; }
  bold(text) { return `\x1b[1m${text}\x1b[0m`; }

  initDriveStats(driveName) {
    this.driveStats[driveName] = { processed: 0, uploaded: 0, skipped: 0, errors: 0, unclassified: 0, startTime: Date.now() };
  }

  driveProgress(driveName) {
    const s = this.driveStats[driveName];
    if (!s) return '';
    const total = s.uploaded + s.skipped + s.errors;
    return this.dim(`[${total}/${s.processed} done]`);
  }

  printDriveSummary(driveName) {
    const s = this.driveStats[driveName];
    if (!s) return;
    const elapsed = ((Date.now() - s.startTime) / 1000).toFixed(1);
    const parts = [];
    if (s.processed > 0) parts.push(`${s.processed} files`);
    if (s.uploaded > 0) parts.push(this.green(`${s.uploaded} uploaded`));
    if (s.skipped > 0) parts.push(this.dim(`${s.skipped} skipped`));
    if (s.errors > 0) parts.push(this.red(`${s.errors} errors`));
    if (s.unclassified > 0) parts.push(this.yellow(`${s.unclassified} unclassified`));
    console.log(`  └─ ${parts.join(' · ')} ${this.dim(`(${elapsed}s)`)}`);
  }

  async initialize() {
    console.log('🚀 Initializing Acad Drive Master...');
    await this.initializeFirebase();
    await this.loadCourseNumbers();
    await this.loadNicknames();
    await this.loadSources();
    this.matcher = this.newMatcher();
    console.log(`✅ Loaded ${this.courses.length} courses, ${Object.keys(this.nicknames).length} nicknames`);
  }

  async initializeFirebase() {
    if (this.db) return;
    const serviceAccount = JSON.parse(await fs.readFile(this.config.serviceAccountPath, 'utf8'));
    admin.initializeApp({ credential: admin.credential.cert(serviceAccount) });
    this.db = admin.firestore();
    console.log('✅ Firebase initialized');
    await this.loadDuplicateCourses();
    await this.loadCourseAliases();
    await this.loadBranches();
  }

  async initializeR2() {
    if (this.s3) return;
    this.s3 = new S3Client({
      endpoint: this.config.r2.endpoint,
      credentials: {
        accessKeyId: this.config.r2.accessKeyId,
        secretAccessKey: this.config.r2.secretAccessKey
      },
      region: 'auto'
    });
    console.log('✅ R2 initialized');
  }

  /** Every file record, from the saved copy plus what changed since. See records.js. */
  async fileRecords(options) {
    await this.initializeR2();
    const Bucket = this.config.r2.bucketName;
    this.records ??= new FileRecords(this.db, {
      get: (Key) => this.s3.send(new GetObjectCommand({ Bucket, Key }))
        .then(async (r) => Buffer.from(await r.Body.transformToByteArray()), (e) => { if (e.name === 'NoSuchKey') return null; throw e; }),
      put: (Key, Body) => this.s3.send(new PutObjectCommand({ Bucket, Key, Body, ContentType: 'application/gzip' })),
    }, { full: process.argv.includes('--full') });
    return this.records.load(options);
  }

  async initializeGoogleDrive() {
    if (this.drive) return;
    const credentials = this.loadGDriveCredentials();
    const credType = credentials.web || credentials.installed;
    const { client_secret, client_id, redirect_uris } = credType;
    const oAuth2Client = new google.auth.OAuth2(client_id, client_secret, redirect_uris[0]);

    if (fsSync.existsSync(this.config.tokenPath)) {
      const token = JSON.parse(await fs.readFile(this.config.tokenPath, 'utf8'));
      oAuth2Client.setCredentials(token);
    } else {
      await this.getGDriveAccessToken(oAuth2Client);
    }

    this.drive = google.drive({ version: 'v3', auth: oAuth2Client });
    console.log('✅ Google Drive initialized');
  }

  loadGDriveCredentials() {
    const clientId = process.env.GOOGLE_DRIVE_CLIENT_ID;
    const clientSecret = process.env.GOOGLE_DRIVE_CLIENT_SECRET;
    const redirectUri = process.env.GOOGLE_DRIVE_REDIRECT_URI || 'urn:ietf:wg:oauth:2.0:oob';

    if (!clientId || !clientSecret) {
      throw new Error('Google Drive credentials not found in .env file');
    }

    return {
      web: {
        client_id: clientId,
        client_secret: clientSecret,
        redirect_uris: [redirectUri]
      }
    };
  }

  async getGDriveAccessToken(oAuth2Client) {
    const authUrl = oAuth2Client.generateAuthUrl({ access_type: 'offline', scope: this.SCOPES });
    console.log('Authorize this app by visiting:', authUrl);

    const rl = readline.createInterface({ input: process.stdin, output: process.stdout });
    const code = await new Promise(resolve => rl.question('Enter the code: ', resolve));
    rl.close();

    const { tokens } = await oAuth2Client.getToken(code);
    oAuth2Client.setCredentials(tokens);
    await fs.writeFile(this.config.tokenPath, JSON.stringify(tokens));
    console.log('Token stored');
  }

  async loadCourseNumbers() {
    // The published list is the same 2,900 courses in one document. Sorted as
    // their records are: where two courses tie, the matcher names the first.
    const { entriesJson } = (await this.db.doc('campuses/hyderabad/catalog/courses_master').get()).data();
    const id = (row) => (row.course_code || '').replace(/ /g, '_');
    for (const row of JSON.parse(entriesJson).sort((a, b) => (id(a) < id(b) ? -1 : 1))) {
      const code = (row.course_code || '').trim();
      const name = (row.title || '').trim();
      if (code && name) this.courses.push({ code, name });
    }
  }

  async loadDuplicateCourses() {
    try {
      const doc = await this.db.collection('reference').doc('duplicate_courses').get();
      if (doc.exists) {
        this.duplicateCourses = doc.data().codeMap || {};
        console.log(`✅ Loaded ${Object.keys(this.duplicateCourses).length} duplicate course mappings from Firebase`);
      }
    } catch (err) {
      console.log(`⚠️  Could not load duplicate courses from Firebase: ${err.message}`);
      this.duplicateCourses = {};
    }
  }

  async loadCourseAliases() {
    try {
      const doc = await this.db.collection('reference').doc('course_aliases').get();
      if (doc.exists) {
        this.courseAliases = doc.data().aliasMap || {};
        console.log(`✅ Loaded ${Object.keys(this.courseAliases).length} course aliases from Firebase`);
      }
    } catch (err) {
      console.log(`⚠️  Could not load course aliases from Firebase: ${err.message}`);
      this.courseAliases = {};
    }
  }

  // The context tier reads short forms against a semester's CDCs; without
  // these it simply never fires.
  async loadBranches() {
    try {
      const snap = await this.db.collection('reference/branches/data').get();
      this.branches = snap.docs.filter(d => d.id !== '_metadata').map(d => d.data());
      console.log(`✅ Loaded ${this.branches.length} branch structures`);
    } catch (err) {
      console.log(`⚠️  Could not load branch structures: ${err.message}`);
      this.branches = [];
    }
  }

  newMatcher() {
    return new CourseMatcher({
      courses: this.courses, duplicates: this.duplicateCourses, aliases: this.courseAliases, nicknames: this.nicknames,
      branches: this.branches,
      // Parsed from the Bulletin's course descriptions (see README).
      bulletin: JSON.parse(fsSync.readFileSync(path.join(__dirname, 'bulletin-titles.json'), 'utf8')),
    });
  }

  // { "disco": "CS F222" }, or for a nickname two courses share,
  // { "fm": [{ "course": "ME F212", "context": ["mech", "fluid"] }, …] }.
  async loadNicknames() {
    this.nicknames = JSON.parse(await fs.readFile(this.config.nicknamesFile, 'utf8'));
  }

  // The drive registry lives in Firestore (admin-only), not a JSON file, so
  // approving a submission in the app is all it takes to get a drive synced.
  async loadSources() {
    const snapshot = await this.db.collection('acad_drives_sources').get();
    for (const doc of snapshot.docs) {
      const s = doc.data();
      if (!s.name || s.disabled) continue;
      this.credits[s.name] = {
        name: s.name,
        properties: { drive_link: s.driveLink || 'NA', contributor: s.contributor || 'Unknown' },
        courseCode: s.courseCode || null,
        pins: s.pins || {}, // { "<folder path>": "CODE" }, set with `pin`
      };
    }
  }

  // Saved Moodle pages from "CMS/LMS Rips" folders: announcement bodies and
  // link stubs (median 327 bytes), not course material. HTML elsewhere is kept.
  isMoodleStub(filePath) {
    return /\.html?$/i.test(filePath) && /\b(cms|lms)[ _]*rips\b/i.test(filePath);
  }

  sanitizePath(str) {
    return str.replace(/[^\w\-\.]/g, '_').replace(/\.{2,}/g, '_').replace(/_+/g, '_').replace(/^_|_$/g, '');
  }

  // Course codes for one file, cross-listings expanded, or ['unclassified'];
  // plus the tier and the words that decided it. Rules are in match.js.
  assign(driveName, filePath) {
    const src = this.credits[driveName] || {};
    const r = this.matcher.match(driveName, filePath, { driveCode: src.courseCode, pins: src.pins });
    // An installer gets a course from its own path, never from the drive name alone.
    if (r.tier === 'drive' && this.nonAcademicExtensions.has(path.extname(filePath).toLowerCase())) r.codes = [];
    return { ...r, codes: r.codes.length ? this.matcher.expand(r.codes) : ['unclassified'] };
  }

  // assign() for the crawl, counting the file.
  countAssigned(driveName, filePath) {
    const r = this.assign(driveName, filePath);
    this.stats.processed++;
    const ds = this.driveStats[driveName];
    if (ds) {
      ds.processed++;
      if (r.codes[0] === 'unclassified') ds.unclassified++;
    }
    return r;
  }

  printAssigned(mark, filePath, { codes, tier, via }) {
    const none = codes[0] === 'unclassified';
    console.log(`  ${none ? '?' : mark} ${filePath} → ${none ? this.yellow('unclassified') : codes.join(', ')}${tier ? this.dim(` (${tier}: ${via})`) : ''}`);
  }

  async purgeFirebase(dryRun = false) {
    await this.initializeFirebase();
    console.log(`\n🗑️  ${dryRun ? '[DRY RUN] ' : ''}Purging Firebase acad_drives_files collection...`);

    const snapshot = await this.db.collection('acad_drives_files').get();
    const total = snapshot.size;

    if (total === 0) {
      console.log('📭 No documents to delete');
      return;
    }

    console.log(`📊 Found ${total} documents`);

    if (!dryRun) {
      const confirmed = await this.confirm(`Delete ${total} documents?`);
      if (!confirmed) {
        console.log('❌ Cancelled');
        return;
      }
    }

    const batchSize = 500;
    let deleted = 0;

    while (true) {
      const batch = await this.db.collection('acad_drives_files').limit(batchSize).get();
      if (batch.empty) break;

      if (dryRun) {
        deleted += batch.size;
        console.log(`  Would delete ${batch.size} documents`);
        break;
      }

      const writeBatch = this.db.batch();
      batch.docs.forEach(doc => writeBatch.delete(doc.ref));
      await writeBatch.commit();
      deleted += batch.size;
      console.log(`  Deleted ${deleted}/${total}`);
    }

    console.log(`✅ ${dryRun ? 'Would delete' : 'Deleted'} ${deleted} documents`);
  }

  async purgeR2(dryRun = false) {
    await this.initializeR2();
    console.log(`\n🗑️  ${dryRun ? '[DRY RUN] ' : ''}Purging R2 bucket...`);

    const objects = [];
    let token = null;

    do {
      const params = { Bucket: this.config.r2.bucketName, MaxKeys: 1000 };
      if (token) params.ContinuationToken = token;
      const response = await this.s3.send(new ListObjectsV2Command(params));
      if (response.Contents) objects.push(...response.Contents);
      token = response.NextContinuationToken;
    } while (token);

    console.log(`📊 Found ${objects.length} objects`);

    if (objects.length === 0) {
      console.log('📭 Bucket is empty');
      return;
    }

    if (!dryRun) {
      const confirmed = await this.confirm(`Delete ${objects.length} objects?`);
      if (!confirmed) {
        console.log('❌ Cancelled');
        return;
      }
    }

    for (let i = 0; i < objects.length; i += 1000) {
      const batch = objects.slice(i, i + 1000);
      if (dryRun) {
        console.log(`  Would delete batch of ${batch.length} objects`);
        continue;
      }

      await this.s3.send(new DeleteObjectsCommand({
        Bucket: this.config.r2.bucketName,
        Delete: { Objects: batch.map(o => ({ Key: o.Key })) }
      }));
      console.log(`  Deleted ${Math.min(i + 1000, objects.length)}/${objects.length}`);
    }

    console.log(`✅ ${dryRun ? 'Would delete' : 'Deleted'} ${objects.length} objects`);
  }

  async purgeJunk(dryRun = false) {
    await this.initializeFirebase();
    await this.initializeR2();
    console.log(`\n🗑️  ${dryRun ? '[DRY RUN] ' : ''}Purging junk files (build artifacts, bytecode, etc.)...`);

    const snapshot = await this.fileRecords();
    console.log(`📊 Scanning ${snapshot.size} files...`);

    const junkDocs = [];
    for (const doc of snapshot.docs) {
      const data = doc.data();
      const name = data.name || '';
      const ext = path.extname(name).toLowerCase();
      const folder = (data.path || '').toLowerCase().split('/').slice(0, -1)
        .find(f => this.junkFolders.has(f));
      if (folder) {
        junkDocs.push({ doc, data, ext: `${folder}/` });
      } else if (this.isMoodleStub(data.path || name)) {
        junkDocs.push({ doc, data, ext: 'moodle .html' });
      } else if (this.ignoredExtensions.has(ext) || name.endsWith('~')) {
        junkDocs.push({ doc, data, ext: name.endsWith('~') ? '~ backup' : ext });
      }
    }

    if (junkDocs.length === 0) {
      console.log('✅ No junk files found');
      return;
    }

    const extCounts = {};
    for (const { ext } of junkDocs) {
      extCounts[ext] = (extCounts[ext] || 0) + 1;
    }
    console.log(`\n🔍 Found ${junkDocs.length} junk files:`);
    for (const [ext, count] of Object.entries(extCounts).sort((a, b) => b[1] - a[1])) {
      console.log(`  ${ext}: ${count}`);
    }

    if (dryRun) {
      for (const { data, ext } of junkDocs) {
        console.log(`  ${ext} ${data.driveName}/${data.path || data.name}`);
      }
      console.log(`\n🔍 Dry run — no files deleted`);
      return;
    }

    const confirmed = await this.confirm(`Delete ${junkDocs.length} junk files from R2 + Firebase?`);
    if (!confirmed) {
      console.log('❌ Cancelled');
      return;
    }

    let deleted = 0;
    let r2Deleted = 0;
    let errors = 0;

    for (const { doc, data } of junkDocs) {
      try {
        if (data.storagePath) {
          await this.s3.send(new DeleteObjectCommand({
            Bucket: this.config.r2.bucketName,
            Key: data.storagePath,
          }));
          r2Deleted++;
        }
        await doc.ref.delete();
        this.records.forget(doc.id);
        deleted++;
        if (deleted % 100 === 0) console.log(`  ${deleted}/${junkDocs.length} deleted`);
      } catch (e) {
        errors++;
        console.error(`  ❌ ${data.name}: ${e.message}`);
      }
    }

    console.log(`\n✅ Deleted ${deleted} Firestore docs, ${r2Deleted} R2 objects${errors > 0 ? `, ${errors} errors` : ''}`);
  }

  // R2 objects under tabulr_drives/ that no file doc points at: copies left
  // behind by re-uploads and failed runs. Students can't reach them.
  async purgeOrphans(dryRun) {
    await this.initializeFirebase();
    await this.initializeR2();
    const docs = await this.fileRecords();
    const used = new Set(docs.docs.map(d => d.data().storagePath));
    const orphans = [];
    let ContinuationToken;
    do {
      const res = await this.s3.send(new ListObjectsV2Command({
        Bucket: this.config.r2.bucketName, Prefix: `${this.config.basePath}/`, ContinuationToken,
      }));
      for (const o of res.Contents || []) if (!used.has(o.Key)) orphans.push(o);
      ContinuationToken = res.IsTruncated ? res.NextContinuationToken : undefined;
    } while (ContinuationToken);
    for (const o of orphans) console.log(`  - ${o.Key} ${this.dim(this.formatBytes(o.Size || 0))}`);
    const bytes = orphans.reduce((n, o) => n + (o.Size || 0), 0);
    console.log(`\n🧹 ${orphans.length} unreferenced objects, ${this.formatBytes(bytes)}`);
    if (dryRun || !orphans.length) return;
    for (let i = 0; i < orphans.length; i += 1000) {
      await this.s3.send(new DeleteObjectsCommand({
        Bucket: this.config.r2.bucketName,
        Delete: { Objects: orphans.slice(i, i + 1000).map(o => ({ Key: o.Key })) },
      }));
    }
    console.log(`✓ Deleted ${orphans.length}`);
  }

  async uploadFromDrives(dryRun = false) {
    await this.initializeFirebase();
    await this.initializeR2();
    await this.loadExisting(dryRun);
    this.dryRun = dryRun;

    let hasGoogleDrive = false;

    const driveEntries = Object.entries(this.credits);
    const mode = dryRun ? this.yellow('[DRY RUN]') : '';
    console.log(`\n${this.bold('📤 Upload')} ${mode} ${driveEntries.length} drives · concurrency: ${this.config.driveConcurrency} drives × ${this.config.concurrency} files`);
    console.log(this.dim('─'.repeat(60)));

    const needsDrive = driveEntries.some(([, d]) => {
      const link = d.properties?.drive_link;
      return link && link !== 'NA';
    });
    if (needsDrive) {
      await this.initializeGoogleDrive();
    }

    let driveIndex = 0;
    const driveTasks = driveEntries.map(([driveName, driveData]) => async () => {
      const idx = ++driveIndex;
      const driveLink = driveData.properties?.drive_link;
      const contributor = driveData.properties?.contributor || 'Unknown';
      this.initDriveStats(driveName);

      const label = driveLink && driveLink !== 'NA'
        ? (driveLink.includes('/file/d/') ? '📄' : '📁')
        : '📂';
      console.log(`\n${label} ${this.bold(driveName)} ${this.dim(`(${idx}/${driveEntries.length})`)} ${this.dim(`by ${contributor}`)}`);

      if (driveLink && driveLink !== 'NA') {
        try {
          const { id: driveId, isFile } = this.extractDriveId(driveLink);
          if (isFile) {
            await this.processSingleDriveFile(driveId, driveName, contributor, dryRun);
          } else {
            await this.processDriveFolder(driveId, driveName, contributor, dryRun);
          }
        } catch (error) {
          console.error(`  ${this.red('✗')} ${error.message}`);
          this.stats.errors.push({ drive: driveName, error: error.message });
          this.driveStats[driveName].errors++;
        }
      }

      const localDir = path.join(this.config.downloadsDir, driveName);
      try {
        await fs.access(localDir);
        console.log(`  ${this.dim('+ local:')} ${localDir}`);
        await this.processLocalFolder(localDir, driveName, contributor, '', dryRun);
      } catch {
        // Directory doesn't exist — skip silently
      }

      this.printDriveSummary(driveName);
    });

    await this.runBatch(driveTasks, this.config.driveConcurrency);

    this.printStats();
  }

  extractDriveId(url) {
    const patterns = [
      /folders\/([a-zA-Z0-9-_]+)/,
      /file\/d\/([a-zA-Z0-9-_]+)/,
      /id=([a-zA-Z0-9-_]+)/,
    ];
    for (const pattern of patterns) {
      const match = url.match(pattern);
      if (match) return { id: match[1], isFile: url.includes('/file/d/') };
    }
    throw new Error(`Invalid drive URL: ${url}`);
  }

  // Every file under a Drive folder with its path, a level at a time with 12
  // folders listed at once. Walking one folder at a time made the weekly sync
  // take ~3 hours to find ~60 new files among ~48k. (One query for several
  // folders, "'a' in parents or 'b' in parents", returns almost nothing for
  // folders shared with us rather than owned, so it is one query per folder.)
  async listDriveTree(rootId) {
    const files = [];
    let level = [{ id: rootId, path: '' }];
    while (level.length) {
      const results = await this.runBatch(level.map(folder => () => this._listChildren(folder.id)), 12);
      const next = [];
      for (const [i, r] of results.entries()) {
        if (r?.error) throw r.error;
        for (const f of r) {
          const relativePath = level[i].path;
          const filePath = relativePath ? `${relativePath}/${f.name}` : f.name;
          if (f.mimeType === 'application/vnd.google-apps.folder') {
            if (!this.ignoredFolders.has(f.name.toLowerCase())) next.push({ id: f.id, path: filePath });
          } else {
            files.push({ file: f, filePath, relativePath });
          }
        }
      }
      level = next;
    }
    return files;
  }

  async _listChildren(folderId) {
    const out = [];
    let pageToken;
    do {
      const res = await this.withRetry(() => this.drive.files.list({
        q: `'${folderId}' in parents and trashed = false`,
        fields: 'nextPageToken, files(id, name, mimeType, size)',
        pageSize: 1000,
        pageToken,
      }));
      out.push(...(res.data.files || []));
      pageToken = res.data.nextPageToken;
    } while (pageToken);
    return out;
  }

  async withRetry(fn, attempts = 4) {
    for (let i = 1; ; i++) {
      try {
        return await fn();
      } catch (error) {
        if (i >= attempts || !this._isRetryable(error)) throw error;
        await new Promise(r => setTimeout(r, 1000 * 2 ** i + Math.random() * 1000));
      }
    }
  }

  async processDriveFolder(folderId, driveName, contributor, dryRun) {
    const uploadQueue = [];
    for (const { file, filePath, relativePath } of await this.listDriveTree(folderId)) {
      const ext = path.extname(file.name).toLowerCase();
      const baseName = file.name.toLowerCase();
      // Shortcuts, forms and sites have no file to copy.
      const unsupported = file.mimeType.includes('google-apps') && !this.getExportMimeType(file.mimeType);
      if (this.ignoredExtensions.has(ext) || this.ignoredFiles.has(baseName) || baseName.startsWith('._') || baseName.endsWith('~')
          || this.isMoodleStub(filePath) || unsupported) {
        this.stats.skipped++;
        continue;
      }

      const match = this.countAssigned(driveName, filePath);
      const bestCodes = match.codes;

      if (dryRun) {
        const ex = this.checkFileExists(file.id);
        const isNew = !(ex.inFirebase && ex.inR2);
        this.countDryRun(driveName, isNew);
        // Every file the apply would upload, plus anything unclassified.
        if (isNew || bestCodes[0] === 'unclassified' || this.verbose) {
          this.printAssigned(isNew ? this.green('+') : '·', filePath, match);
        }
        continue;
      }

      uploadQueue.push({ file, filePath, bestCodes, relativePath });
    }

    if (uploadQueue.length > 0) {
      const tasks = uploadQueue.map(({ file, filePath, bestCodes, relativePath: relPath }) => () =>
        this._uploadDriveFile(file, filePath, bestCodes, driveName, contributor, relPath)
      );
      await this.runBatch(tasks, this.config.concurrency);
    }
  }

  async _uploadDriveFile(file, filePath, bestCodes, driveName, contributor, relativePath) {
    const ds = this.driveStats[driveName];
    try {
      const existsResult = this.checkFileExists(file.id);

      if (existsResult.inFirebase && existsResult.inR2) {
        this.stats.skipped++;
        if (ds) ds.skipped++;
        if (this.verbose) console.log(`  ${this.dim('· skip')} ${file.name}`);
        return;
      } else if (existsResult.inFirebase || existsResult.inR2) {
        if (this.verbose) console.log(`  ${this.yellow('⟳')} ${file.name} ${this.dim('(partial, re-uploading)')}`);
        await this.cleanupPartialUpload(file.id, existsResult);
      }

      const localPath = await this.downloadFile(file.id, file.name, file.mimeType);
      let uploadPath = localPath;

      const fileStats = await fs.stat(localPath);
      if (fileStats.size >= this.config.compressionThreshold) {
        uploadPath = await this.compressFile(localPath) || localPath;
      }

      const primaryCode = bestCodes[0];
      const r2Key = this.buildR2Path(primaryCode, driveName, relativePath, path.basename(uploadPath));
      const publicUrl = await this.uploadToR2(uploadPath, r2Key);

      await this.createFirebaseEntry({
        name: file.name,
        path: filePath,
        storagePath: r2Key,
        firebaseUrl: publicUrl,
        courseCode: primaryCode,
        courseCodes: bestCodes,
        driveName,
        contributor,
        mimeType: file.mimeType,
        size: fileStats.size,
        driveFileId: file.id
      });

      await fs.unlink(localPath).catch(() => {});
      if (uploadPath !== localPath) await fs.unlink(uploadPath).catch(() => {});

      this.stats.uploaded++;
      if (ds) ds.uploaded++;
      if (this.verbose) console.log(`  ${this.green('✓')} ${file.name} → ${bestCodes[0]}`);
    } catch (error) {
      const errDetail = this._formatError(error);
      if (this._isRetryable(error) && !file._retried) {
        file._retried = true;
        const delay = 2000 + Math.random() * 3000;
        if (this.verbose) console.log(`  ${this.yellow('⟳')} ${file.name}: ${errDetail}, retrying in ${(delay/1000).toFixed(1)}s...`);
        await new Promise(r => setTimeout(r, delay));
        return this._uploadDriveFile(file, filePath, bestCodes, driveName, contributor, relativePath);
      }
      if (ds) ds.errors++;
      console.error(`  ${this.red('✗')} ${file.name}: ${errDetail}`);
      this.stats.errors.push({ file: file.name, error: errDetail });
    }
  }

  _isRetryable(error) {
    const code = error.code || error.status || error?.response?.status;
    if (code === 429 || code === 403 || code === 500 || code === 503) return true;
    const msg = (error.message || '').toLowerCase();
    return msg.includes('rate') || msg.includes('quota') || msg.includes('unknown')
        || msg.includes('timeout') || msg.includes('econnreset') || msg.includes('socket');
  }

  async processSingleDriveFile(fileId, driveName, contributor, dryRun) {
    const meta = await this.drive.files.get({
      fileId,
      fields: 'id, name, mimeType, size',
    });
    const file = meta.data;
    const filePath = file.name;
    const match = this.countAssigned(driveName, filePath);
    const bestCodes = match.codes;
    this.printAssigned('·', filePath, match);

    if (dryRun) {
      const ex = this.checkFileExists(file.id);
      this.countDryRun(driveName, !(ex.inFirebase && ex.inR2));
      return;
    }

    try {
      const existsResult = this.checkFileExists(file.id);
      if (existsResult.inFirebase && existsResult.inR2) {
        console.log(`    ⏭️  Already uploaded, skipping`);
        this.stats.skipped++;
        return;
      } else if (existsResult.inFirebase || existsResult.inR2) {
        console.log(`    ⚠️  Partial upload detected, cleaning up...`);
        await this.cleanupPartialUpload(file.id, existsResult);
      }

      const localPath = await this.downloadFile(file.id, file.name, file.mimeType);
      let uploadPath = localPath;

      const fileStats = await fs.stat(localPath);
      if (fileStats.size >= this.config.compressionThreshold) {
        uploadPath = await this.compressFile(localPath) || localPath;
      }

      const primaryCode = bestCodes[0];
      const r2Key = this.buildR2Path(primaryCode, driveName, '', path.basename(uploadPath));
      const publicUrl = await this.uploadToR2(uploadPath, r2Key);

      await this.createFirebaseEntry({
        name: file.name,
        path: filePath,
        storagePath: r2Key,
        firebaseUrl: publicUrl,
        courseCode: primaryCode,
        courseCodes: bestCodes,
        driveName,
        contributor,
        mimeType: file.mimeType,
        size: fileStats.size,
        driveFileId: file.id
      });

      await fs.unlink(localPath).catch(() => {});
      if (uploadPath !== localPath) await fs.unlink(uploadPath).catch(() => {});

      this.stats.uploaded++;
    } catch (error) {
      console.error(`    ❌ ${error.message}`);
      this.stats.errors.push({ file: file.name, error: error.message });
    }
  }

  async processLocalFolder(localDir, driveName, contributor, relativePath, dryRun) {
    let entries;
    try {
      entries = await fs.readdir(localDir, { withFileTypes: true });
    } catch (err) {
      console.error(`    ❌ Cannot read directory ${localDir}: ${err.message}`);
      return;
    }

    const uploadQueue = [];

    for (const entry of entries) {
      const filePath = relativePath ? `${relativePath}/${entry.name}` : entry.name;
      const fullPath = path.join(localDir, entry.name);

      if (entry.isDirectory()) {
        if (this.ignoredFolders.has(entry.name.toLowerCase())) {
          if (this.verbose) console.log(`  ${this.dim('⏭ skip folder:')} ${entry.name}`);
          continue;
        }
        await this.processLocalFolder(fullPath, driveName, contributor, filePath, dryRun);
        continue;
      }

      const ext = path.extname(entry.name).toLowerCase();
      const baseName = entry.name.toLowerCase();
      if (this.ignoredExtensions.has(ext) || this.ignoredFiles.has(baseName) || baseName.startsWith('._') || baseName.endsWith('~')
          || this.isMoodleStub(filePath)) {
        this.stats.skipped++;
        continue;
      }

      const match = this.countAssigned(driveName, filePath);
      const bestCodes = match.codes;

      if (dryRun) {
        if (bestCodes[0] === 'unclassified' || this.verbose) this.printAssigned('·', filePath, match);
        continue;
      }

      uploadQueue.push({ entry, fullPath, filePath, bestCodes, ext, relativePath });
    }

    if (uploadQueue.length > 0) {
      const tasks = uploadQueue.map(({ entry, fullPath, filePath, bestCodes, ext, relativePath: relPath }) => () =>
        this._uploadLocalFile(entry, fullPath, filePath, bestCodes, ext, driveName, contributor, relPath)
      );
      await this.runBatch(tasks, this.config.concurrency);
    }
  }

  async _uploadLocalFile(entry, fullPath, filePath, bestCodes, ext, driveName, contributor, relativePath) {
    const ds = this.driveStats[driveName];
    try {
      const fileContent = await fs.readFile(fullPath);
      const localFileId = crypto.createHash('md5').update(fileContent).digest('hex');

      const existsResult = this.checkFileExists(localFileId);
      if (existsResult.inFirebase && existsResult.inR2) {
        this.stats.skipped++;
        if (ds) ds.skipped++;
        if (this.verbose) console.log(`  ${this.dim('· skip')} ${entry.name}`);
        return;
      } else if (existsResult.inFirebase || existsResult.inR2) {
        if (this.verbose) console.log(`  ${this.yellow('⟳')} ${entry.name} ${this.dim('(partial, re-uploading)')}`);
        await this.cleanupPartialUpload(null, existsResult);
      }

      let uploadPath = fullPath;
      const fileStats = await fs.stat(fullPath);
      if (fileStats.size >= this.config.compressionThreshold) {
        uploadPath = await this.compressFile(fullPath) || fullPath;
      }

      const mimeType = this.getMimeTypeFromExtension(ext);
      const primaryCode = bestCodes[0];
      const r2Key = this.buildR2Path(primaryCode, driveName, relativePath, path.basename(uploadPath));
      const publicUrl = await this.uploadToR2(uploadPath, r2Key);

      await this.createFirebaseEntry({
        name: entry.name,
        path: filePath,
        storagePath: r2Key,
        firebaseUrl: publicUrl,
        courseCode: primaryCode,
        courseCodes: bestCodes,
        driveName,
        contributor,
        mimeType,
        size: fileStats.size,
        localFileId
      });

      if (uploadPath !== fullPath) await fs.unlink(uploadPath).catch(() => {});

      this.stats.uploaded++;
      if (ds) ds.uploaded++;
      if (this.verbose) console.log(`  ${this.green('✓')} ${entry.name} → ${bestCodes[0]}`);
    } catch (error) {
      const errDetail = this._formatError(error);
      if (this._isRetryable(error) && !entry._retried) {
        entry._retried = true;
        const delay = 2000 + Math.random() * 3000;
        if (this.verbose) console.log(`  ${this.yellow('⟳')} ${entry.name}: ${errDetail}, retrying...`);
        await new Promise(r => setTimeout(r, delay));
        return this._uploadLocalFile(entry, fullPath, filePath, bestCodes, ext, driveName, contributor, relativePath);
      }
      if (ds) ds.errors++;
      console.error(`  ${this.red('✗')} ${entry.name}: ${errDetail}`);
      this.stats.errors.push({ file: entry.name, error: errDetail });
    }
  }

  _formatError(error) {
    // Dig through nested error structures to find the real message
    const parts = [];
    if (error.name && error.name !== 'Error') parts.push(error.name);
    if (error.code) parts.push(`code=${error.code}`);
    if (error.status) parts.push(`status=${error.status}`);
    if (error.$metadata?.httpStatusCode) parts.push(`http=${error.$metadata.httpStatusCode}`);
    if (error.message && error.message !== 'UnknownError') parts.push(error.message);
    if (error.cause) parts.push(`cause: ${error.cause.message || error.cause}`);
    if (parts.length === 0) {
      // Last resort — serialize the whole thing
      try { return JSON.stringify(error).substring(0, 200); } catch { return String(error); }
    }
    return parts.join(' · ');
  }

  getMimeTypeFromExtension(ext) {
    const map = {
      '.pdf': 'application/pdf',
      '.doc': 'application/msword',
      '.docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      '.xls': 'application/vnd.ms-excel',
      '.xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      '.ppt': 'application/vnd.ms-powerpoint',
      '.pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      '.txt': 'text/plain',
      '.csv': 'text/csv',
      '.jpg': 'image/jpeg',
      '.jpeg': 'image/jpeg',
      '.png': 'image/png',
      '.gif': 'image/gif',
      '.svg': 'image/svg+xml',
      '.mp4': 'video/mp4',
      '.mkv': 'video/x-matroska',
      '.mov': 'video/quicktime',
      '.avi': 'video/x-msvideo',
      '.mp3': 'audio/mpeg',
      '.zip': 'application/zip',
      '.rar': 'application/vnd.rar',
      '.7z': 'application/x-7z-compressed',
      '.html': 'text/html',
      '.md': 'text/markdown',
    };
    return map[ext.toLowerCase()] || 'application/octet-stream';
  }

  buildR2Path(courseCode, driveName, relativePath, fileName) {
    const sanitizedCode = this.sanitizePath(courseCode);
    const sanitizedDrive = this.sanitizePath(driveName);
    const sanitizedPath = relativePath ? this.sanitizePath(relativePath.replace(/\//g, '_')) : '';
    const sanitizedFile = this.sanitizePath(fileName);

    const parts = [this.config.basePath, sanitizedCode, sanitizedDrive];
    if (sanitizedPath) parts.push(sanitizedPath);
    parts.push(sanitizedFile);

    return parts.join('/');
  }

  async downloadFile(fileId, fileName, mimeType) {
    await fs.mkdir(this.config.downloadsDir, { recursive: true });
    const safeName = path.basename(fileName).replace(/[^a-zA-Z0-9._-]/g, '_');
    const localPath = path.join(this.config.downloadsDir, `${Date.now()}_${safeName}`);

    if (mimeType.includes('google-apps')) {
      const exportMime = this.getExportMimeType(mimeType);

      // Skip unsupported Google Apps types (shortcuts, forms, sites, etc.)
      if (!exportMime) {
        throw new Error(`Unsupported Google Apps type: ${mimeType} (skipping)`);
      }

      const ext = this.getExportExtension(exportMime);
      const exportPath = localPath.replace(/\.[^.]+$/, '') + ext;

      const response = await this.drive.files.export(
        { fileId, mimeType: exportMime },
        { responseType: 'stream' }
      );

      await this.streamToFile(response.data, exportPath);
      return exportPath;
    }

    const response = await this.drive.files.get(
      { fileId, alt: 'media' },
      { responseType: 'stream' }
    );

    await this.streamToFile(response.data, localPath);
    return localPath;
  }

  getExportMimeType(googleMime) {
    const map = {
      'application/vnd.google-apps.document': 'application/pdf',
      'application/vnd.google-apps.spreadsheet': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'application/vnd.google-apps.presentation': 'application/pdf',
      'application/vnd.google-apps.drawing': 'image/png'
    };
    return map[googleMime] || null; // Return null for unsupported types
  }

  getExportExtension(mimeType) {
    const map = {
      'application/pdf': '.pdf',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet': '.xlsx',
      'image/png': '.png'
    };
    return map[mimeType] || '.pdf';
  }

  streamToFile(stream, filePath) {
    return new Promise((resolve, reject) => {
      const writeStream = fsSync.createWriteStream(filePath);
      stream.pipe(writeStream);
      writeStream.on('finish', resolve);
      writeStream.on('error', reject);
      stream.on('error', reject);
    });
  }

  async compressFile(filePath) {
    const ext = path.extname(filePath).toLowerCase();

    if (ext === '.pdf') {
      return this.compressPdf(filePath);
    }

    if (['.mp4', '.mkv', '.mov', '.avi'].includes(ext)) {
      return this.compressVideo(filePath);
    }

    return null;
  }

  async compressPdf(filePath) {
    const outputPath = filePath.replace('.pdf', '_compressed.pdf');
    try {
      await execFileAsync('qpdf', ['--optimize-images', '--compress-streams=y', filePath, outputPath]);
      const original = (await fs.stat(filePath)).size;
      const compressed = (await fs.stat(outputPath)).size;
      console.log(`    🗜️  PDF: ${this.formatBytes(original)} → ${this.formatBytes(compressed)}`);
      return outputPath;
    } catch {
      return null;
    }
  }

  async compressVideo(filePath) {
    const outputPath = filePath.replace(/\.[^.]+$/, '_compressed.mp4');
    try {
      await execFileAsync('ffmpeg', ['-i', filePath, '-c:v', 'libx264', '-preset', 'medium', '-crf', '28', '-c:a', 'aac', '-b:a', '128k', '-y', outputPath], {
        maxBuffer: 100 * 1024 * 1024
      });
      const original = (await fs.stat(filePath)).size;
      const compressed = (await fs.stat(outputPath)).size;
      console.log(`    🗜️  Video: ${this.formatBytes(original)} → ${this.formatBytes(compressed)}`);
      return outputPath;
    } catch {
      return null;
    }
  }

  async uploadToR2(localPath, r2Key) {
    // Streamed: six concurrent uploads of large videos would otherwise sit in memory.
    const { size } = await fs.stat(localPath);
    await this.s3.send(new PutObjectCommand({
      Bucket: this.config.r2.bucketName,
      Key: r2Key,
      Body: fsSync.createReadStream(localPath),
      ContentLength: size,
      ACL: 'public-read'
    }));
    this.r2Keys?.add(r2Key);

    const base = this.config.r2.customDomain || this.config.r2.publicUrl;
    return `${base}/${r2Key}`;
  }

  async createFirebaseEntry(data) {
    // One doc per source file. The id used to hash course + drive + path, so
    // two Drive files with the same name in one folder shared a doc and
    // replaced each other every sync (58 files, ~9 R2 copies each, by 2026-11-30).
    const fileId = data.driveFileId || data.localFileId;
    const courseName = this.matcher.titles.get(data.courseCode.toUpperCase()) || data.courseCode;

    const entry = {
      name: data.name,
      path: data.path,
      storagePath: data.storagePath,
      url: data.firebaseUrl,
      course_codes: data.courseCodes || [data.courseCode],
      courseName: courseName,
      driveName: data.driveName,
      contributor: data.contributor,
      mimeType: data.mimeType,
      size: data.size,
      ...classifyResource(data.name, data.path),
      uploadedAt: admin.firestore.FieldValue.serverTimestamp()
    };

    if (data.driveFileId) {
      entry.driveFileId = data.driveFileId;
      entry.folderMetadata = { drive_link: `https://drive.google.com/file/d/${data.driveFileId}/view` };
    } else if (data.localFileId) {
      entry.localFileId = data.localFileId;
      entry.folderMetadata = { source: 'local' };
    }

    await this.db.collection('acad_drives_files').doc(fileId).set(stamped(entry), { merge: true });
    const key = data.driveFileId || data.localFileId;
    if (this.existing && key) this.existing.set(key, [{ id: fileId, data: entry }]);
  }

  // Existence used to cost a Firestore query and an R2 HEAD per file, so a
  // weekly sync of ~50k unchanged files made ~100k round trips. One scan of
  // each store up front makes every check a map lookup.
  async loadExisting(dryRun) {
    if (this.existing) return;
    const snapshot = await this.fileRecords({ save: !dryRun });
    this.matcher.learn(snapshot.docs.map(d => d.data()));
    this.existing = new Map();
    for (const doc of snapshot.docs) {
      const d = doc.data();
      for (const key of [d.driveFileId, d.localFileId]) {
        if (!key) continue;
        if (!this.existing.has(key)) this.existing.set(key, []);
        this.existing.get(key).push({ id: doc.id, data: d });
      }
    }
    this.r2Keys = new Set();
    let ContinuationToken;
    do {
      const res = await this.s3.send(new ListObjectsV2Command({
        Bucket: this.config.r2.bucketName, ContinuationToken,
      }));
      for (const o of res.Contents || []) this.r2Keys.add(o.Key);
      ContinuationToken = res.IsTruncated ? res.NextContinuationToken : undefined;
    } while (ContinuationToken);
    console.log(this.dim(`Known: ${snapshot.size} file docs, ${this.r2Keys.size} R2 objects`));
  }

  // { inFirebase, inR2, firebaseDocs, r2Key } for a driveFileId or localFileId.
  checkFileExists(id) {
    const firebaseDocs = this.existing.get(id) || [];
    const r2Key = firebaseDocs[0]?.data.storagePath || null;
    // A duplicate's R2 copy is deleted on purpose; its record stays so the sync doesn't upload it again.
    const tombstone = firebaseDocs.some(d => d.data.duplicateOf);
    return { inFirebase: firebaseDocs.length > 0, inR2: tombstone || (!!r2Key && this.r2Keys.has(r2Key)), firebaseDocs, r2Key };
  }

  async cleanupPartialUpload(driveFileId, existsResult) {
    // Remove partial entries from Firebase and/or R2
    const { inFirebase, inR2, firebaseDocs, r2Key } = existsResult;

    if (inFirebase) {
      for (const doc of firebaseDocs) {
        await this.db.collection('acad_drives_files').doc(doc.id).delete();
        this.records.forget(doc.id);
        console.log(`    🗑️  Deleted Firebase entry: ${doc.id}`);
      }
    }

    if (inR2 && r2Key) {
      await this.s3.send(new DeleteObjectCommand({
        Bucket: this.config.r2.bucketName,
        Key: r2Key
      }));
      console.log(`    🗑️  Deleted R2 object: ${r2Key}`);
    }
  }

  async confirm(message) {
    const rl = readline.createInterface({ input: process.stdin, output: process.stdout });
    const answer = await new Promise(resolve => rl.question(`⚠️  ${message} Type YES to confirm: `, resolve));
    rl.close();
    return answer === 'YES';
  }

  formatBytes(bytes) {
    if (bytes === 0) return '0 B';
    const k = 1024;
    const sizes = ['B', 'KB', 'MB', 'GB', 'TB'];
    const i = Math.floor(Math.log(bytes) / Math.log(k));
    return parseFloat((bytes / Math.pow(k, i)).toFixed(2)) + ' ' + sizes[i];
  }

  countDryRun(driveName, isNew) {
    const key = isNew ? 'uploaded' : 'skipped';
    this.stats[key]++;
    if (this.driveStats[driveName]) this.driveStats[driveName][key]++;
  }

  printStats() {
    console.log(`\n${this.bold('📊 Summary')}`);
    console.log(this.dim('═'.repeat(50)));

    const pad = (label, val) => `  ${label.padEnd(14)} ${val}`;
    console.log(pad('Processed', this.stats.processed));
    console.log(pad(this.dryRun ? 'Would upload' : 'Uploaded', this.stats.uploaded > 0 ? this.green(this.stats.uploaded) : '0'));
    console.log(pad('Skipped', this.stats.skipped > 0 ? this.dim(this.stats.skipped) : '0'));
    console.log(pad('Errors', this.stats.errors.length > 0 ? this.red(this.stats.errors.length) : '0'));

    // Per-drive breakdown for drives with activity
    const activeDrives = Object.entries(this.driveStats).filter(([, s]) => s.processed > 0);
    if (activeDrives.length > 0) {
      console.log(`\n${this.bold('Per-drive breakdown')}`);
      console.log(this.dim('─'.repeat(50)));

      // Sort: errors first, then by file count descending
      activeDrives.sort((a, b) => (b[1].errors - a[1].errors) || (b[1].processed - a[1].processed));

      for (const [name, s] of activeDrives) {
        const parts = [`${s.processed} files`];
        if (s.uploaded > 0) parts.push(this.green(`${s.uploaded}↑`));
        if (s.skipped > 0) parts.push(this.dim(`${s.skipped}⏭`));
        if (s.errors > 0) parts.push(this.red(`${s.errors}✗`));
        if (s.unclassified > 0) parts.push(this.yellow(`${s.unclassified}?`));
        const elapsed = ((Date.now() - s.startTime) / 1000).toFixed(1);
        console.log(`  ${name.substring(0, 40).padEnd(42)} ${parts.join(' · ')} ${this.dim(`${elapsed}s`)}`);
      }
    }

    if (this.stats.errors.length > 0) {
      console.log(`\n${this.bold(this.red('Errors'))}`);
      console.log(this.dim('─'.repeat(50)));
      this.stats.errors.slice(0, 15).forEach(e =>
        console.log(`  ${this.red('✗')} ${(e.file || e.drive)}: ${this.dim(e.error)}`)
      );
      if (this.stats.errors.length > 15) {
        console.log(this.dim(`  ... and ${this.stats.errors.length - 15} more`));
      }
    }

    console.log('');
  }

  // Re-runs matching over every stored file (the matcher learns from all of
  // them first) and prints every change. A file the rules can no longer place
  // keeps its course and is listed, so nothing drops out of a course page
  // unseen. R2 objects stay where they are: the app builds URLs from
  // storagePath, so the key need not name the course.
  // scope { driveName, prefix } limits the changes to one folder (pin uses it).
  async rescore(dryRun, scope = null) {
    await this.initializeFirebase();
    const snapshot = await this.fileRecords();
    const docs = snapshot.docs.map(doc => ({ doc, d: doc.data() }));
    this.matcher.learn(docs.map(x => x.d));
    const inScope = d => !scope || (d.driveName === scope.driveName && `${d.path}/`.startsWith(`${scope.prefix}/`));

    const changes = [];
    const kept = [];
    for (const { doc, d } of docs) {
      if (!inScope(d)) continue;
      const stored = (d.course_codes || []).filter(c => c !== 'unclassified');
      const r = this.assign(d.driveName || '', d.path || d.name || '');
      if (r.codes[0] === 'unclassified') {
        if (stored.length) kept.push({ d, stored });
        continue;
      }
      if (stored.some(c => this.matcher.same(c, r.codes[0]))) continue;
      changes.push({ doc, d, stored, r });
    }

    const line = d => this.dim(`${d.driveName}/${d.path || d.name}`);
    console.log(`\n🔄 ${changes.length} of ${docs.length} files change course`);
    for (const { d, stored, r } of changes) {
      console.log(`  ${(stored[0] || 'unclassified').padEnd(12)} → ${r.codes[0].padEnd(12)} ${this.dim(`${r.tier}: ${r.via}`)}  ${line(d)}`);
    }
    if (kept.length) {
      console.log(`\n⚠️  ${kept.length} files no longer match anything and keep their course (pin the folder to fix):`);
      for (const { d, stored } of kept) console.log(`  ${stored[0].padEnd(12)} ${line(d)}`);
    }
    if (!scope) {
      // Phrases that name another course in folders whose code is known.
      const show = x => console.log(`  ${x.source.padEnd(8)} "${x.key}" → ${x.codes.slice(0, 3).join(', ')}: right in ${x.ok} folders, wrong in ${x.bad} (there: ${x.instead.join(', ')})`);
      const bad = [...this.matcher.dropped].sort((a, b) => b.bad - a.bad);
      const curated = bad.filter(x => x.kept);
      if (curated.length) {
        console.log(`\n🔧 ${curated.length} aliases/nicknames the drives contradict. Still used: fix them in course_aliases or`);
        console.log('   nicknames.json, or add the pair to duplicate_courses if both codes are one course.');
        curated.forEach(show);
      }
      if (bad.length > curated.length) {
        console.log(`\n🚫 ${bad.length - curated.length} titles, initials and learned names ignored, for the same reason:`);
        bad.filter(x => !x.kept).forEach(show);
      }
    }
    if (dryRun) {
      if (changes.length) console.log('\nRe-run with --apply to write.');
      return;
    }

    let batch = this.db.batch();
    let n = 0;
    for (const { doc, stored, r } of changes) {
      batch.update(doc.ref, stamped({
        course_codes: r.codes,
        courseName: this.matcher.titles.get(r.codes[0]) || r.codes[0],
        previousCourseCode: stored[0] || 'unclassified',
        rescoredAt: admin.firestore.FieldValue.serverTimestamp(),
      }));
      if (++n % 450 === 0) { await batch.commit(); batch = this.db.batch(); }
    }
    await batch.commit();
    console.log(`✓ Moved ${n} files`);
  }

  // Pins a folder of one drive to a course for good: the crawl and every
  // rescore put everything under it there, whatever its names say. "none"
  // removes the pin. Shows (and with --apply moves) the files it affects.
  async pin(driveName, prefix, code, dryRun) {
    prefix = prefix.replace(/^\/+|\/+$/g, '');
    const target = code.trim().toUpperCase();
    if (!prefix) throw new Error('Give a folder path inside the drive; a whole drive takes courseCode on its source.');
    if (target !== 'NONE' && !this.matcher.titles.has(target)) throw new Error(`${code} is not in courses_master`);
    const snap = await this.db.collection('acad_drives_sources').where('name', '==', driveName).get();
    if (snap.empty) throw new Error(`No drive named "${driveName}" in acad_drives_sources`);

    const pins = { ...(snap.docs[0].data().pins || {}) };
    if (target === 'NONE') delete pins[prefix];
    else pins[prefix] = target;
    this.credits[driveName] = { ...this.credits[driveName], pins }; // absent if the drive is disabled
    console.log(`\n📌 ${driveName} / ${prefix} → ${target === 'NONE' ? 'unpinned' : target}`);
    if (!dryRun) await snap.docs[0].ref.update({ pins });
    await this.rescore(dryRun, { driveName, prefix });
  }

  // The accuracy check for any change to match.js, read-only. See crossValidate.
  async evalMatcher() {
    const snapshot = await this.fileRecords();
    const res = crossValidate(snapshot.docs.map(d => d.data()), () => this.newMatcher());
    const n = res.right + res.wrong + res.unclassified;
    const pct = k => `${res[k]} (${(100 * res[k] / n).toFixed(1)}%)`;
    console.log(`\n${n} files name their code. With every code hidden, and phrases learned only from the other half of the drives:`);
    console.log(`  right ${pct('right')} · wrong ${pct('wrong')} · unclassified ${pct('unclassified')}`);
    console.log('\nBy rule, most mistakes first:');
    for (const [rule, r] of [...res.rules].sort((a, b) => b[1].wrong - a[1].wrong)) {
      console.log(`  ${rule.padEnd(22)} ${(100 * r.right / (r.right + r.wrong)).toFixed(1).padStart(5)}% right of ${r.right + r.wrong}, ${r.wrong} wrong`);
    }
    console.log('\nMost common mistakes (fix in nicknames.json or renumbered.json):');
    for (const [what, k] of [...res.mistakes].sort((a, b) => b[1] - a[1]).slice(0, 20)) console.log(`  ${String(k).padStart(4)}  ${what}`);
  }

  // Lists files whose course looks doubtful, from the records alone. Read-only. See review.js.
  async reviewCourses(file) {
    const snapshot = await this.fileRecords();
    const files = snapshot.docs.map(d => ({ id: d.id, ...d.data() }));
    this.matcher.learn(files);
    const rows = review(files, this.matcher, f => this.assign(f.driveName || '', f.path || f.name || ''));
    const out = reviewer(file);
    for (const r of rows) out([r.why, r.now, r.says, r.via, r.drive, r.path, r.id]);
    const n = why => rows.filter(r => r.why === why).length;
    console.log(`\n${rows.length} to review: ${n('copy')} where the same file is filed under another course, ${n('guess')} guessed from a file name`);
    if (rows.length) console.log(file);
  }

  _loadDriveLinkMap() {
    const linkMap = {};
    for (const [name, entry] of Object.entries(this.credits)) {
      const link = entry.properties?.drive_link;
      if (link && link !== 'NA') linkMap[name] = link;
    }
    return linkMap;
  }

  // The app reads only R2: the course list from INDEX_KEY and each course's
  // files from its shard, so opening a course costs no Firestore reads.
  // A shard is rewritten only when its content changed (md5 vs R2 ETag).
  static INDEX_KEY = 'tabulr_meta/acad-drives-index.json';
  // Addresses of files taken down for holding students' marks or ids, and of
  // their text. Both Workers (acad-drives, tabulr-mcp) refuse them.
  static BLOCKED_KEY = 'tabulr_private/blocked.json';
  static PUBLISHED_KEY = 'tabulr_private/published.json';
  static PUBLISHED_TEXT_KEY = 'tabulr_private/published-text.json';
  static TEXT_PREFIX = 'tabulr_meta/acad-drives/text/';
  // NFC, as the Worker hashes it: R2 opens one file under several spellings.
  static pathHash(p) { return crypto.createHash('sha256').update(p.normalize('NFC')).digest('hex').slice(0, 16); }
  static SHARD_PREFIX = 'tabulr_meta/acad-drives/files/';

  // Must match AcadDrivesService.shardUrl in the app.
  static shardKey(code) {
    return `${AcadDriveMaster.SHARD_PREFIX}${code.replace(/\s+/g, '_').replace(/\//g, '-')}.json`;
  }

  // The fields the app shows. url and the Drive link are derived from
  // storagePath and driveFileId on the client, contributor from the drive.
  // An admin's corrections from the app (`acad_drives_overrides/<file id>`),
  // laid over what the crawler worked out. Kept apart from the file docs so
  // `reclassify` and `rescore` can't undo them. Null clears a field.
  static applyOverride(d, override) {
    if (!override) return d;
    const out = { ...d };
    for (const k of ['resource_type', 'exam', 'acad_year', 'semester', 'course_codes', 'tags']) {
      if (k in override) out[k] = override[k];
    }
    // `year` is only a fallback for when the term isn't known.
    if ('acad_year' in override) out.year = null;
    return out;
  }

  static shardFile(id, d) {
    const f = { id, name: d.name, path: d.path, storagePath: d.storagePath, size: d.size, mimeType: d.mimeType, driveName: d.driveName || 'Unknown' };
    const ts = d.uploadedAt?.toDate?.();
    if (ts) f.uploadedAt = ts.toISOString();
    for (const k of ['driveFileId', 'resource_type', 'exam', 'acad_year', 'semester', 'year']) if (d[k] != null) f[k] = d[k];
    if ((d.course_codes || []).length > 1) f.course_codes = d.course_codes;
    if (d.tags?.length) f.tags = d.tags;
    return f;
  }

  // [count, earliest year, latest year] of a course's past papers, years left
  // off when none is dated; null when it has none. Lets the course list say
  // how recent its papers are without opening the shard.
  static pyqSummary(files) {
    const pyqs = files.filter(f => f.resource_type === 'pyq');
    if (!pyqs.length) return null;
    // No paper is from after the build: a later "year" is a timestamp in a scan's name.
    const maxYear = new Date().getFullYear();
    // A term's exams fall in its start year (Sem 1) or the next (Sem 2).
    const examYear = f => f.acad_year ? Number(f.acad_year) + (f.semester === 2 || f.semester === 'summer' ? 1 : 0) : Number(f.year);
    const years = pyqs.map(examYear).filter(y => Number.isInteger(y) && y >= 1990 && y <= maxYear);
    return years.length ? [pyqs.length, Math.min(...years), Math.max(...years)] : [pyqs.length];
  }

  // Codes whose shards hold exactly the same files are one course as far as a
  // student can tell (CS F211 / IS F211, an old C code and its F code), so the
  // index lists them once: the main code, with the rest as `aliases`. Their
  // shards stay, so links to any code still work. Grouping by identical files,
  // not by the duplicate map, can't merge two different courses.
  // Main code: a current (F) code the course list knows, else the first by name.
  static groupSameCourses(shards, known = new Set()) {
    const bySet = new Map();
    for (const s of shards) {
      if (s.code === 'unclassified' || s.code === 'Uncategorized') continue;
      const key = s.files.map(f => f.id).sort().join(',');
      if (!bySet.has(key)) bySet.set(key, []);
      bySet.get(key).push(s.code);
    }
    const rank = c => [/ F\d{3}$/.test(c) && known.has(c) ? 0 : / F\d{3}$/.test(c) ? 1 : 2, c];
    const aliases = new Map(); // main code -> other codes
    const hidden = new Set();
    for (const codes of bySet.values()) {
      if (codes.length < 2) continue;
      codes.sort((a, b) => { const [ra, ca] = rank(a), [rb, cb] = rank(b); return ra - rb || ca.localeCompare(cb); });
      aliases.set(codes[0], codes.slice(1));
      for (const c of codes.slice(1)) hidden.add(c);
    }
    return { aliases, hidden };
  }

  async buildIndex(dryRun = false) {
    console.log('\n📇 Building Acad Drives index and course shards...');
    await this.initializeFirebase();
    await this.initializeR2();

    const driveLinkMap = this._loadDriveLinkMap();
    const [snapshot, fixes] = await Promise.all([
      // Asked for now, however recently it was loaded: a file hidden during a
      // sync must not be published by it.
      this.fileRecords({ save: !dryRun }),
      this.db.collection('acad_drives_overrides').get(),
    ]);
    const overrides = new Map(fixes.docs.map(d => [d.id, d.data()]));
    console.log(`Reading ${snapshot.size} files, ${overrides.size} with admin corrections...`);

    const shards = new Map();
    const takenDown = new Set(), shown = new Set(), hiddenIds = new Set();
    const publishedText = new Set();
    const copyOf = new Map(snapshot.docs.map(d => [d.id, d.data().duplicateOf]));
    // A copy of a hidden file holds the same marks.
    const isHidden = (id) => {
      const seen = new Set();
      for (; id && !seen.has(id); id = copyOf.get(id)) {
        if (copyOf.get(id) === 'private') return true;
        seen.add(id);
      }
      return false;
    };
    let hiddenCopies = 0;
    for (const doc of snapshot.docs) {
      const d = AcadDriveMaster.applyOverride(doc.data(), overrides.get(doc.id));
      // Another record holds the same content for these courses (set by the duplicate marking pass).
      if (isHidden(doc.id)) {
        hiddenIds.add(doc.id);
        takenDown.add(d.storagePath);
        if (d.duplicateOf !== 'private') hiddenCopies++;
      }
      if (d.duplicateOf) continue;
      shown.add(d.storagePath);
      publishedText.add(AcadDriveMaster.pathHash(`${AcadDriveMaster.TEXT_PREFIX}${doc.id}.txt`));
      const codes = d.course_codes?.length ? this.matcher.expand(d.course_codes) : ['Uncategorized'];
      const file = AcadDriveMaster.shardFile(doc.id, d);
      for (const code of codes) {
        if (!shards.has(code)) shards.set(code, { code, drives: {}, files: [] });
        const shard = shards.get(code);
        shard.files.push(file);
        if (!shard.drives[file.driveName]) {
          const drive = {};
          if (driveLinkMap[file.driveName]) drive.link = driveLinkMap[file.driveName];
          if (d.contributor) drive.contributor = d.contributor;
          shard.drives[file.driveName] = drive;
        }
      }
    }
    console.log(`Found ${shards.size} course codes`);

    const list = async (Prefix) => {
      const found = [];
      let ContinuationToken;
      do {
        const res = await this.s3.send(new ListObjectsV2Command({
          Bucket: this.config.r2.bucketName, Prefix, ContinuationToken,
        }));
        found.push(...res.Contents || []);
        ContinuationToken = res.IsTruncated ? res.NextContinuationToken : undefined;
      } while (ContinuationToken);
      return found;
    };
    const etags = new Map((await list(AcadDriveMaster.SHARD_PREFIX)).map(o => [o.Key, (o.ETag || '').replace(/"/g, '')]));
    const textKey = id => `${AcadDriveMaster.TEXT_PREFIX}${id}.txt`;
    const hiddenTexts = new Set([...hiddenIds].map(textKey));
    const textsToDelete = (await list(AcadDriveMaster.TEXT_PREFIX)).map(o => o.Key).filter(k => hiddenTexts.has(k));

    const puts = [];
    for (const shard of shards.values()) {
      const key = AcadDriveMaster.shardKey(shard.code);
      const body = JSON.stringify(shard);
      const md5 = crypto.createHash('md5').update(body).digest('hex');
      if (etags.get(key) !== md5) puts.push({ key, body, shard, isNew: !etags.has(key) });
      etags.delete(key);
    }
    const stale = [...etags.keys()];

    for (const { key, shard, isNew } of puts) {
      console.log(`  ${isNew ? this.green('+') : this.yellow('~')} ${shard.code}: ${shard.files.length} files ${this.dim(key)}`);
    }
    for (const key of stale) console.log(`  ${this.red('-')} ${key}`);
    console.log(`${puts.length} shards to write, ${shards.size - puts.length} unchanged, ${stale.length} to delete`);

    const { aliases, hidden } = AcadDriveMaster.groupSameCourses(shards.values(), new Set(this.matcher.titles.keys()));
    console.log(`${hidden.size} codes listed under another code with the same files`);
    const courses = [...shards.values()].filter(s => !hidden.has(s.code)).map(s => {
      const c = { code: s.code, fileCount: s.files.length, driveCount: Object.keys(s.drives).length };
      if (aliases.has(s.code)) c.aliases = aliases.get(s.code);
      const pyq = AcadDriveMaster.pyqSummary(s.files);
      if (pyq) c.pyq = pyq;
      return c;
    });
    // Hashes, so the list itself gives no file away.
    const hashes = paths => new Set([...paths].filter(Boolean).map(AcadDriveMaster.pathHash));
    const shownHashes = hashes(shown);
    const files = [...hashes(takenDown)].filter(h => !shownHashes.has(h));
    const blocked = JSON.stringify([...files, ...hashes(hiddenTexts)].sort());
    // Only current course files and search indexes are student downloads.
    // A removed object may still exist in storage until the next cleanup.
    const published = new Set(shownHashes);
    for (const code of shards.keys()) {
      const key = AcadDriveMaster.shardKey(code);
      published.add(AcadDriveMaster.pathHash(key));
      published.add(AcadDriveMaster.pathHash(key.replace('/files/', '/words/')));
    }
    console.log(`${published.size} published objects, ${publishedText.size} published text entries`);
    console.log(`${files.length} private files the Workers must refuse; ${hiddenCopies} records are copies of one`);
    console.log(`${textsToDelete.length} texts of private files to delete`);
    const index = JSON.stringify({ updatedAt: new Date().toISOString(), courses });
    console.log(`Index: ${courses.length} courses, ${(index.length / 1024).toFixed(1)} KB`);
    if (dryRun) return;

    const put = (Key, Body, maxAge) => this.s3.send(new PutObjectCommand({
      Bucket: this.config.r2.bucketName, Key, Body,
      ContentType: 'application/json', CacheControl: `public, max-age=${maxAge}`,
    }));
    const results = await this.runBatch(puts.map(p => () => put(p.key, p.body, 3600)), 16);
    const failed = results.filter(r => r?.error);
    if (failed.length) throw new Error(`${failed.length} shard uploads failed: ${failed[0].error.message}`);
    await put(AcadDriveMaster.BLOCKED_KEY, blocked, 600);
    await put(AcadDriveMaster.PUBLISHED_KEY, JSON.stringify([...published].sort()), 600);
    await put(AcadDriveMaster.PUBLISHED_TEXT_KEY, JSON.stringify([...publishedText].sort()), 600);
    const unwanted = [...stale, ...textsToDelete];
    for (let i = 0; i < unwanted.length; i += 1000) {
      const res = await this.s3.send(new DeleteObjectsCommand({
        Bucket: this.config.r2.bucketName,
        Delete: { Objects: unwanted.slice(i, i + 1000).map(Key => ({ Key })) },
      }));
      if (res.Errors?.length) throw new Error(`${res.Errors.length} deletes failed: ${res.Errors[0].Key}`);
    }
    // Index last, so it never lists a course whose shard isn't there yet.
    await put(AcadDriveMaster.INDEX_KEY, index, 600);
    console.log(`✓ Wrote ${puts.length} shards, deleted ${stale.length} shards and ${textsToDelete.length} texts, uploaded the index`);
  }

  async reclassify(dryRun) {
    await this.initializeFirebase();
    const snapshot = await this.fileRecords();
    console.log(`\n🏷️  ${dryRun ? '[DRY RUN] ' : ''}Reclassifying ${snapshot.size} files`);
    const counts = {};
    const changes = [];
    for (const doc of snapshot.docs) {
      const d = doc.data();
      const next = classifyResource(d.name || '', d.path || d.name || '');
      // What enrich.js read off the page beats what the path suggests.
      if (d.content_meta) for (const k of ['resource_type', 'exam', 'acad_year', 'semester']) if (d[k] != null) next[k] = d[k];
      counts[next.resource_type] = (counts[next.resource_type] || 0) + 1;
      const same = ['resource_type', 'exam', 'acad_year', 'semester', 'year'].every(k => d[k] === next[k]);
      if (!same) changes.push({ doc, d, next });
    }
    for (const { d, next } of changes) {
      const term = next.acad_year && `${next.acad_year}-${String((next.acad_year + 1) % 100).padStart(2, '0')}${next.semester ? ` S${next.semester}` : ''}`;
      const tag = [next.resource_type, next.exam, term || next.year].filter(Boolean).join(' · ');
      console.log(`  ${(d.resource_type || '—').padEnd(11)} → ${tag.padEnd(26)} ${d.driveName}/${d.path}`);
    }
    console.log(`\n${changes.length} of ${snapshot.size} would change. Totals after: ${JSON.stringify(counts)}`);
    if (dryRun) { console.log('Re-run with --apply to write.'); return; }

    const del = admin.firestore.FieldValue.delete();
    let batch = this.db.batch();
    let n = 0;
    for (const { doc, next } of changes) {
      batch.update(doc.ref, stamped({
        resource_type: next.resource_type,
        exam: next.exam ?? del,
        acad_year: next.acad_year ?? del,
        semester: next.semester ?? del,
        year: next.year ?? del,
      }));
      if (++n % 450 === 0) { await batch.commit(); batch = this.db.batch(); }
    }
    await batch.commit();
    console.log(`✓ Updated ${n} files`);
  }

  async dedup(dryRun = false) {
    console.log(`\n🔍 ${dryRun ? '[DRY RUN] ' : ''}Scanning for duplicate files in R2...`);
    console.log('═'.repeat(50));

    await this.initializeFirebase();
    await this.initializeR2();

    // 1. List all R2 objects with ETags (content hash for single-part uploads)
    const objects = [];
    let token = null;
    do {
      const params = { Bucket: this.config.r2.bucketName, MaxKeys: 1000 };
      if (token) params.ContinuationToken = token;
      const response = await this.s3.send(new ListObjectsV2Command(params));
      if (response.Contents) objects.push(...response.Contents);
      token = response.NextContinuationToken;
    } while (token);

    console.log(`📊 Found ${objects.length} R2 objects`);

    // Skip metadata files
    const fileObjects = objects.filter(o => !o.Key.startsWith('tabulr_meta/'));

    // 2. Group by ETag (content hash)
    const byEtag = {};
    for (const obj of fileObjects) {
      const etag = obj.ETag?.replace(/"/g, '');
      if (!etag) continue;
      if (!byEtag[etag]) byEtag[etag] = [];
      byEtag[etag].push(obj);
    }

    const duplicateGroups = Object.entries(byEtag).filter(([, objs]) => objs.length > 1);
    const totalDuplicateObjects = duplicateGroups.reduce((sum, [, objs]) => sum + objs.length - 1, 0);
    const duplicateBytes = duplicateGroups.reduce((sum, [, objs]) => {
      return sum + objs.slice(1).reduce((s, o) => s + (o.Size || 0), 0);
    }, 0);

    console.log(`\n📋 Found ${duplicateGroups.length} duplicate groups (${totalDuplicateObjects} redundant copies)`);
    console.log(`💾 Potential savings: ${(duplicateBytes / 1024 / 1024).toFixed(1)} MB`);

    if (duplicateGroups.length === 0) {
      console.log('✅ No duplicates found');
      return;
    }

    // Show top 10 biggest duplicate groups
    const sortedGroups = duplicateGroups
      .map(([etag, objs]) => ({ etag, objs, wastedBytes: objs.slice(1).reduce((s, o) => s + (o.Size || 0), 0) }))
      .sort((a, b) => b.wastedBytes - a.wastedBytes);

    console.log('\nTop duplicate groups:');
    for (const group of sortedGroups.slice(0, 10)) {
      console.log(`  ${group.objs[0].Key} (${group.objs.length} copies, ${(group.wastedBytes / 1024 / 1024).toFixed(1)} MB wasted)`);
      for (const obj of group.objs.slice(1)) {
        console.log(`    dup: ${obj.Key}`);
      }
    }

    if (dryRun) {
      console.log(`\n[DRY RUN] Would remove ${totalDuplicateObjects} duplicate R2 objects and update Firebase paths`);
      return;
    }

    const confirmed = await this.confirm(
      `Remove ${totalDuplicateObjects} duplicate objects (${(duplicateBytes / 1024 / 1024).toFixed(1)} MB) and update Firebase paths?`
    );
    if (!confirmed) {
      console.log('❌ Cancelled');
      return;
    }

    // 3. Load all Firebase file docs for path remapping
    const allDocs = await this.fileRecords();
    const docsByStoragePath = {};
    allDocs.docs.forEach(doc => {
      const sp = doc.data().storagePath;
      if (sp) {
        if (!docsByStoragePath[sp]) docsByStoragePath[sp] = [];
        docsByStoragePath[sp].push(doc);
      }
    });

    const base = this.config.r2.customDomain || this.config.r2.publicUrl;
    let r2Deleted = 0;
    let fbUpdated = 0;
    let errors = 0;

    // 4. For each duplicate group: keep first, remap + delete the rest
    for (const group of sortedGroups) {
      const canonical = group.objs[0];
      const canonicalUrl = `${base}/${canonical.Key}`;
      const duplicates = group.objs.slice(1);

      for (const dup of duplicates) {
        // Update any Firebase docs pointing to this duplicate
        const docsToUpdate = docsByStoragePath[dup.Key] || [];
        for (const doc of docsToUpdate) {
          try {
            await doc.ref.update(stamped({
              storagePath: canonical.Key,
              url: canonicalUrl,
            }));
            fbUpdated++;
          } catch (err) {
            console.error(`  ❌ Failed to update Firebase doc ${doc.id}: ${err.message}`);
            errors++;
          }
        }

        // Delete the duplicate R2 object
        try {
          await this.s3.send(new DeleteObjectCommand({
            Bucket: this.config.r2.bucketName,
            Key: dup.Key,
          }));
          r2Deleted++;
        } catch (err) {
          console.error(`  ❌ Failed to delete R2 object ${dup.Key}: ${err.message}`);
          errors++;
        }
      }
    }

    console.log(`\n✅ Dedup complete:`);
    console.log(`   R2 objects deleted: ${r2Deleted}`);
    console.log(`   Firebase docs updated: ${fbUpdated}`);
    console.log(`   Saved: ~${(duplicateBytes / 1024 / 1024).toFixed(1)} MB`);
    if (errors > 0) console.log(`   Errors: ${errors}`);
  }
}

async function main() {
  const master = new AcadDriveMaster();
  await master.initialize();

  const args = process.argv.slice(2);
  const command = args[0];
  // Every command is a dry run unless --apply is passed: this is production data.
  const dryRun = !args.includes('--apply');
  if (dryRun && command) console.log('🔎 Dry run — nothing will be written. Pass --apply to write.');

  switch (command) {
    case 'purge-firebase':
      await master.purgeFirebase(dryRun);
      break;

    case 'purge-r2':
      await master.purgeR2(dryRun);
      break;

    case 'purge-all':
      await master.purgeFirebase(dryRun);
      await master.purgeR2(dryRun);
      break;

    case 'upload':
      await master.uploadFromDrives(dryRun);
      await master.buildIndex(dryRun);
      break;

    case 'full-sync':
      await master.purgeFirebase(dryRun);
      await master.purgeR2(dryRun);
      await master.uploadFromDrives(dryRun);
      await master.buildIndex(dryRun);
      break;

    case 'purge-junk':
      await master.purgeJunk(dryRun);
      if (!dryRun) await master.buildIndex(false);
      break;

    case 'rescore':
      await master.rescore(dryRun);
      if (!dryRun) await master.buildIndex(false);
      break;

    case 'pin': {
      const [drive, folder, code] = args.slice(1).filter(a => !a.startsWith('--'));
      if (!drive || !folder || !code) {
        console.error('Usage: node acad-drive-master.js pin "<drive name>" "<folder path>" <CODE|none> [--apply]');
        process.exit(1);
      }
      await master.pin(drive, folder, code, dryRun);
      if (!dryRun) await master.buildIndex(false);
      break;
    }

    case 'review-courses':
      await master.reviewCourses(path.join(__dirname, `enrich-review-courses-${Date.now()}.csv`));
      break;

    case 'eval-matcher':
      await master.evalMatcher();
      break;

    case 'build-index':
      await master.buildIndex(dryRun);
      break;

    case 'purge-orphans':
      await master.purgeOrphans(dryRun);
      break;

    case 'reclassify':
      await master.reclassify(dryRun);
      if (!dryRun) await master.buildIndex(false);
      break;

    case 'dedup':
      await master.dedup(dryRun);
      if (!dryRun) await master.buildIndex(false);
      break;

    default:
      console.log(`
🎓 Acad Drive Master Script

Commands:
  purge-firebase    Purge all documents from Firebase acad_drives_files collection
  purge-r2          Purge all objects from Cloudflare R2 bucket
  purge-all         Purge both Firebase and R2
  upload            Download from Google Drive and upload to R2/Firebase
  full-sync         Purge everything, then upload fresh
  purge-junk        Delete build artifacts (.pyc, .o, .dll, etc.) from R2 + Firebase
  purge-orphans     Delete R2 files no Firestore doc points at
  rescore           Re-run course matching on every stored file; lists every change
  pin <drive> <folder> <CODE|none>
                    Put everything under a folder in one course, for good
  eval-matcher      Accuracy of the matching rules, and of each rule, on files that name their code (read-only)
  review-courses    List files whose course looks doubtful in a CSV: a copy filed elsewhere, or only a
                    short form in the file's name (read-only)
  build-index       Rebuild the R2 course index and per-course file shards
                    (runs by itself after any other command that writes)
  dedup             Find and remove duplicate files in R2 (by content hash)
  reclassify        Backfill resource_type / exam / acad_year / semester / year from classify.js

Flags:
  --apply           Actually write. Without it every command is a dry run.
  --verbose         Show per-file detail (skips, uploads, match reasoning)
  --full            Read every file record from Firestore (122,000 reads), not just what changed

Examples:
  node acad-drive-master.js upload                 # dry run
  node acad-drive-master.js upload --apply
  node acad-drive-master.js reclassify --apply     # rebuilds the index itself
  node acad-drive-master.js pin "Mech Drive" "HUELS/Mass Comm" "GS F223" --apply

Path Structure:
  R2: tabulr_drives/{course_code}/{drive_name}/{resource_division}/{file}
  Firebase: acad_drives_files collection with course_codes, driveName, contributor fields

Course Matching (match.js; most trusted signal wins):
  1. a pinned folder          2. a course code in the path ("CS F211", "csf211")
  3. a course name: title, alias, nicknames.json, initials, or a name learned
     from folders that carry a code; phrases that mislead there are dropped
  4. a short form ("PE", "VnC") that abbreviates exactly one course among the
     CDCs of a semester folder ("3-2") or the DELs/HUELs under a DELs/HUELs folder
  5. the drive's courseCode, else a code or name in the drive name

Compression:
  - Files >= 500MB are compressed before upload
  - PDFs: qpdf optimization
  - Videos: ffmpeg H.264 encoding
  - DOCX: skipped (causes issues)
      `);
  }
}

// A fatal error must fail the process, or a scheduled sync looks green.
if (require.main === module) main().catch((e) => { console.error(e); process.exit(1); });
module.exports = { AcadDriveMaster };
