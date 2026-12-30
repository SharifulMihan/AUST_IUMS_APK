import test from 'node:test';
import assert from 'node:assert/strict';
import { seed } from './tables.mjs';
import { release, tablesFromApi } from '../cloud/release.mjs';
import reader from '../cloud/pages.mjs';
import publisher from '../cloud/worker.mjs';

const base = {
  files: Object.fromEntries(
    ['routine', 'calendar', 'bus', 'holidays'].map((k) => [k, { version: 1 }]),
  ),
};
const api = () =>
  tablesFromApi(
    Object.values(seed()).map((rows) => ({
      values: rows.map((row) => row.map(String)),
    })),
  );
test('no push for formatting. A retimed trip advances the bus version only', async () => {
  const rows = api();
  const before = await release(base, rows);
  rows.Settings[7][2] = 'New help text';
  assert.equal((await release(before.manifest, rows)).changed, false);
  rows.Trips[1][2] = '06:40';
  const after = await release(before.manifest, rows);
  assert.equal(after.changed, true);
  assert.equal(
    after.manifest.files.bus.version,
    before.manifest.files.bus.version + 1,
  );
  assert.equal(after.assets.filter((a) => a.different).length, 1);
  for (const key of ['routine', 'calendar', 'holidays'])
    assert.deepEqual(after.manifest.files[key], before.manifest.files[key]);
  const undo = await release(after.manifest, api());
  assert.equal(
    undo.manifest.files.bus.version,
    after.manifest.files.bus.version + 1,
  );
  assert.equal(
    undo.manifest.files.bus.sha256,
    before.manifest.files.bus.sha256,
  );
});
test('invalid rows cannot replace the active release', async () => {
  const rows = api();
  rows.Trips[1][2] = '25:01';
  await assert.rejects(release(base, rows), /Trips row 2/);
  rows.Trips[1][2] = '06:45';
  rows.Settings[1][1] = '';
  await assert.rejects(release(base, rows), /Invalid settings/);
});
test('private state and unauthenticated webhook calls are blocked', async () => {
  for (const path of [
    'status',
    'watch',
    'GOOGLE_SA',
    'assets',
    'static.json',
  ]) {
    assert.equal(
      (await reader.fetch(new Request('https://example.org/' + path), {}))
        .status,
      404,
    );
  }
  assert.equal(
    (
      await publisher.fetch(
        new Request('https://example.org/drive', { method: 'POST' }),
        {},
        {},
      )
    ).status,
    403,
  );
});
