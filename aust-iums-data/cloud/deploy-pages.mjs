// Deploy the Pages reader only on infrastructure changes, never on Sheet edits.
import fs from 'node:fs';
import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { resolve } from 'node:path';
process.chdir(fileURLToPath(new URL('.', import.meta.url)));
const base = 'https://amraust-data.pages.dev/';
const read = async (path) => {
  const res = await fetch(base + path);
  if (!res.ok) throw Error('Failed to read ' + path);
  return Buffer.from(await res.arrayBuffer());
};
const manifest = await read('manifest.json');
fs.mkdirSync('../.publish', { recursive: true });
const dir = fs.mkdtempSync(resolve('../.publish', 'reader-'));
fs.writeFileSync(dir + '/manifest.json', manifest);
fs.writeFileSync(dir + '/404.html', 'Schedule not found');
fs.copyFileSync('pages.mjs', dir + '/_worker.js');
for (const [key, entry] of Object.entries(JSON.parse(manifest).files)) {
  if (
    !['bus', 'routine', 'holidays', 'calendar'].includes(key) ||
    !/^[0-9a-f]{64}$/.test(entry.sha256) ||
    entry.path !== key + '/' + entry.sha256 + '.json'
  )
    throw Error('Unexpected manifest');
  const bytes = await read(entry.path);
  if (createHash('sha256').update(bytes).digest('hex') !== entry.sha256)
    throw Error('Corrupt ' + key);
  fs.mkdirSync(dir + '/' + key);
  fs.writeFileSync(dir + '/' + entry.path, bytes);
}
const result = spawnSync(
  process.execPath,
  [
    '../../backend/worker/node_modules/wrangler/bin/wrangler.js',
    'pages',
    'deploy',
    dir,
    '--project-name',
    'amraust-data',
    '--branch',
    'main',
    '--commit-dirty=true',
  ],
  { stdio: 'inherit' },
);
process.exitCode = result.status ?? 1;
