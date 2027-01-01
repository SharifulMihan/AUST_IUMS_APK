import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { test } from 'node:test';

const require = createRequire(import.meta.url);
const esbuild = require('../worker/node_modules/esbuild');

async function loadNoticesModule() {
  const { outputFiles } = await esbuild.build({
    entryPoints: ['../worker/src/notices.ts'],
    bundle: true,
    platform: 'node',
    format: 'esm',
    write: false,
  });
  return import(
    'data:text/javascript;base64,' +
      Buffer.from(outputFiles[0].text).toString('base64')
  );
}

test('getOfficialNotices passes an abort signal and falls back to KV_STALE_NOTICES on timeout', async (t) => {
  const { getOfficialNotices } = await loadNoticesModule();
  const stalePayload = {
    fetchedAtMs: Date.UTC(2026, 11, 31),
    notices: [
      {
        id: '3555',
        title: 'Stale cached AUST notice',
        summary: 'Served from KV_STALE_NOTICES',
        url: 'https://aust.edu/notice/3555',
        publishedAtMs: Date.UTC(2026, 11, 31),
      },
    ],
  };

  let receivedSignal = null;
  t.mock.method(globalThis, 'fetch', async (_input, init) => {
    receivedSignal = init?.signal ?? null;
    assert.ok(receivedSignal, 'expected AbortSignal on upstream fetch');
    return new Promise((_resolve, reject) => {
      receivedSignal.addEventListener(
        'abort',
        () => reject(receivedSignal.reason ?? new Error('aborted')),
        { once: true },
      );
    });
  });

  const store = new Map([
    ['cachedNoticesStale_v1', JSON.stringify(stalePayload)],
  ]);
  const env = {
    STATE: {
      get: async (key) => store.get(key) ?? null,
      put: async (key, value) => {
        store.set(key, value);
      },
    },
  };

  const result = await getOfficialNotices(env, { timeoutMs: 40 });
  assert.equal(receivedSignal?.aborted, true);
  assert.deepEqual(result, stalePayload);
});
