import { getGoogleAccessToken } from './auth';
import { defaultVerifyIumsToken } from './clubs';
import type { Env } from './types';

interface BusReminder {
  bus: number;
  trip: string;
  minute: number;
  day: number;
  frequent: boolean;
  weekdays: number[];
}

type Reminders = Record<string, BusReminder | null>;
const maxEntries = 1024;
const accountId = (value: string) => value.trim().toLowerCase();
const reply = (status: number, body: object = {}) =>
  Response.json(body, { status, headers: { 'Cache-Control': 'no-store' } });

function isObject(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function readReminders(value: unknown, allowDeletion: boolean): Reminders | null {
  if (!isObject(value) || Object.keys(value).length > maxEntries) return null;
  const reminders: Reminders = Object.create(null);
  for (const [key, item] of Object.entries(value)) {
    if (!/^(0|[1-9][0-9]{0,4}):[a-zA-Z0-9_-]{1,48}$/.test(key)) return null;
    if (item === null && allowDeletion) {
      reminders[key] = null;
      continue;
    }
    if (!isObject(item) || Object.keys(item).length !== 6) return null;
    const { bus, trip, minute, day, frequent, weekdays } = item;
    if (typeof bus !== 'number' || !Number.isInteger(bus) || bus < 0 || bus > 99999 ||
        typeof trip !== 'string' || key !== `${bus}:${trip}` ||
        typeof minute !== 'number' || !Number.isInteger(minute) || minute < 0 || minute >= 1440 ||
        typeof day !== 'number' || !Number.isSafeInteger(day) || day < 0 ||
        day > 4102444800000 || day % 86400000 !== 0 || typeof frequent !== 'boolean' ||
        !Array.isArray(weekdays) || weekdays.length > 7 ||
        weekdays.some(day => !Number.isInteger(day) || day < 1 || day > 7) ||
        new Set(weekdays).size !== weekdays.length) return null;
    reminders[key] = { bus, trip, minute, day, frequent, weekdays };
  }
  return reminders;
}

export async function handleBusReminders(request: Request, env: Env): Promise<Response> {
  try {
    const identity = await defaultVerifyIumsToken(request.headers.get('X-IUMS-Token') ?? '');
    if (identity.status !== 'ok') return reply(identity.status === 'invalid' ? 401 : 503);

    const raw = await request.text();
    if (raw.length > 250_000) return reply(413);
    let body: unknown;
    try {
      body = JSON.parse(raw);
    } catch {
      return reply(400);
    }
    if (!isObject(body) || typeof body.studentId !== 'string') return reply(400);
    const expected = accountId(identity.studentId);
    if (!expected || accountId(body.studentId) !== expected) return reply(403);
    const legacy = readReminders(body.legacy, false);
    const changes = readReminders(body.changes, true);
    if (!legacy || !changes) return reply(400);

    const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(expected));
    const key = Array.from(new Uint8Array(digest), byte => byte.toString(16).padStart(2, '0')).join('');
    const root = `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents`;
    const name = `${root}/privateBusReminders/${key}`;
    const base = 'https://firestore.googleapis.com/v1/';
    const headers = {
      Authorization: 'Bearer ' + await getGoogleAccessToken(env),
      'Content-Type': 'application/json',
    };
    for (let attempt = 0; attempt < 4; attempt++) {
      const read = await fetch(base + name, { headers });
      if (!read.ok && read.status !== 404) return reply(503);
      const doc = read.ok ? await read.json() as {
        updateTime: string; fields?: { entries?: { stringValue?: string } };
      } : null;
      const rawPrevious = doc?.fields?.entries?.stringValue;
      const previous: Reminders = rawPrevious ? JSON.parse(rawPrevious) : {};
      // A cloud edit or deletion wins over an older install's migration.
      const entries = { ...legacy, ...previous, ...changes };
      if (Object.keys(entries).length > maxEntries) return reply(409);
      const response = () => reply(200, {
        reminders: Object.fromEntries(Object.entries(entries).filter(([, value]) => value !== null)),
      });
      if (JSON.stringify(entries) === JSON.stringify(previous)) return response();
      const write = await fetch(base + root + ':commit', {
        method: 'POST',
        headers,
        body: JSON.stringify({ writes: [{
          update: { name, fields: { entries: { stringValue: JSON.stringify(entries) } } },
          currentDocument: doc ? { updateTime: doc.updateTime } : { exists: false },
        }] }),
      });
      if (write.ok) return response();
      if (![400, 409, 412].includes(write.status)) return reply(503);
    }
  } catch {
    return reply(503);
  }
  return reply(503);
}
