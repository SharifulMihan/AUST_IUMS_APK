const enc = new TextEncoder();
const oauth = 'https://oauth2.googleapis.com/token';
const b64 = (bytes) =>
  btoa(String.fromCharCode(...bytes))
    .replaceAll('+', '-')
    .replaceAll('/', '_')
    .replace(/=+$/, '');
const part = (obj) => b64(enc.encode(JSON.stringify(obj)));
let cached;
export async function token(env) {
  if (cached && cached.until > Date.now()) return cached.value;
  const sa = JSON.parse(env.GOOGLE_SA);
  const now = Math.floor(Date.now() / 1000);
  const claim =
    part({ alg: 'RS256', typ: 'JWT', kid: sa.private_key_id }) +
    '.' +
    part({
      iss: sa.client_email,
      aud: oauth,
      iat: now,
      exp: now + 3600,
      scope: [
        'drive.metadata.readonly',
        'spreadsheets.readonly',
        'firebase.messaging',
      ]
        .map((s) => 'https://www.googleapis.com/auth/' + s)
        .join(' '),
    });
  const body = sa.private_key.replace(/-----[^-]+-----|\s/g, '');
  const key = await crypto.subtle.importKey(
    'pkcs8',
    Uint8Array.from(atob(body), (c) => c.charCodeAt(0)),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sig = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    key,
    enc.encode(claim),
  );
  const res = await fetch(oauth, {
    method: 'POST',
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: claim + '.' + b64(new Uint8Array(sig)),
    }),
  });
  if (!res.ok) throw Error('Google authorization ' + res.status);
  const value = (await res.json()).access_token;
  cached = { value, until: Date.now() + 3000000 };
  return value;
}
export async function google(env, url, label, data) {
  const res = await fetch(url, {
    method: data ? 'POST' : 'GET',
    headers: {
      Authorization: 'Bearer ' + (await token(env)),
      'Content-Type': 'application/json',
    },
    body: data ? JSON.stringify(data) : undefined,
  });
  if (!res.ok) {
    if (res.status === 401) cached = null;
    const reason = await res.json().catch(() => null);
    throw Error(
      label +
        ' HTTP ' +
        res.status +
        ' ' +
        (reason?.error?.errors?.[0]?.reason ?? ''),
    );
  }
  return res.json();
}
export async function sendRefresh(env, validateOnly = false) {
  const { project_id } = JSON.parse(env.GOOGLE_SA);
  return google(
    env,
    'https://fcm.googleapis.com/v1/projects/' + project_id + '/messages:send',
    'FCM',
    {
      validate_only: validateOnly,
      message: {
        topic: 'all_users',
        data: { type: 'data_updated', ts: String(Date.now()) },
        android: {
          priority: 'normal',
          collapse_key: 'schedule_update',
          ttl: '3600s',
        },
      },
    },
  );
}

export async function sendMessagesRefresh(env, contentHash, validateOnly = false) {
  const { project_id } = JSON.parse(env.GOOGLE_SA);
  return google(
    env,
    'https://fcm.googleapis.com/v1/projects/' + project_id + '/messages:send',
    'FCM',
    {
      validate_only: validateOnly,
      message: {
        topic: 'all_users',
        data: {
          type: 'messages_updated',
          hash: String(contentHash).slice(0, 32),
          ts: String(Date.now()),
        },
        android: {
          priority: 'high',
          collapse_key: 'messages_update',
          ttl: '21600s',
        },
      },
    },
  );
}
