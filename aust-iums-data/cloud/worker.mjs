import { google, sendMessagesRefresh, sendRefresh } from './google.mjs';
import { encodeMessagesV2 } from './messages.mjs';
import { release, ranges, tablesFromApi } from './release.mjs';

const drive = 'https://www.googleapis.com/drive/v3/files/';
const sheets = 'https://sheets.googleapis.com/v4/spreadsheets/';
const pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
let messageV2Ready = false;
export const MESSAGE_ENCODER_VERSION = '3';

export function shouldSkipMessagesPublish({
  prior,
  revNum,
  encoderVersion,
  checkedStatus,
}) {
  if (String(encoderVersion ?? '') !== MESSAGE_ENCODER_VERSION) return false;
  if (prior) return prior.checked_revision === revNum;
  return String(checkedStatus) === String(revNum);
}

function note(env, name, value) {
  return env.DB.prepare(
    'INSERT OR REPLACE INTO status (name,value,at) VALUES(?,?,?)',
  )
    .bind(name, String(value).slice(0, 160), new Date().toISOString())
    .run();
}

async function ensureMessageV2Table(env) {
  if (messageV2Ready) return;
  await env.DB.prepare(
    'CREATE TABLE IF NOT EXISTS message_feed_v2 (' +
      'id INTEGER PRIMARY KEY CHECK (id = 1), ' +
      'revision INTEGER NOT NULL, ' +
      'checked_revision INTEGER NOT NULL, ' +
      'content_hash TEXT NOT NULL, ' +
      'body TEXT NOT NULL, ' +
      'pending_push INTEGER DEFAULT 0, ' +
      'last_push TEXT)',
  ).run();
  messageV2Ready = true;
}

