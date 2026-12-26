import { getGoogleAccessToken } from './auth';
import { defaultVerifyIumsToken } from './clubs';
import type { Env } from './types';

const encoder = new TextEncoder();
const pinPattern = /^[0-9]{4}$/;
const legacySaltPattern = /^[0-9a-f]{32}$/;
const legacyDigestPattern = /^[0-9a-f]{64}$/;
const hex = (bytes: Uint8Array) =>
  Array.from(bytes, byte => byte.toString(16).padStart(2, '0')).join('');
const reply = (status: number, body: object = {}) =>
  Response.json(body, { status, headers: { 'Cache-Control': 'no-store' } });

interface PinRecord {
  salt: string;
  verifier: string;
  revision: string;
  failures: number;
  lockedUntil: number;
  legacySalt?: string;
}

async function derive(secret: string, salt: string, pin: string) {
  const pepper = await crypto.subtle.importKey(
    'raw', encoder.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign'],
  );
  const material = await crypto.subtle.sign('HMAC', pepper, encoder.encode(pin));
  const key = await crypto.subtle.importKey('raw', material, 'PBKDF2', false, ['deriveBits']);
  return new Uint8Array(await crypto.subtle.deriveBits({
    name: 'PBKDF2', hash: 'SHA-256', salt: encoder.encode(salt), iterations: 32_000,
  }, key, 256));
}

async function newRecord(secret: string, pin: string): Promise<PinRecord> {
  const salt = hex(crypto.getRandomValues(new Uint8Array(16)));
  return {
    salt, verifier: hex(await derive(secret, salt, pin)),
    revision: crypto.randomUUID(), failures: 0, lockedUntil: 0,
  };
}

function legacyMaterial(student: string, salt: string, digest: string): string {
  return 'legacy-v2:' + student + ':' + salt + ':' + digest;
}

async function matches(secret: string, record: PinRecord, proof: string) {
  const candidate = hex(await derive(secret, record.salt, proof));
  let difference = 0;
  for (let i = 0; i < candidate.length; i++) {
    difference |= candidate.charCodeAt(i) ^ record.verifier.charCodeAt(i);
  }
  return difference === 0;
}

async function proveFreshLogin(student: string, password: string) {
  const base = 'https://iums.aust.edu/ums-webservice-academic/';
  const attempt = await fetch(base + 'loginAttemptCount?' + new URLSearchParams({ username: student }), {
    redirect: 'error', signal: AbortSignal.timeout(6000),
  });
  if (!attempt.ok) return false;
  const attempts = (await attempt.text()).trim();
  if (!/^\d+$/.test(attempts) || Number(attempts) >= 2) return false;

  const login = await fetch(base + 'login?' + new URLSearchParams({
    userId: student, captchaResponse: '',
  }), {
    headers: {
      Authorization: 'Basic ' + btoa(String.fromCharCode(...encoder.encode(student + ':' + password))),
      Accept: 'application/json',
    },
    redirect: 'error', signal: AbortSignal.timeout(6000),
  });
  if (!login.ok) return false;
  const token = (await login.json() as { access_token?: unknown }).access_token;
  if (typeof token !== 'string') return false;
  const identity = await defaultVerifyIumsToken(token);
  return identity.status === 'ok' && identity.studentId.toLowerCase() === student.toLowerCase();
}

