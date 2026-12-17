// Step 3: copy every Storage file (photos etc.) from OLD to NEW.
// Run: node 3-storage.mjs     (safe to re-run: skips files already on NEW with the same size)
import { readFileSync } from 'node:fs';

const env = Object.fromEntries(
  readFileSync(new URL('.env', import.meta.url), 'utf8').split('\n')
    .map((l) => l.match(/^\s*([A-Z_]+)\s*=\s*'?([^'\n]*)'?\s*$/)).filter(Boolean).map((m) => [m[1], m[2]]));
for (const k of ['OLD_REF', 'NEW_REF', 'OLD_SERVICE_KEY', 'NEW_SERVICE_KEY'])
  if (!env[k]) { console.error(`Set ${k} in .env`); process.exit(1); }
if (env.OLD_REF === env.NEW_REF) { console.error('OLD_REF equals NEW_REF'); process.exit(1); }

const side = (ref, key) => ({ base: `https://${ref}.supabase.co/storage/v1`, h: { apikey: key, Authorization: `Bearer ${key}` } });
const OLD = side(env.OLD_REF, env.OLD_SERVICE_KEY);
const NEW = side(env.NEW_REF, env.NEW_SERVICE_KEY);
const enc = (p) => p.split('/').map(encodeURIComponent).join('/');

async function api(s, method, path, body) {
  const r = await fetch(s.base + path, { method, headers: { ...s.h, 'Content-Type': 'application/json' }, body: body && JSON.stringify(body) });
  if (!r.ok) throw new Error(`${method} ${path}: ${r.status} ${await r.text()}`);
  return r.json();
}

// Walk a bucket: folders come back with id === null.
async function* walk(s, bucket, prefix = '') {
  for (let offset = 0; ; offset += 1000) {
    const items = await api(s, 'POST', `/object/list/${bucket}`, { prefix, limit: 1000, offset, sortBy: { column: 'name', order: 'asc' } });
    for (const it of items) {
      const path = prefix ? `${prefix}/${it.name}` : it.name;
      if (it.id === null) yield* walk(s, bucket, path);
      else if (it.name !== '.emptyFolderPlaceholder') yield { path, size: it.metadata?.size ?? -1, type: it.metadata?.mimetype };
    }
    if (items.length < 1000) break;
  }
}

const buckets = await api(OLD, 'GET', '/bucket');
let copied = 0, skipped = 0, failed = 0;
for (const b of buckets) {
  // Buckets are created by 2-restore.sh (extras.sql); make sure anyway.
  await fetch(`${NEW.base}/bucket`, { method: 'POST', headers: { ...NEW.h, 'Content-Type': 'application/json' },
    body: JSON.stringify({ id: b.id, name: b.name, public: b.public, file_size_limit: b.file_size_limit, allowed_mime_types: b.allowed_mime_types }) });
  const have = new Map();
  for await (const f of walk(NEW, b.id)) have.set(f.path, f.size);
  let n = 0;
  for await (const f of walk(OLD, b.id)) {
    n++;
    if (have.get(f.path) === f.size) { skipped++; continue; }
    try {
      const got = await fetch(`${OLD.base}/object/${b.id}/${enc(f.path)}`, { headers: OLD.h });
      if (!got.ok) throw new Error(`download ${got.status}`);
      const bytes = Buffer.from(await got.arrayBuffer());
      const put = await fetch(`${NEW.base}/object/${b.id}/${enc(f.path)}`, {
        method: 'POST',
        headers: { ...NEW.h, 'Content-Type': f.type || got.headers.get('content-type') || 'application/octet-stream', 'x-upsert': 'true', 'cache-control': 'max-age=3600' },
        body: bytes });
      if (!put.ok) throw new Error(`upload ${put.status} ${await put.text()}`);
      copied++;
    } catch (e) { failed++; console.error(`  ✗ ${b.id}/${f.path}: ${e.message}`); }
    if ((copied + skipped) % 50 === 0) process.stdout.write(`  ${b.id}: ${n} files seen\r`);
  }
  console.log(`→ ${b.id}: ${n} files`);
}
console.log(`✓ storage: ${copied} copied, ${skipped} already there, ${failed} failed`);
process.exit(failed ? 1 : 0);