function matchesEtag(ifNoneMatch, etag) {
  if (!ifNoneMatch || !etag) return false;
  const normalize = (v) => v.trim().replace(/^W\//i, '').replace(/^"|"$/g, '');
  const target = normalize(etag);
  return ifNoneMatch.split(',').some((candidate) => {
    const trimmed = candidate.trim();
    return trimmed === '*' || normalize(trimmed) === target;
  });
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

async function readMessagesTab(env) {
  const [formulaRes, formattedRes] = await Promise.all([
    google(
      env,
      sheets + env.SHEET + '/values/Messages!A1:H?valueRenderOption=FORMULA',
      'Messages',
    ),
    google(
      env,
      sheets + env.SHEET + '/values/Messages!A1:H?valueRenderOption=FORMATTED_VALUE',
      'MessagesFormatted',
    ),
  ]);
  return {
    formulaValues: formulaRes.values ?? null,
    formattedValues: formattedRes.values ?? null,
  };
}

async function readMessageRulesTab(env) {
  const encodedRange = encodeURIComponent("'Message Rules'!A1:H");
  try {
    const [formulaRes, formattedRes] = await Promise.all([
      google(
        env,
        sheets + env.SHEET + '/values/' + encodedRange + '?valueRenderOption=FORMULA',
        'MessageRulesFormula',
      ),
      google(
        env,
        sheets + env.SHEET + '/values/' + encodedRange + '?valueRenderOption=FORMATTED_VALUE',
        'MessageRulesFormatted',
      ),
    ]);
    return {
      formulaValues: formulaRes.values ?? null,
      formattedValues: formattedRes.values ?? null,
      missing: false,
    };
  } catch (e) {
    if (/HTTP 400\b/.test(e.message)) {
      return { formulaValues: null, formattedValues: null, missing: true };
    }
    throw e;
  }
}

async function readScheduledRange(env, range) {
  const [formulaRes, formattedRes] = await Promise.all([
    google(
      env,
      sheets + env.SHEET + '/values/' + range + '?valueRenderOption=FORMULA',
      'ScheduledFormula',
    ),
    google(
      env,
      sheets + env.SHEET + '/values/' + range + '?valueRenderOption=FORMATTED_VALUE',
      'ScheduledFormatted',
    ),
  ]);
  return {
    formulaValues: formulaRes.values ?? null,
    formattedValues: formattedRes.values ?? null,
    missing: false,
  };
}

async function readScheduledTab(env) {
  try {
    return await readScheduledRange(env, 'Scheduled!A1:K');
  } catch (e) {
    if (!/HTTP 400\b/.test(e.message)) throw e;
  }
  try {
    return await readScheduledRange(env, 'Scheduled!A1:J');
  } catch (e) {
    if (/HTTP 400\b/.test(e.message)) {
      return { formulaValues: null, formattedValues: null, missing: true };
    }
    throw e;
  }
}

async function publishMessages(env, rev) {
  await ensureMessageV2Table(env);
  const revNum = Number(rev);
  if (!Number.isSafeInteger(revNum) || revNum <= 0) {
    throw Error('Invalid Drive revision');
  }
  const prior = await env.DB.prepare(
    'SELECT revision, checked_revision, content_hash, pending_push FROM message_feed_v2 WHERE id=1',
  ).first();
  const encoderVersion = await env.DB.prepare(
    'SELECT value FROM status WHERE name=?',
  )
    .bind('messages_encoder_version')
    .first('value');
  const checkedStatus = prior
    ? null
    : await env.DB.prepare('SELECT value FROM status WHERE name=?')
        .bind('messages_checked_rev')
        .first('value');
  if (
    shouldSkipMessagesPublish({
      prior,
      revNum,
      encoderVersion,
      checkedStatus,
    })
  ) {
    return;
  }

  const [messagesTab, rulesTab, scheduled] = await Promise.all([
    readMessagesTab(env),
    readMessageRulesTab(env),
    readScheduledTab(env),
  ]);

  let encoded;
  try {
    encoded = await encodeMessagesV2(
      messagesTab.formulaValues,
      scheduled.formulaValues,
      scheduled.formattedValues,
      messagesTab.formattedValues,
      rulesTab.formulaValues,
      rulesTab.formattedValues,
    );
  } catch (e) {
    if (prior) {
      await env.DB.prepare(
        'UPDATE message_feed_v2 SET checked_revision=? WHERE id=1 AND checked_revision<=?',
      )
        .bind(revNum, revNum)
        .run();
    } else {
      await note(env, 'messages_checked_rev', String(revNum)).catch(() => {});
    }
    await note(env, 'messages_encoder_version', MESSAGE_ENCODER_VERSION).catch(
      () => {},
    );
    await note(env, 'messages_error', e.message).catch(() => {});
    return;
  }

  if ((await version(env)) !== rev) throw Error('Messages edit in progress');

  const contentChanged = prior != null && encoded.contentHash !== prior.content_hash;
  const commands = [
    env.DB.prepare(
      'INSERT INTO message_feed(id,revision,body) VALUES(1,?,?) ' +
        'ON CONFLICT(id) DO UPDATE SET revision=excluded.revision, body=excluded.body ' +
        'WHERE excluded.revision >= message_feed.revision',
    ).bind(revNum, encoded.v1Body),
    env.DB.prepare(
      'INSERT INTO message_feed_v2(id,revision,checked_revision,content_hash,body,pending_push) ' +
        'VALUES(1,?,?,?,?,0) ' +
        'ON CONFLICT(id) DO UPDATE SET ' +
        'revision=excluded.revision, ' +
        'checked_revision=excluded.checked_revision, ' +
        'content_hash=excluded.content_hash, ' +
        'body=excluded.body, ' +
        'pending_push=CASE WHEN excluded.content_hash != message_feed_v2.content_hash THEN 1 ELSE message_feed_v2.pending_push END ' +
        'WHERE excluded.revision >= message_feed_v2.revision',
    ).bind(revNum, revNum, encoded.contentHash, encoded.v2Body),
    env.DB.prepare(
      'INSERT OR REPLACE INTO status (name,value,at) VALUES(?,?,?)',
    ).bind(
      'messages_encoder_version',
      MESSAGE_ENCODER_VERSION,
      new Date().toISOString(),
    ),
    env.DB.prepare("DELETE FROM status WHERE name='messages_error'"),
  ];
  await env.DB.batch(commands);

  if (scheduled.missing) {
    await note(env, 'messages', 'Messages verified (Scheduled tab not created yet)');
  } else {
    await note(env, 'messages', (contentChanged ? 'Published ' : 'Verified ') + revNum);
  }
}

async function notifyMessages(env) {
  await ensureMessageV2Table(env);
  const db = env.DB;
  const now = Date.now();
  const row = await db
    .prepare(
      'UPDATE message_feed_v2 SET pending_push=? WHERE id=1 AND pending_push>0 AND pending_push<? RETURNING content_hash',
    )
    .bind(now + 45000, now)
    .first();
  if (!row) return;
  await sendMessagesRefresh(env, row.content_hash);
  await db
    .prepare(
      'UPDATE message_feed_v2 SET pending_push=0,last_push=? WHERE id=1 AND content_hash=? AND pending_push=?',
    )
    .bind(new Date().toISOString(), row.content_hash, now + 45000)
    .run();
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
  try {
    await notifyMessages(env);
  } catch (e) {
    await note(env, 'messages_delivery', e.message);
  }
}

export default {
  async scheduled(_event, env, ctx) {
    ctx.waitUntil(run(env, 'cron'));
  },
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    if (request.method === 'GET' && url.pathname === '/messages.json') {
      const row = await env.DB.prepare(
        'SELECT revision, body FROM message_feed WHERE id=1',
      ).first();
      if (!row?.body) return new Response(null, { status: 503 });
      const etag = `"v1-${row.revision}"`;
      if (matchesEtag(request.headers.get('If-None-Match'), etag)) {
        return new Response(null, {
          status: 304,
          headers: {
            ETag: etag,
            'Cache-Control': 'public, max-age=0, must-revalidate',
            'X-Content-Type-Options': 'nosniff',
          },
        });
      }
      return new Response(row.body, {
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          ETag: etag,
          'Cache-Control': 'public, max-age=0, must-revalidate',
          'X-Content-Type-Options': 'nosniff',
        },
      });
    }
    if (request.method === 'GET' && url.pathname === '/messages-v2.json') {
      await ensureMessageV2Table(env);
      const row = await env.DB.prepare(
        'SELECT content_hash, body FROM message_feed_v2 WHERE id=1',
      ).first();
      if (!row?.body) return new Response(null, { status: 503 });
      const etag = `"${row.content_hash}"`;
      if (matchesEtag(request.headers.get('If-None-Match'), etag)) {
        return new Response(null, {
          status: 304,
          headers: {
            ETag: etag,
            'Cache-Control': 'public, max-age=0, must-revalidate',
            'X-Content-Type-Options': 'nosniff',
          },
        });
      }
      return new Response(row.body, {
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          ETag: etag,
          'Cache-Control': 'public, max-age=0, must-revalidate',
          'X-Content-Type-Options': 'nosniff',
        },
      });
    }
    const h = request.headers;
    if (request.method !== 'POST' || url.pathname !== '/drive')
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