export async function handleCgpaPin(request: Request, env: Env): Promise<Response> {
  const secret = env.CGPA_PIN_SECRET;
  if (!secret || secret.length < 32) return reply(503);
  try {
    const token = request.headers.get('X-IUMS-Token') ?? '';
    const identity = await defaultVerifyIumsToken(token);
    if (identity.status !== 'ok') return reply(identity.status === 'invalid' ? 401 : 503);

    const student = identity.studentId.toLowerCase();
    let body: {
      operation?: unknown; studentId?: unknown; pin?: unknown; next?: unknown;
      password?: unknown; legacySalt?: unknown; legacyDigest?: unknown;
    };
    try {
      body = await request.json() as typeof body;
    } catch {
      return reply(400);
    }
    if (!body || body.studentId !== student) return reply(403);
    const { operation, pin, next, password, legacySalt, legacyDigest } = body;
    const validPin = typeof pin === 'string' && pinPattern.test(pin);
    const validLegacy = typeof legacySalt === 'string' && legacySaltPattern.test(legacySalt) &&
      typeof legacyDigest === 'string' && legacyDigestPattern.test(legacyDigest);
    if (operation === 'create' && !validPin) return reply(400);
    if ((operation === 'verify' || operation === 'change') && !validPin && !validLegacy) {
      return reply(400);
    }
    if (operation === 'migrate' && (typeof legacySalt !== 'string' ||
        !legacySaltPattern.test(legacySalt) || typeof legacyDigest !== 'string' ||
        !legacyDigestPattern.test(legacyDigest))) return reply(400);
    if (operation === 'change' &&
        (typeof next !== 'string' || !pinPattern.test(next))) return reply(400);
    if (operation === 'reset') {
      if (typeof password !== 'string' || !password || password.length > 512) return reply(400);
      if (!env.CGPA_PIN_RESET_LIMIT) return reply(503);
      if (!(await env.CGPA_PIN_RESET_LIMIT.limit({ key: student })).success) return reply(429);
      if (!await proveFreshLogin(identity.studentId, password)) return reply(403);
    }

    const access = await getGoogleAccessToken(env);
    const database = 'projects/' + env.FIREBASE_PROJECT_ID + '/databases/(default)';
    const firestore = 'https://firestore.googleapis.com/v1/';
    const name = database + '/documents/privateCgpaPins/' + student;
    const url = firestore + name;
    const headers = { Authorization: 'Bearer ' + access, 'Content-Type': 'application/json' };
    for (let retry = 0; retry < 4; retry++) {
      const read = await fetch(url, { headers });
      if (!read.ok && read.status !== 404) return reply(503);
      const document = read.ok ? await read.json() as {
        updateTime: string; fields: { record: { stringValue: string } };
      } : null;
      const old = document ? JSON.parse(document.fields.record.stringValue) as PinRecord : null;
      const exists = !!old?.verifier;
      if (operation === 'status') return reply(200, {
        exists, revision: old?.revision ?? null, legacySalt: old?.legacySalt,
      });

      const now = Date.now();
      let updated: PinRecord;
      let success = true;
      switch (operation) {
        case 'migrate':
          // A tombstone also blocks migration from a device with an old PIN.
          if (old) return reply(409, { exists, revision: old.revision, legacySalt: old.legacySalt });
          updated = {
            ...await newRecord(secret, legacyMaterial(student, legacySalt as string, legacyDigest as string)),
            legacySalt: legacySalt as string,
          };
          break;
        case 'create':
          if (exists) return reply(409, { exists, revision: old?.revision });
          updated = await newRecord(secret, pin as string);
          break;
        case 'reset':
          updated = { salt: '', verifier: '', revision: crypto.randomUUID(), failures: 0, lockedUntil: 0 };
          break;
        case 'change':
        case 'verify':
          if (!old || !exists) return reply(404, { code: 'pin_missing', revision: old?.revision ?? null });
          if (old.lockedUntil > now) return reply(429, {
            lockedUntil: old.lockedUntil, revision: old.revision,
          });
          if (old.legacySalt ? !validLegacy || old.legacySalt !== legacySalt : !validPin) {
            return reply(409, { proofChanged: true, legacySalt: old.legacySalt ?? null });
          }
          const proof = old.legacySalt
            ? legacyMaterial(student, old.legacySalt, legacyDigest as string)
            : pin as string;
          success = await matches(secret, old, proof);
          if (success && operation === 'change') {
            updated = await newRecord(secret, next as string);
          } else {
            const failures = success ? 0 : old.failures + 1;
            updated = { ...old, failures, lockedUntil: failures < 5 ? 0 :
              now + Math.min(300, 30 * 2 ** (failures - 5)) * 1000 };
          }
          break;
        default:
          return reply(400);
      }
      const write = await fetch(firestore + database + '/documents:commit', {
        method: 'POST', headers,
        body: JSON.stringify({ writes: [{
          update: { name, fields: { record: { stringValue: JSON.stringify(updated) } } },
          currentDocument: document ? { updateTime: document.updateTime } : { exists: false },
        }] }),
      });
      if (write.ok) return reply(success ? 200 : 422, {
        exists: !!updated.verifier, revision: updated.revision, lockedUntil: updated.lockedUntil,
      });
      if (![400, 409, 412].includes(write.status)) return reply(503);
    }
    return reply(503);
  } catch {
    return reply(503);
  }
}
