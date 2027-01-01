import test from 'node:test';
import assert from 'node:assert/strict';
import { seed } from './tables.mjs';
import { release, tablesFromApi } from '../cloud/release.mjs';
import reader from '../cloud/pages.mjs';
import publisher, {
  MESSAGE_ENCODER_VERSION,
  shouldSkipMessagesPublish,
} from '../cloud/worker.mjs';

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

test('messages endpoints serve v1 and v2 with ETag and 304 Not Modified', async () => {
  const v1Body = JSON.stringify({ schema: 1, rows: [['Friday', 'Title', 'Body']] });
  const v2Body = JSON.stringify({
    schema: 2,
    evergreen: { rows: [['Friday', 'Title', 'Body']] },
    scheduled: [],
  });
  const hash = 'a'.repeat(64);
  const env = {
    DB: {
      prepare(sql) {
        return {
          bind() {
            return this;
          },
          async run() {
            return { meta: { changes: 0 } };
          },
          async first() {
            if (sql.includes('FROM message_feed_v2')) {
              return { content_hash: hash, body: v2Body };
            }
            if (sql.includes('FROM message_feed')) {
              return { revision: 7, body: v1Body };
            }
            return null;
          },
        };
      },
    },
  };

  const v1Res = await publisher.fetch(
    new Request('https://example.org/messages.json'),
    env,
    {},
  );
  assert.equal(v1Res.status, 200);
  assert.equal(await v1Res.text(), v1Body);
  assert.equal(v1Res.headers.get('ETag'), '"v1-7"');
  assert.equal(
    v1Res.headers.get('Cache-Control'),
    'public, max-age=0, must-revalidate',
  );

  const v1NotMod = await publisher.fetch(
    new Request('https://example.org/messages.json', {
      headers: { 'If-None-Match': '"v1-7"' },
    }),
    env,
    {},
  );
  assert.equal(v1NotMod.status, 304);

  const v2Res = await publisher.fetch(
    new Request('https://example.org/messages-v2.json'),
    env,
    {},
  );
  assert.equal(v2Res.status, 200);
  assert.equal(await v2Res.text(), v2Body);
  assert.equal(v2Res.headers.get('ETag'), `"${hash}"`);
  assert.equal(v2Res.headers.get('X-Content-Type-Options'), 'nosniff');
  assert.equal(
    v2Res.headers.get('Cache-Control'),
    'public, max-age=0, must-revalidate',
  );

  const v2NotMod = await publisher.fetch(
    new Request('https://example.org/messages-v2.json', {
      headers: { 'If-None-Match': `W/"${hash}"` },
    }),
    env,
    {},
  );
  assert.equal(v2NotMod.status, 304);
});

test('messages publish re-encodes when encoder version is missing or stale', () => {
  assert.equal(MESSAGE_ENCODER_VERSION, '2');
  const prior = { checked_revision: 236 };

  assert.equal(
    shouldSkipMessagesPublish({
      prior,
      revNum: 236,
      encoderVersion: null,
      checkedStatus: null,
    }),
    false,
  );
  assert.equal(
    shouldSkipMessagesPublish({
      prior,
      revNum: 236,
      encoderVersion: '1',
      checkedStatus: null,
    }),
    false,
  );
  assert.equal(
    shouldSkipMessagesPublish({
      prior,
      revNum: 236,
      encoderVersion: MESSAGE_ENCODER_VERSION,
      checkedStatus: null,
    }),
    true,
  );
  assert.equal(
    shouldSkipMessagesPublish({
      prior,
      revNum: 237,
      encoderVersion: MESSAGE_ENCODER_VERSION,
      checkedStatus: null,
    }),
    false,
  );
  assert.equal(
    shouldSkipMessagesPublish({
      prior: null,
      revNum: 236,
      encoderVersion: '1',
      checkedStatus: '236',
    }),
    false,
  );
  assert.equal(
    shouldSkipMessagesPublish({
      prior: null,
      revNum: 236,
      encoderVersion: MESSAGE_ENCODER_VERSION,
      checkedStatus: '236',
    }),
    true,
  );
  assert.equal(
    shouldSkipMessagesPublish({
      prior: null,
      revNum: 236,
      encoderVersion: MESSAGE_ENCODER_VERSION,
      checkedStatus: '235',
    }),
    false,
  );
});
