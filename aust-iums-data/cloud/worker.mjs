import { google, sendRefresh } from './google.mjs';
import { encodeMessages } from './messages.mjs';
import { release, ranges, tablesFromApi } from './release.mjs';

const drive = 'https://www.googleapis.com/drive/v3/files/';
const sheets = 'https://sheets.googleapis.com/v4/spreadsheets/';
const pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
function note(env, name, value) {
  return env.DB.prepare(
    'INSERT OR REPLACE INTO status (name,value,at) VALUES(?,?,?)',
  )
    .bind(name, String(value).slice(0, 160), new Date().toISOString())
    .run();
}
async function watch(env) {
  const now = Date.now();
  const active = await env.DB.prepare(
    'SELECT expires FROM watch ORDER BY expires DESC LIMIT 1',
  ).first();
  if (active?.expires > now + 1800000) return;
  const id = crypto.randomUUID(),
    token = crypto.randomUUID();
  const sub = await google(env, drive + env.SHEET + '/watch', 'Watch', {
    id,
    token,
    address: env.WEBHOOK,
    type: 'web_hook',
    expiration: String(now + 85800000),
  });
  await env.DB.batch([
    env.DB.prepare('DELETE FROM watch WHERE expires<?').bind(now),
    env.DB.prepare('INSERT INTO watch(id,token,expires) VALUES(?,?,?)').bind(
      id,
      token,
      Number(sub.expiration),
    ),
  ]);
  await note(env, 'watch', new Date(Number(sub.expiration)).toISOString());
}
async function version(env) {
  return (await google(env, drive + env.SHEET + '?fields=version', 'Drive'))
    .version;
}
async function publishMessages(env, rev) {
  const prior = await env.DB.prepare('SELECT revision FROM message_feed WHERE id=1').first();
  if (String(prior?.revision) === rev) return;
  const result = await google(env,
    sheets + env.SHEET + '/values/Messages!A1:C?valueRenderOption=FORMULA',
    'Messages');
  const body = encodeMessages(result.values);
  if (await version(env) !== rev) throw Error('Messages edit in progress');
  await env.DB.prepare(
    'INSERT INTO message_feed(id,revision,body) VALUES(1,?,?) ' +
    'ON CONFLICT(id) DO UPDATE SET revision=excluded.revision, body=excluded.body ' +
    'WHERE excluded.revision > message_feed.revision'
  ).bind(rev, body).run();
  await note(env, 'messages', 'Verified ' + rev);
}
async function publish(env, force) {
  const db = env.DB;
  const state = await db
    .prepare('SELECT * FROM publication WHERE id=1')
    .first();
  const rev = await version(env);
  if (!rev) throw Error('Missing Drive revision');
  try {
    await publishMessages(env, rev);
  } catch (e) {
    await note(env, 'messages', e.message).catch(() => {});
  }
  if (!force) await note(env, 'backup', 'Checked ' + rev);
  if (!force && state.drive_version === rev) return;
  const query = new URLSearchParams({ valueRenderOption: 'FORMATTED_VALUE' });
  for (const range of ranges) query.append('ranges', range);
  const response = await google(
    env,
    sheets + env.SHEET + '/values:batchGet?' + query,
    'Sheets',
  );
  const previous = JSON.parse(state.manifest);
  const { manifest, assets, changed } = await release(
    previous,
    tablesFromApi(response.valueRanges),
  );
  if ((await version(env)) !== rev) throw Error('Edit in progress, retrying');
  const first = state.drive_version === null;
  if (first) {
    // Check FCM configuration without delivering a test notification.
    await sendRefresh(env, true);
    await note(env, 'fcm', 'Validation passed');
  }
  const commands = assets
    .filter((a) => first || a.different)
    .map((a) =>
      db
        .prepare(
          'INSERT OR IGNORE INTO assets(path,body,created) VALUES(?,?,?)',
        )
        .bind(a.path, a.body, Date.now()),
    );
  // The compare-and-swap is the only write that can expose new data.
  commands.push(
    db
      .prepare(
        'UPDATE publication SET drive_version=?,manifest=?,pending=CASE WHEN ?=1 THEN 1 ELSE pending END WHERE id=1 AND drive_version IS ? AND manifest=?',
      )
      .bind(
        rev,
        JSON.stringify(manifest),
        Number(changed),
        state.drive_version,
        state.manifest,
      ),
  );
  // Bound the history on the free D1 plan. Always retain every current file,
  // even if a rarely updated dataset predates the last 100 changes.
  commands.push(
    db.prepare(`
    DELETE FROM assets WHERE path IN (
      SELECT path FROM assets ORDER BY created DESC LIMIT -1 OFFSET 100
    ) AND path NOT IN (
      SELECT json_extract(f.value,'$.path') FROM publication p,
      json_each(p.manifest, '$.files') f WHERE p.id=1
    )`),
  );
  const results = await db.batch(commands);
  if (results.at(-2).meta.changes)
    await note(env, 'sync', (changed ? 'Published ' : 'Verified ') + rev);
}
async function notify(env) {
  const db = env.DB;
  const now = Date.now();
  // A lost or interrupted send may be retried by the next scheduled check.
  const row = await db
    .prepare(
      'UPDATE publication SET pending=? WHERE id=1 AND pending>0 AND pending<? RETURNING manifest',
    )
    .bind(now + 45000, now)
    .first();
  if (!row) return;
  const res = await fetch(env.PAGES + '/manifest.json?t=' + now);
  if (!res.ok || JSON.stringify(await res.json()) !== row.manifest)
    throw Error('Pages verification failed');
  await sendRefresh(env);
  await db
    .prepare(
      'UPDATE publication SET pending=0,last_push=? WHERE id=1 AND manifest=? AND pending=?',
    )
    .bind(new Date().toISOString(), row.manifest, now + 45000)
    .run();
}
async function run(env, source) {
  if (source === 'edit') {
    await note(env, 'webhook', 'Received edit');
    await pause(2500);
  }
  if (
    source === 'cron' ||
    !(await env.DB.prepare('SELECT 1 FROM watch WHERE expires>? LIMIT 1')
      .bind(Date.now() + 120000)
      .first())
  ) {
    try {
      await watch(env);
    } catch (e) {
      await note(env, 'watch', e.message);
    }
  }
  try {
    await publish(env, source === 'edit');
  } catch (e) {
    await note(env, 'sync', e.message);
  }
  try {
    await notify(env);
  } catch (e) {
    await note(env, 'delivery', e.message);
  }
}
export default {
  async scheduled(_event, env, ctx) {
    ctx.waitUntil(run(env, 'cron'));
  },
  async fetch(request, env, ctx) {
    if (request.method === 'GET' && new URL(request.url).pathname === '/messages.json') {
      const body = await env.DB.prepare('SELECT body FROM message_feed WHERE id=1').first('body');
      if (!body) return new Response(null, { status: 503 });
      return new Response(body, { headers: {
        'Content-Type': 'application/json; charset=utf-8',
        'Cache-Control': 'public, max-age=30',
      } });
    }
    const h = request.headers;
    if (request.method !== 'POST' || new URL(request.url).pathname !== '/drive')
      return new Response(null, { status: 404 });
    if (h.get('X-Goog-Resource-State') === 'sync')
      return new Response(null, { status: 204 });
    const id = h.get('X-Goog-Channel-ID'),
      secret = h.get('X-Goog-Channel-Token');
    const valid =
      id &&
      secret &&
      (await env.DB.prepare(
        'SELECT 1 FROM watch WHERE id=? AND token=? AND expires>?',
      )
        .bind(id, secret, Date.now())
        .first());
    if (!valid) return new Response(null, { status: 403 });
    ctx.waitUntil(run(env, 'edit'));
    return new Response(null, { status: 204 });
  },
};
