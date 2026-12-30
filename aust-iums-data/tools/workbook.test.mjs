import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { seed } from './tables.mjs';
import { compile } from './workbook.mjs';

test('table conversion preserves every published field, including codes and Bangla', () => {
  const release = compile(seed());
  const manifest = JSON.parse(readFileSync('manifest.json'));
  for (const [key, entry] of Object.entries(manifest.files)) {
    assert.deepEqual(
      JSON.parse(JSON.stringify(release.data[key])),
      JSON.parse(readFileSync(entry.path)),
    );
  }
  assert.equal(release.currentTermId, manifest.currentTermId);
  assert.deepEqual(release.syncWindows, manifest.syncWindows);
});

test('trips stay ordered and keep their IDs when a departure moves', () => {
  const rows = seed();
  const id = rows.Trips[1][1];
  rows.Trips[1][2] = '06:40';
  rows.Trips.reverse();
  rows.Trips.unshift(rows.Trips.pop());
  const bus = compile(rows).data.bus[0];
  assert.equal(bus.tripIds[0], id);
  assert.equal(bus.times[0][0], 400);
});

test('invalid changes are rejected before upload', () => {
  for (const change of [
    (r) => (r.Trips[1][2] = '25:00'),
    (r) => (r.Trips[1][2] = '07:50'),
    (r) => (r.Trips[1][1] = r.Trips[2][1]),
    (r) => (r.Buses[1][0] = r.Buses[2][0]),
    (r) => (r.Calendar[1][3] = '2026-02-30'),
    (r) => (r.Holidays[1][3] = '2000-01-01'),
    (r) => (r.Routines[1][5] = r.Routines[1][6]),
    (r) => (r.Routines[0][2] = 'Mistyped'),
    (r) => (r.Routines[1][0] = 'UNKNOWN'),
  ]) {
    const rows = structuredClone(seed());
    change(rows);
    assert.throws(() => compile(rows), Error);
  }
});
