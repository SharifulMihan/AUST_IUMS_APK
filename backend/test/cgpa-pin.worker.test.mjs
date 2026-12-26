import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { createRequire } from 'node:module';
import { test } from 'node:test';

const require = createRequire(import.meta.url);
const esbuild = require('../worker/node_modules/esbuild');
const project = 'aust-iums-companion';
const tokenA = 'test-student-a';
const tokenB = 'test-student-b';
const studentA = 'cgpa-test-a';
const studentB = 'cgpa-test-b';

test('PIN persistence, account isolation, races, change, lockout and reset', async (t) => {
  const build = await esbuild.build({
    entryPoints: ['../worker/src/cgpa-pin.ts'], bundle: true, platform: 'node',
    format: 'esm', write: false,
  });
  const module = await import('data:text/javascript;base64,' +
    Buffer.from(build.outputFiles[0].text).toString('base64'));
  const nextFetch = globalThis.fetch;
  const emulator = process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8080';
  const collection = '/v1/projects/' + project + '/databases/(default)/documents/privateCgpaPins/';
  for (const student of [studentA, studentB]) {
    await nextFetch('http://' + emulator + collection + student, {
      method: 'DELETE', headers: { Authorization: 'Bearer owner' },
    });
  }
  let resetAllowed = true;
  t.mock.method(globalThis, 'fetch', async (input, init) => {
    const url = new URL(input);
    if (url.hostname === 'firestore.googleapis.com') {
      const result = await nextFetch('http://' + emulator + url.pathname + url.search, init);
      if (init.method === 'POST' && !result.ok) {
        t.diagnostic('Firestore conditional write HTTP ' + result.status + ': ' +
          await result.clone().text());
      }
      return result;
    }
    assert.equal(url.hostname, 'iums.aust.edu');
    if (url.pathname.endsWith('/loginAttemptCount')) return new Response('0');
    if (url.pathname.endsWith('/login')) {
      const authorized = init.headers.Authorization === 'Basic ' + btoa(studentA + ':test-pass');
      return authorized ? Response.json({ access_token: tokenA }) : new Response('', { status: 401 });
    }
    const token = init.headers.Authorization;
    if (token === tokenA || token === tokenB) {
      return Response.json({ id: token === tokenA ? studentA : studentB });
    }
    return new Response(null, { status: 401 });
  });
  const env = {
    FIREBASE_PROJECT_ID: project, CGPA_PIN_SECRET: 'a separate development-only secret key',
    STATE: { get: async () => 'owner' },
    CGPA_PIN_RESET_LIMIT: { limit: async () => ({ success: resetAllowed }) },
  };
  const call = (operation, fields = {}, token = tokenA, studentId = studentA) =>
    module.handleCgpaPin(new Request('https://worker.test/cgpa-pin', {
      method: 'POST',
      headers: { 'X-IUMS-Token': token },
      body: JSON.stringify({ operation, studentId, ...fields }),
    }), env);

  assert.equal((await call('status', {}, 'expired')).status, 401);
  assert.equal((await call('status', {}, tokenB)).status, 403);
  assert.equal((await (await call('status')).json()).exists, false);
  const creates = await Promise.all([
    call('create', { pin: '0427' }), call('create', { pin: '0427' }),
  ]);
  assert.deepEqual(creates.map(result => result.status).sort(), [200, 409]);
  const afterReinstall = await (await call('status')).json();
  assert.deepEqual(Object.keys(afterReinstall).sort(), ['exists', 'revision']);
  assert.equal(afterReinstall.exists, true);
  const legacySalt = '0123456789abcdef0123456789abcdef';
  let legacyHash = Buffer.from(legacySalt + ':5690');
  for (let round = 0; round < 10_000; round++) {
    legacyHash = createHash('sha256').update(legacyHash).digest();
  }
  const legacy = { legacySalt, legacyDigest: legacyHash.toString('hex') };
  assert.equal((await call('migrate', legacy, tokenB)).status, 403);
  assert.equal((await call('migrate', { ...legacy, legacyDigest: '5690' }, tokenB, studentB)).status, 400);
  assert.equal((await call('migrate', legacy)).status, 409);
  assert.equal((await call('migrate', legacy, tokenB, studentB)).status, 200);
  assert.equal((await call('migrate', legacy, tokenB, studentB)).status, 409);
  const persisted = await nextFetch('http://' + emulator + collection + studentB, {
    headers: { Authorization: 'Bearer owner' },
  }).then(response => response.text());
  assert.equal(persisted.includes(legacy.legacyDigest), false);
  const changedProof = await call('verify', { pin: '0427' }, tokenB, studentB);
  assert.equal(changedProof.status, 409);
  assert.equal((await changedProof.json()).legacySalt, legacySalt);
  assert.equal((await call('verify', { ...legacy, legacyDigest: 'f'.repeat(64) }, tokenB, studentB)).status, 422);
  assert.equal((await call('verify', { pin: '0427' })).status, 200);
  const change = await call('change', { pin: '0427', next: '2468' });
  assert.equal(change.status, 200);
  assert.notEqual((await change.json()).revision, afterReinstall.revision);
  for (let attempt = 0; attempt < 5; attempt++) {
    assert.equal((await call('verify', { pin: '0427' })).status, 422);
  }
  const locked = await call('verify', { pin: '2468' });
  assert.equal(locked.status, 429);
  assert.ok((await locked.json()).lockedUntil > Date.now());
  assert.equal((await call('reset', { password: 'bad-pass' })).status, 403);
  resetAllowed = false;
  assert.equal((await call('reset', { password: 'test-pass' })).status, 429);
  resetAllowed = true;
  assert.equal((await call('reset', { password: 'test-pass' })).status, 200);
  assert.equal((await call('migrate', legacy)).status, 409);
  assert.equal((await (await call('status')).json()).exists, false);
  assert.equal((await call('verify', legacy, tokenB, studentB)).status, 200);
});
