import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

const manifestPath = resolve('manifest.json');
const manifest = JSON.parse(readFileSync(manifestPath, 'utf8'));

let anyChanged = false;

for (const [key, entry] of Object.entries(manifest.files ?? {})) {
  const filePath = resolve(entry.path);
  const rawBytes = readFileSync(filePath);
  const digest = createHash('sha256').update(rawBytes).digest('hex');

  if (entry.sha256 !== digest) {
    entry.sha256 = digest;
    entry.version = (Number(entry.version) || 0) + 1;
    anyChanged = true;
    console.log(`Updated ${key} (${entry.path}): version=${entry.version}, sha256=${digest}`);
  } else {
    console.log(`Unchanged ${key} (${entry.path}): version=${entry.version}`);
  }
}

if (anyChanged) {
  manifest.updatedAt = new Date().toISOString().replace(/\.\d{3}Z$/, 'Z');
  writeFileSync(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`, 'utf8');
  console.log('Wrote updated manifest.json');
} else {
  console.log('manifest.json already up to date');
}
