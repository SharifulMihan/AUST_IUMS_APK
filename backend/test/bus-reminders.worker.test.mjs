import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { test } from 'node:test';

const require = createRequire(import.meta.url);
const esbuild = require('../worker/node_modules/esbuild');

test('syncs reminders across installs with account isolation and safe migration', async (t) => {
  const { outputFiles } = await esbuild.build({
    entryPoints: ['../worker/src/index.ts'],
    bundle: true,
    platform: 'node',
    format: 'esm',
    write: false,
  });
  const { handleRequest } = await import('data:text/javascript;base64,' +
    Buffer.from(outputFiles[0].text).toString('base64'));
  const nextFetch = globalThis.fetch;
  const emulator = process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8080';
  const student = 'bus-test-' + crypto.randomUUID().slice(0, 12);
  const other = student + '-other';
  t.mock.method(globalThis, 'fetch', async (input, init) => {
    const url = new URL(input);
    if (url.hostname === 'firestore.googleapis.com') {
      return nextFetch('http://' + emulator + url.pathname + url.search, init);
    }
    assert.equal(url.hostname, 'iums.aust.edu');
    const token = init.headers.Authorization;
    return token === 'device-a' || token === 'device-b'
      ? Response.json({ id: student })
      : token === 'another-student'
        ? Response.json({ id: other })
        : new Response(null, { status: 401 });
  });
  const env = {
    FIREBASE_PROJECT_ID: 'aust-iums-companion',
    STATE: { get: async () => 'owner' },
  };
  const call = (changes = {}, legacy = {}, token = 'device-a', studentId = student) =>
    handleRequest(new Request('https://worker.test/bus-reminders', {
      method: 'POST',
      headers: { 'X-IUMS-Token': token },
      body: JSON.stringify({ studentId, legacy, changes }),
    }), env);
  const first = { bus: 17, trip: '810', minute: 810, day: 0, weekdays: [1], frequent: true };
  const second = { ...first, bus: 23, trip: '440', minute: 440, weekdays: [4] };
  const restored = { '17:810': first, '23:440': second };

  assert.equal((await call({}, {}, 'expired')).status, 401);
  assert.equal((await call({}, {}, 'another-student')).status, 403);
  assert.equal((await call({ '17:810': { ...first, weekdays: [8] } })).status, 400);
  assert.equal((await call({ '17:wrong-trip': first })).status, 400);
  const writes = await Promise.all([
    call({ '17:810': first }),
    call({ '23:440': second }, {}, 'device-b'),
  ]);
  assert.deepEqual(writes.map(result => result.status), [200, 200]);
  assert.deepEqual((await (await call({}, {}, 'device-b')).json()).reminders, restored);
  assert.deepEqual((await (await call({}, {}, 'another-student', other)).json()).reminders, {});

  assert.equal((await call({ '17:810': null }, {}, 'device-b')).status, 200);
  const fromOldInstall = await call({}, {
    ...restored,
    '23:440': { ...second, frequent: true },
    '17:later': { ...first, trip: 'later', minute: 840 },
  });
  assert.deepEqual((await fromOldInstall.json()).reminders, {
    '23:440': second,
    '17:later': { ...first, trip: 'later', minute: 840 },
  });
});
