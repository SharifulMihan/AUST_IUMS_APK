import { getGoogleAccessToken, verifyFirebaseIdToken, type VerifiedFirebaseToken } from './auth';
import { sendFcmTopicMessage, type FcmTopicPayload } from './fcm';
import type { Env } from './types';

const CODE_ALPHABET = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
const CLUB_ID_RE = /^[a-z0-9_-]{2,32}$/;
const POST_ID_RE = /^[a-zA-Z0-9_-]{4,64}$/;
const REQUEST_ID_RE = /^[a-zA-Z0-9_-]{8,64}$/;
const NORMALIZED_CODE_RE = /^[A-Z0-9]{6}$/;

const MAX_JSON_BYTES = 64 * 1024;
const MAX_POSTER_BYTES = 2 * 1024 * 1024;
const MAX_MULTIPART_BYTES = MAX_POSTER_BYTES + 64 * 1024;
const MAX_LOGO_BYTES = 512 * 1024;
const MAX_LOGO_MULTIPART_BYTES = MAX_LOGO_BYTES + 64 * 1024;
const MEDIA_PATH_RE = /^club-(posters|logos)\/[a-z0-9_-]{2,32}\/[a-f0-9]{16,64}\.(jpg|png|webp)$/;
const MAX_WRONG_PER_UID = 5;
const MAX_WRONG_PER_IP = 30;
const RATE_WINDOW_MS = 60 * 60 * 1000;
const MAX_POSTS_PER_CLUB_PER_DAY = 10;
const MAX_TX_ATTEMPTS = 3;
const MAX_POSTS_FEED = 30;

const PUBLIC_BLOB_SUFFIX = '.public.blob.vercel-storage.com';
const DEFAULT_FIRESTORE_BASE_URL = 'https://firestore.googleapis.com/v1';

export type IumsVerifyResult =
  | { status: 'ok'; studentId: string }
  | { status: 'invalid' }
  | { status: 'unavailable' };

const STUDENT_ID_RE = /^[A-Za-z0-9._-]{4,32}$/;

export interface ClubHandlerDeps {
  verifyToken?: (env: Env, idToken: string) => Promise<VerifiedFirebaseToken | null>;
  verifyIumsToken?: (iumsToken: string) => Promise<IumsVerifyResult>;
  getAccessToken?: (env: Env) => Promise<string>;
  firestoreBaseUrl?: string;
  sendFcm?: (env: Env, payload: FcmTopicPayload) => Promise<void>;
  uploadPosterBlob?: (
    token: string,
    pathname: string,
    bytes: Uint8Array,
    contentType: string,
  ) => Promise<{ url: string }>;
  now?: () => Date;
}

interface ResolvedContext {
  env: Env;
  projectId: string;
  token: string;
  origin: string;
  firestoreBaseUrl: string;
  documentsRoot: string;
  docsPrefix: string;
  verifyIumsToken: (iumsToken: string) => Promise<IumsVerifyResult>;
  sendFcm: (env: Env, payload: FcmTopicPayload) => Promise<void>;
  uploadPosterBlob: (
    token: string,
    pathname: string,
    bytes: Uint8Array,
    contentType: string,
  ) => Promise<{ url: string }>;
  now: Date;
}

interface FirestoreValue {
  stringValue?: string;
  booleanValue?: boolean;
  integerValue?: string;
  timestampValue?: string;
  nullValue?: null;
  arrayValue?: { values?: FirestoreValue[] };
}

interface FirestoreDoc {
  name: string;
  fields?: Record<string, FirestoreValue>;
}

const ALLOWED_CLUB_ICONS = new Set<string>([
  'austpic-code',
  'austidc-bulb',
  'austrc-robot',
  'flag',
  'globe',
  'picture',
  'users',
  'announcement',
  'results-cap',
  'calculator',
  'gift',
  'settings',
]);
const HEX_COLOR_RE = /^#[0-9A-Fa-f]{6}$/;
const MAX_FOLLOWED_CLUBS_SYNC = 50;
const ALLOWED_DEPARTMENTS = ['cse', 'eee', 'ce', 'me', 'ipe', 'te', 'arch', 'bba'] as const;
const ALLOWED_DEPARTMENT_SET = new Set<string>(ALLOWED_DEPARTMENTS);
const DEFAULT_FOLLOWED_CLUB_IDS = new Set<string>(['austpic', 'austidc', 'austrc']);

interface ClubSummary {
  id: string;
  name: string;
  fullName: string;
  color: string;
  icon: string;
  logoUrl: string | null;
  followerCount: number;
  defaultDepartments: string[] | null;
}

interface PostResponse {
  id: string;
  clubId: string;
  kind: 'poster' | 'announcement';
  title: string;
  details: string;
  eventAt: string | null;
  hasTime: boolean;
  place: string;
  posterUrl: string | null;
  createdAt: string;
  updatedAt: string;
  status: 'active' | 'removed';
  mine?: boolean;
}

class HttpError extends Error {
  constructor(
    public readonly status: number,
    public readonly body: Record<string, unknown>,
  ) {
    super(String(body.error ?? `HTTP ${status}`));
  }
}

class TxConflictError extends Error {
  constructor() {
    super('Firestore transaction conflict');
  }
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });
}

function encodeValue(value: unknown): FirestoreValue {
  if (value === null || value === undefined) {
    return { nullValue: null };
  }
  if (typeof value === 'boolean') {
    return { booleanValue: value };
  }
  if (value instanceof Date) {
    return { timestampValue: value.toISOString() };
  }
  if (typeof value === 'number') {
    return { integerValue: String(Math.trunc(value)) };
  }
  if (Array.isArray(value)) {
    return { arrayValue: { values: value.map(encodeValue) } };
  }
  return { stringValue: String(value) };
}

function encodeFields(obj: Record<string, unknown>): Record<string, FirestoreValue> {
  const fields: Record<string, FirestoreValue> = {};
  for (const [k, v] of Object.entries(obj)) {
    fields[k] = encodeValue(v);
  }
  return fields;
}

function getString(doc: FirestoreDoc | null, key: string): string {
  return doc?.fields?.[key]?.stringValue ?? '';
}

function getNullableString(doc: FirestoreDoc | null, key: string): string | null {
  const f = doc?.fields?.[key];
  if (!f || 'nullValue' in f) return null;
  return f.stringValue ?? null;
}

function getNullableStringArray(doc: FirestoreDoc | null, key: string): string[] | null {
  const f = doc?.fields?.[key];
  if (!f || 'nullValue' in f) return null;
  const rawValues = f.arrayValue?.values;
  if (!Array.isArray(rawValues)) return [];
  const out: string[] = [];
  for (const item of rawValues) {
    const str = (item.stringValue ?? '').trim().toLowerCase();
    if (str) out.push(str);
  }
  return out;
}

function getBool(doc: FirestoreDoc | null, key: string): boolean {
  return doc?.fields?.[key]?.booleanValue === true;
}

function getInt(doc: FirestoreDoc | null, key: string): number {
  const raw = doc?.fields?.[key]?.integerValue;
  if (!raw) return 0;
  const parsed = Number.parseInt(raw, 10);
  return Number.isFinite(parsed) ? parsed : 0;
}

function getTimestamp(doc: FirestoreDoc | null, key: string): Date | null {
  const raw = doc?.fields?.[key]?.timestampValue;
  if (!raw) return null;
  const ms = Date.parse(raw);
  return Number.isFinite(ms) ? new Date(ms) : null;
}

function getNullableTimestampIso(doc: FirestoreDoc | null, key: string): string | null {
  const f = doc?.fields?.[key];
  if (!f || 'nullValue' in f) return null;
  const raw = f.timestampValue;
  if (!raw) return null;
  const ms = Date.parse(raw);
  return Number.isFinite(ms) ? new Date(ms).toISOString() : null;
}

function docIdFromName(name: string): string {
  const idx = name.lastIndexOf('/');
  return idx >= 0 ? name.slice(idx + 1) : name;
}

function clubSummaryFromDoc(doc: FirestoreDoc): ClubSummary {
  return {
    id: docIdFromName(doc.name),
    name: getString(doc, 'name'),
    fullName: getString(doc, 'fullName'),
    color: getString(doc, 'color'),
    icon: getString(doc, 'icon'),
    logoUrl: getNullableString(doc, 'logoUrl'),
    followerCount: Math.max(0, getInt(doc, 'followerCount')),
    defaultDepartments: getNullableStringArray(doc, 'defaultDepartments'),
  };
}

function postFromDoc(doc: FirestoreDoc, mine?: boolean): PostResponse {
  const rawKind = getString(doc, 'kind');
  const rawStatus = getString(doc, 'status');
  const post: PostResponse = {
    id: docIdFromName(doc.name),
    clubId: getString(doc, 'clubId'),
    kind: rawKind === 'poster' ? 'poster' : 'announcement',
    title: getString(doc, 'title'),
    details: getString(doc, 'details'),
    eventAt: getNullableTimestampIso(doc, 'eventAt'),
    hasTime: getBool(doc, 'hasTime'),
    place: getString(doc, 'place'),
    posterUrl: getNullableString(doc, 'posterUrl'),
    createdAt: getNullableTimestampIso(doc, 'createdAt') ?? new Date(0).toISOString(),
    updatedAt: getNullableTimestampIso(doc, 'updatedAt') ?? new Date(0).toISOString(),
    status: rawStatus === 'removed' ? 'removed' : 'active',
  };
  if (mine !== undefined) {
    post.mine = mine;
  }
  return post;
}

function fullDocName(ctx: ResolvedContext, relPath: string): string {
  return `${ctx.docsPrefix}/${relPath}`;
}

function encodeRelPath(relPath: string): string {
  return relPath.split('/').map(encodeURIComponent).join('/');
}

function coordinatorLinkPath(clubId: string, studentHash: string): string {
  return `clubCoordinatorLinks/${clubId}_${studentHash}`;
}

function membershipMatches(coord: FirestoreDoc | null, link: FirestoreDoc | null): boolean {
  return getBool(coord, 'active') &&
    (!link || (getBool(link, 'active') &&
      getString(coord, 'membershipId') === getString(link, 'membershipId')));
}

async function hasCoordinatorAccess(
  ctx: ResolvedContext, clubId: string, coord: FirestoreDoc | null, transaction?: string,
): Promise<boolean> {
  if (!getBool(coord, 'active')) return false;
  const hash = getString(coord, 'studentHash');
  const link = hash ? await fsGetDoc(ctx, coordinatorLinkPath(clubId, hash), transaction) : null;
  return membershipMatches(coord, link);
}

async function fsGetDoc(
  ctx: ResolvedContext,
  relPath: string,
  transaction?: string,
): Promise<FirestoreDoc | null> {
  if (transaction) {
    // Use batchGet (JSON body) instead of GET ?transaction=... so the transaction
    // ByteString works cleanly on both production Firestore and the local emulator.
    const docs = await fsBatchGet(ctx, [relPath], transaction);
    return docs.get(relPath) ?? null;
  }
  const url = `${ctx.documentsRoot}/${encodeRelPath(relPath)}`;
  const res = await fetch(url, {
    headers: { Authorization: `Bearer ${ctx.token}` },
  });
  if (res.status === 404) return null;
  if (res.status === 409) throw new TxConflictError();
  if (!res.ok) {
    throw new Error(`Firestore GET failed (${res.status}) for ${relPath}`);
  }
  return (await res.json()) as FirestoreDoc;
}

async function fsBatchGet(
  ctx: ResolvedContext,
  relPaths: string[],
  transaction?: string,
): Promise<Map<string, FirestoreDoc | null>> {
  const result = new Map<string, FirestoreDoc | null>();
  if (relPaths.length === 0) return result;
  for (const p of relPaths) result.set(p, null);

  const url = `${ctx.documentsRoot}:batchGet`;
  const payload: Record<string, unknown> = {
    documents: relPaths.map((p) => fullDocName(ctx, p)),
  };
  if (transaction) payload.transaction = transaction;

  const res = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${ctx.token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(payload),
  });
  if (res.status === 409) throw new TxConflictError();
  if (!res.ok) {
    throw new Error(`Firestore batchGet failed (${res.status})`);
  }
  const rows = (await res.json()) as Array<{ found?: FirestoreDoc; missing?: string }>;
  const prefix = `${ctx.docsPrefix}/`;
  for (const row of rows) {
    if (row.found?.name?.startsWith(prefix)) {
      result.set(row.found.name.slice(prefix.length), row.found);
    }
  }
  return result;
}

async function fsRunQuery(
  ctx: ResolvedContext,
  parentRelPath: string,
  structuredQuery: Record<string, unknown>,
  transaction?: string,
): Promise<FirestoreDoc[]> {
  const parentUrl = parentRelPath
    ? `${ctx.documentsRoot}/${encodeRelPath(parentRelPath)}:runQuery`
    : `${ctx.documentsRoot}:runQuery`;
  const payload: Record<string, unknown> = { structuredQuery };
  if (transaction) payload.transaction = transaction;

  const res = await fetch(parentUrl, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${ctx.token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(payload),
  });
  if (res.status === 409) throw new TxConflictError();
  if (!res.ok) {
    const errText = await res.text();
    throw new Error(`Firestore runQuery failed (${res.status}): ${errText}`);
  }
  const rows = (await res.json()) as Array<{ document?: FirestoreDoc }>;
  return rows.filter((r): r is { document: FirestoreDoc } => r.document != null).map((r) => r.document);
}

async function fsBeginTransaction(ctx: ResolvedContext): Promise<string> {
  const url = `${ctx.documentsRoot}:beginTransaction`;
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${ctx.token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ options: { readWrite: {} } }),
  });
  if (!res.ok) {
    throw new Error(`Firestore beginTransaction failed (${res.status})`);
  }
  const body = (await res.json()) as { transaction?: string };
  if (!body.transaction) {
    throw new Error('Firestore beginTransaction missing transaction token');
  }
  return body.transaction;
}

async function fsCommitTransaction(
  ctx: ResolvedContext,
  transaction: string,
  writes: Array<Record<string, unknown>>,
): Promise<void> {
  const url = `${ctx.documentsRoot}:commit`;
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${ctx.token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ transaction, writes }),
  });
  if (res.status === 409) {
    throw new TxConflictError();
  }
  if (!res.ok) {
    const errText = await res.text();
    if (res.status === 400 && errText.includes('ABORTED')) {
      throw new TxConflictError();
    }
    throw new Error(`Firestore commit failed (${res.status}): ${errText}`);
  }
}

async function fsRollbackTransaction(
  ctx: ResolvedContext,
  transaction: string,
): Promise<void> {
  try {
    await fetch(`${ctx.documentsRoot}:rollback`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${ctx.token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ transaction }),
    });
  } catch {
    // Best-effort rollback only.
  }
}

interface TxResult<T> {
  writes: Array<Record<string, unknown>>;
  value: T;
}

async function runTransaction<T>(
  ctx: ResolvedContext,
  fn: (tx: string) => Promise<TxResult<T>>,
): Promise<T> {
  let lastErr: unknown;
  for (let attempt = 0; attempt < MAX_TX_ATTEMPTS; attempt++) {
    const tx = await fsBeginTransaction(ctx);
    let committed = false;
    try {
      const result = await fn(tx);
      if (result.writes.length > 0) {
        await fsCommitTransaction(ctx, tx, result.writes);
        committed = true;
      } else {
        await fsRollbackTransaction(ctx, tx);
        committed = true;
      }
      return result.value;
    } catch (err) {
      if (!committed) {
        await fsRollbackTransaction(ctx, tx);
      }
      if (err instanceof TxConflictError && attempt + 1 < MAX_TX_ATTEMPTS) {
        lastErr = err;
        continue;
      }
      throw err;
    }
  }
  throw lastErr ?? new TxConflictError();
}

function writeSet(
  ctx: ResolvedContext,
  relPath: string,
  data: Record<string, unknown>,
): Record<string, unknown> {
  return {
    update: {
      name: fullDocName(ctx, relPath),
      fields: encodeFields(data),
    },
  };
}

function updateFields(
  doc: FirestoreDoc, data: Record<string, unknown>,
): Record<string, unknown> {
  return {
    update: { name: doc.name, fields: encodeFields(data) },
    updateMask: { fieldPaths: Object.keys(data) },
  };
}

function writeAdminAudit(
  ctx: ResolvedContext,
  actorUid: string,
  action: string,
  target: string,
  destination: string | null = null,
): Record<string, unknown> {
  return writeSet(ctx, `adminAuditLogs/${crypto.randomUUID()}`, {
    actorUid, action, target, destination, createdAt: ctx.now,
  });
}

async function isAdminUserInFs(ctx: ResolvedContext, uid: string): Promise<boolean> {
  const doc = await fsGetDoc(ctx, `admins/${uid}`);
  return getBool(doc, 'active');
}

function generateClubCode(): string {
  const chars: string[] = [];
  const buf = new Uint8Array(16);
  while (chars.length < 6) {
    crypto.getRandomValues(buf);
    for (let i = 0; i < buf.length && chars.length < 6; i++) {
      // 31 * 8 = 248 -> rejection sampling removes modulo bias.
      if (buf[i] < 248) {
        chars.push(CODE_ALPHABET[buf[i] % CODE_ALPHABET.length]);
      }
    }
  }
  return chars.join('');
}

async function hmacSha256Hex(secret: string, message: string): Promise<string> {
  const encoder = new TextEncoder();
  const key = await crypto.subtle.importKey(
    'raw',
    encoder.encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sig = new Uint8Array(
    await crypto.subtle.sign('HMAC', key, encoder.encode(message)),
  );
  let hex = '';
  for (let i = 0; i < sig.length; i++) {
    hex += sig[i].toString(16).padStart(2, '0');
  }
  return hex;
}

async function hashClubCode(secret: string, normalizedCode: string): Promise<string> {
  return hmacSha256Hex(secret, `club-code:v1:${normalizedCode}`);
}

async function hashClientIp(secret: string, ip: string): Promise<string> {
  return hmacSha256Hex(secret, `club-ip:v1:${ip}`);
}

async function hashCoordinatorStudent(secret: string, studentId: string): Promise<string> {
  return hmacSha256Hex(secret, `club-coord-student:v1:${studentId.trim().toLowerCase()}`);
}

function extractIumsToken(request: Request, body?: Record<string, unknown>): string {
  const headerToken = (request.headers.get('X-IUMS-Token') ?? '').trim();
  if (headerToken) return headerToken;
  const bodyToken = typeof body?.iumsToken === 'string' ? body.iumsToken.trim() : '';
  return bodyToken;
}

function extractStudentIdFromIumsPayload(payload: unknown): string | null {
  if (!payload || typeof payload !== 'object' || Array.isArray(payload)) return null;
  const obj = payload as Record<string, unknown>;
  for (const key of ['id', 'studentId', 'userId']) {
    const val = obj[key];
    if (typeof val === 'string' || typeof val === 'number') {
      const cleaned = String(val).trim();
      if (STUDENT_ID_RE.test(cleaned)) return cleaned;
    }
  }
  const infoList = obj.infoList;
  if (Array.isArray(infoList)) {
    for (const entry of infoList) {
      if (!entry || typeof entry !== 'object' || Array.isArray(entry)) continue;
      const item = entry as Record<string, unknown>;
      if (String(item.key ?? '').trim().toLowerCase() === 'studentid') {
        const cleaned = String(item.value ?? '').trim();
        if (STUDENT_ID_RE.test(cleaned)) return cleaned;
      }
    }
  }
  return null;
}

async function fetchIumsStudentId(url: string, cleanToken: string): Promise<IumsVerifyResult> {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 6000);
  try {
    const res = await fetch(url, {
      method: 'GET',
      headers: {
        Authorization: cleanToken,
        Accept: 'application/json',
      },
      signal: controller.signal,
    });
    if (res.status === 401 || res.status === 403) {
      return { status: 'invalid' };
    }
    if (!res.ok) {
      return { status: 'unavailable' };
    }
    let payload: unknown;
    try {
      payload = await res.json();
    } catch {
      return { status: 'unavailable' };
    }
    const studentId = extractStudentIdFromIumsPayload(payload);
    if (studentId) {
      return { status: 'ok', studentId };
    }
    return { status: 'unavailable' };
  } catch {
    return { status: 'unavailable' };
  } finally {
    clearTimeout(timeout);
  }
}

export async function defaultVerifyIumsToken(iumsToken: string): Promise<IumsVerifyResult> {
  const cleanToken = iumsToken.trim();
  if (!cleanToken || cleanToken.length > 2048) {
    return { status: 'invalid' };
  }
  const primary = await fetchIumsStudentId(
    'https://iums.aust.edu/ums-webservice-academic/academic/student',
    cleanToken,
  );
  if (primary.status === 'ok' || primary.status === 'invalid') {
    return primary;
  }
  return fetchIumsStudentId(
    'https://iums.aust.edu/ums-webservice-academic/userHome',
    cleanToken,
  );
}

function bytesToBase64(bytes: Uint8Array): string {
  let binary = '';
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary);
}

function base64ToBytes(b64: string): Uint8Array {
  const binary = atob(b64);
  const out = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    out[i] = binary.charCodeAt(i);
  }
  return out;
}

async function deriveCodeEncryptionKey(secret: string): Promise<CryptoKey> {
  const encoded = new TextEncoder().encode(`club-code-enc:v1:${secret}`);
  const digest = await crypto.subtle.digest('SHA-256', encoded);
  return crypto.subtle.importKey(
    'raw',
    digest,
    { name: 'AES-GCM' },
    false,
    ['encrypt', 'decrypt'],
  );
}

async function encryptClubCode(secret: string, code: string): Promise<string> {
  const key = await deriveCodeEncryptionKey(secret);
  const iv = new Uint8Array(12);
  crypto.getRandomValues(iv);
  const plaintext = new TextEncoder().encode(code);
  const ciphertext = new Uint8Array(
    await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, key, plaintext),
  );
  return `v1:${bytesToBase64(iv)}:${bytesToBase64(ciphertext)}`;
}

async function decryptClubCode(secret: string, encoded: string): Promise<string | null> {
  const parts = encoded.split(':');
  if (parts.length !== 3 || parts[0] !== 'v1') return null;
  try {
    const iv = base64ToBytes(parts[1]);
    if (iv.length !== 12) return null;
    const ct = base64ToBytes(parts[2]);
    const key = await deriveCodeEncryptionKey(secret);
    const plainBuf = await crypto.subtle.decrypt({ name: 'AES-GCM', iv }, key, ct);
    const code = new TextDecoder().decode(plainBuf).trim().toUpperCase();
    return NORMALIZED_CODE_RE.test(code) ? code : null;
  } catch {
    return null;
  }
}

function extractClientIp(request: Request): string {
  const cfIp = request.headers.get('CF-Connecting-IP')?.trim();
  if (cfIp) return cfIp;
  const xff = request.headers.get('X-Forwarded-For');
  if (xff) {
    const first = xff.split(',')[0]?.trim();
    if (first) return first;
  }
  return 'unknown';
}

function normalizeCode(raw: unknown): string | null {
  if (typeof raw !== 'string') return null;
  const cleaned = raw.trim().replace(/[\s-]+/g, '').toUpperCase();
  return NORMALIZED_CODE_RE.test(cleaned) ? cleaned : null;
}

async function readBodyWithLimit(request: Request, maxBytes: number): Promise<Uint8Array> {
  const declared = request.headers.get('Content-Length');
  if (declared) {
    const len = Number.parseInt(declared, 10);
    if (Number.isFinite(len) && len > maxBytes) {
      throw new HttpError(413, { error: 'Request body too large' });
    }
  }
  if (!request.body) return new Uint8Array(0);
  const reader = request.body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      if (!value) continue;
      total += value.byteLength;
      if (total > maxBytes) {
        await reader.cancel();
        throw new HttpError(413, { error: 'Request body too large' });
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }
  const merged = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    merged.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return merged;
}

async function readJsonBody(request: Request): Promise<Record<string, unknown>> {
  const bytes = await readBodyWithLimit(request, MAX_JSON_BYTES);
  if (bytes.byteLength === 0) {
    throw new HttpError(400, { error: 'Invalid JSON body' });
  }
  let parsed: unknown;
  try {
    parsed = JSON.parse(new TextDecoder().decode(bytes));
  } catch {
    throw new HttpError(400, { error: 'Invalid JSON body' });
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    throw new HttpError(400, { error: 'Invalid JSON body' });
  }
  return parsed as Record<string, unknown>;
}

function detectImageFormat(bytes: Uint8Array): { mime: string; ext: string } | null {
  if (bytes.byteLength >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
    return { mime: 'image/jpeg', ext: 'jpg' };
  }
  if (
    bytes.byteLength >= 8 &&
    bytes[0] === 0x89 &&
    bytes[1] === 0x50 &&
    bytes[2] === 0x4e &&
    bytes[3] === 0x47 &&
    bytes[4] === 0x0d &&
    bytes[5] === 0x0a &&
    bytes[6] === 0x1a &&
    bytes[7] === 0x0a
  ) {
    return { mime: 'image/png', ext: 'png' };
  }
  if (
    bytes.byteLength >= 12 &&
    bytes[0] === 0x52 && // R
    bytes[1] === 0x49 && // I
    bytes[2] === 0x46 && // F
    bytes[3] === 0x46 && // F
    bytes[8] === 0x57 && // W
    bytes[9] === 0x45 && // E
    bytes[10] === 0x42 && // B
    bytes[11] === 0x50 // P
  ) {
    return { mime: 'image/webp', ext: 'webp' };
  }
  return null;
}

function isValidPublicPosterUrl(rawUrl: string, allowedOrigin?: string): boolean {
  try {
    const u = new URL(rawUrl);
    if (u.protocol !== 'https:') return false;
    if (u.hostname.toLowerCase().endsWith(PUBLIC_BLOB_SUFFIX)) return true;
    if (
      allowedOrigin &&
      u.origin === allowedOrigin &&
      u.pathname.startsWith('/media/') &&
      MEDIA_PATH_RE.test(u.pathname.slice('/media/'.length))
    ) {
      return true;
    }
    return false;
  } catch {
    return false;
  }
}

async function storeClubMedia(
  ctx: ResolvedContext,
  pathname: string,
  bytes: Uint8Array,
  contentType: string,
): Promise<{ url: string }> {
  if (!MEDIA_PATH_RE.test(pathname)) {
    throw new HttpError(400, { error: 'Invalid media path' });
  }
  const blobToken = (ctx.env.VERCEL_CLUB_POSTERS_BLOB_TOKEN ?? '').trim();
  if (blobToken) {
    const uploaded = await ctx.uploadPosterBlob(blobToken, pathname, bytes, contentType);
    if (!isValidPublicPosterUrl(uploaded.url, ctx.origin)) {
      throw new HttpError(502, {
        error: 'Poster storage did not return a valid public Blob URL',
      });
    }
    return uploaded;
  }
  if (ctx.env.STATE) {
    await ctx.env.STATE.put(`media:${pathname}`, bytes.slice().buffer, {
      metadata: { contentType },
    });
    return { url: `${ctx.origin}/media/${pathname}` };
  }
  throw new HttpError(503, { error: 'Poster upload storage is not configured' });
}

function contentTypeFromMediaExt(relPath: string): string {
  if (relPath.endsWith('.png')) return 'image/png';
  if (relPath.endsWith('.webp')) return 'image/webp';
  return 'image/jpeg';
}

async function handleGetMedia(
  request: Request,
  env: Env,
  path: string,
): Promise<Response> {
  const relPath = path.slice('/media/'.length);
  if (!MEDIA_PATH_RE.test(relPath)) {
    return json({ error: 'Not found' }, 404);
  }
  const edgeCache =
    typeof caches !== 'undefined' && 'default' in caches
      ? (caches as unknown as { default: Cache }).default
      : null;
  if (edgeCache) {
    try {
      const cached = await edgeCache.match(request);
      if (cached) return cached;
    } catch {
      // Fall back to KV read when cache lookup is unavailable.
    }
  }
  const { value, metadata } = await env.STATE.getWithMetadata<{ contentType?: string }>(
    `media:${relPath}`,
    'arrayBuffer',
  );
  if (!value) {
    return json({ error: 'Not found' }, 404);
  }
  const contentType =
    metadata?.contentType && metadata.contentType.startsWith('image/')
      ? metadata.contentType
      : contentTypeFromMediaExt(relPath);
  const response = new Response(value, {
    status: 200,
    headers: {
      'Content-Type': contentType,
      'Cache-Control': 'public, max-age=31536000, immutable',
      'X-Content-Type-Options': 'nosniff',
    },
  });
  if (edgeCache) {
    edgeCache.put(request, response.clone()).catch(() => {});
  }
  return response;
}

async function defaultUploadPosterBlob(
  token: string,
  pathname: string,
  bytes: Uint8Array,
  contentType: string,
): Promise<{ url: string }> {
  const safePath = pathname.split('/').map(encodeURIComponent).join('/');
  const res = await fetch(`https://blob.vercel-storage.com/${safePath}`, {
    method: 'PUT',
    headers: {
      Authorization: `Bearer ${token}`,
      'x-api-version': '7',
      'x-add-random-suffix': '1',
      'x-content-type': contentType,
      'x-cache-control-max-age': '31536000',
      'Content-Type': contentType,
    },
    body: bytes,
  });
  if (!res.ok) {
    const errText = await res.text();
    throw new Error(`Vercel Blob upload failed (${res.status}): ${errText}`);
  }
  const data = (await res.json()) as { url?: unknown };
  if (typeof data.url !== 'string' || !data.url) {
    throw new Error('Vercel Blob response missing url');
  }
  return { url: data.url };
}

async function resolveAuthAndContext(
  request: Request,
  env: Env,
  deps?: ClubHandlerDeps,
  requireAdmin = false,
): Promise<{ verified: VerifiedFirebaseToken; ctx: ResolvedContext }> {
  const authHeader = request.headers.get('Authorization') ?? '';
  if (!authHeader.startsWith('Bearer ')) {
    throw new HttpError(401, { error: 'Missing Firebase ID token' });
  }
  const idToken = authHeader.slice(7).trim();
  const verifyFn = deps?.verifyToken ?? verifyFirebaseIdToken;
  const verified = await verifyFn(env, idToken);
  if (!verified) {
    throw new HttpError(401, { error: 'Invalid Firebase ID token' });
  }
  if (requireAdmin && verified.signInProvider === 'anonymous') {
    throw new HttpError(403, { error: 'Forbidden' });
  }

  const ctx = await createContext(env, new URL(request.url).origin, deps);
  if (requireAdmin) {
    const allowed = await isAdminUserInFs(ctx, verified.uid);
    if (!allowed) {
      throw new HttpError(403, { error: 'Admin access required' });
    }
  }

  return { verified, ctx };
}

async function createContext(
  env: Env, origin: string, deps?: ClubHandlerDeps,
): Promise<ResolvedContext> {
  const getTokenFn = deps?.getAccessToken ?? getGoogleAccessToken;
  const accessToken = await getTokenFn(env);
  const firestoreBaseUrl = (deps?.firestoreBaseUrl ?? DEFAULT_FIRESTORE_BASE_URL).replace(
    /\/+$/,
    '',
  );
  const projectId = env.FIREBASE_PROJECT_ID;
  const docsPrefix = `projects/${projectId}/databases/(default)/documents`;
  const documentsRoot = `${firestoreBaseUrl}/${docsPrefix}`;
  return {
    env,
    projectId,
    token: accessToken,
    origin,
    firestoreBaseUrl,
    documentsRoot,
    docsPrefix,
    verifyIumsToken: deps?.verifyIumsToken ?? defaultVerifyIumsToken,
    sendFcm: deps?.sendFcm ?? sendFcmTopicMessage,
    uploadPosterBlob: deps?.uploadPosterBlob ?? defaultUploadPosterBlob,
    now: (deps?.now ?? (() => new Date()))(),
  };

}

interface TryState {
  wrong: number;
  resetAt: Date;
}

function readTryState(doc: FirestoreDoc | null, now: Date): TryState {
  const storedReset = getTimestamp(doc, 'resetAt');
  if (!storedReset || storedReset.getTime() <= now.getTime()) {
    return {
      wrong: 0,
      resetAt: new Date(now.getTime() + RATE_WINDOW_MS),
    };
  }
  return {
    wrong: Math.max(0, getInt(doc, 'wrong')),
    resetAt: storedReset,
  };
}

function requireClubCodeSecret(env: Env): string {
  const secret = (env.CLUB_CODE_SECRET ?? '').trim();
  if (!secret) {
    throw new HttpError(503, { error: 'Club code service is not configured' });
  }
  return secret;
}

function validateClubId(raw: unknown): string {
  const clubId = typeof raw === 'string' ? raw.trim().toLowerCase() : '';
  if (!CLUB_ID_RE.test(clubId)) {
    throw new HttpError(400, { error: 'Invalid clubId' });
  }
  return clubId;
}

function validatePostId(raw: unknown): string {
  const postId = typeof raw === 'string' ? raw.trim() : '';
  if (!POST_ID_RE.test(postId)) {
    throw new HttpError(400, { error: 'Invalid postId' });
  }
  return postId;
}

function rejectDirectPosterUrl(body: Record<string, unknown>): void {
  if ('posterUrl' in body && body.posterUrl !== null && body.posterUrl !== undefined) {
    const raw = String(body.posterUrl).trim();
    if (raw.length > 0) {
      throw new HttpError(400, {
        error: 'Direct posterUrl is not accepted. Upload poster via /club/posters/upload first.',
      });
    }
  }
}

interface ParsedPostContent {
  title: string;
  details: string;
  place: string;
  eventAt: Date | null;
  hasTime: boolean;
}

function parsePostContent(body: Record<string, unknown>): ParsedPostContent {
  const title = typeof body.title === 'string' ? body.title.trim() : '';
  if (title.length < 1 || title.length > 80) {
    throw new HttpError(400, { error: 'Title must be 1 to 80 characters' });
  }
  const details = typeof body.details === 'string' ? body.details.trim() : '';
  if (details.length > 1000) {
    throw new HttpError(400, { error: 'Details must be 1000 characters or fewer' });
  }
  const place = typeof body.place === 'string' ? body.place.trim() : '';
  if (place.length > 80) {
    throw new HttpError(400, { error: 'Place must be 80 characters or fewer' });
  }

  let eventAt: Date | null = null;
  if (body.eventAt !== undefined && body.eventAt !== null && body.eventAt !== '') {
    if (typeof body.eventAt !== 'string') {
      throw new HttpError(400, { error: 'Invalid eventAt timestamp' });
    }
    const ms = Date.parse(body.eventAt);
    if (!Number.isFinite(ms)) {
      throw new HttpError(400, { error: 'Invalid eventAt timestamp' });
    }
    eventAt = new Date(ms);
  }
  const hasTime = eventAt !== null && body.hasTime === true;
  return { title, details, place, eventAt, hasTime };
}

function buildFcmBody(content: ParsedPostContent): string {
  const parts: string[] = [];
  if (content.place) parts.push(content.place);
  if (content.details) parts.push(content.details);
  const joined = parts.join(' · ').replace(/\s+/g, ' ').trim();
  if (!joined) return 'Open amraust to view this update.';
  return joined.length > 160 ? `${joined.slice(0, 157)}...` : joined;
}

async function handleVerifyOrJoinCode(
  request: Request,
  env: Env,
  join: boolean,
  deps?: ClubHandlerDeps,
): Promise<Response> {
  const { verified, ctx } = await resolveAuthAndContext(request, env, deps, false);
  const secret = requireClubCodeSecret(env);
  const body = await readJsonBody(request);
  const normalizedCode = normalizeCode(body.code);
  if (!normalizedCode) {
    throw new HttpError(400, { error: 'Enter a 6-character club code', code: 'invalid_format' });
  }

  const rawDisplayName = typeof body.displayName === 'string' ? body.displayName.trim() : '';
  const incomingDisplayName = rawDisplayName.slice(0, 80);
  const rawDepartment = typeof body.department === 'string' ? body.department.trim() : '';
  const incomingDepartment = rawDepartment.slice(0, 48);

  let verifiedStudentId = '';
  let verifiedStudentHash = '';
  if (join) {
    verifiedStudentId = await requireCoordinatorStudent(request, body, ctx);
    verifiedStudentHash = await hashCoordinatorStudent(secret, verifiedStudentId);
  }

  const ipHash = await hashClientIp(secret, extractClientIp(request));
  const codeHash = await hashClubCode(secret, normalizedCode);
  const uidTryPath = `clubCodeTries/uid_${verified.uid}`;
  const ipTryPath = `clubCodeTries/ip_${ipHash}`;
  const codePath = `clubCodes/${codeHash}`;

  const outcome = await runTransaction<
    | { ok: true; club: ClubSummary; alreadyJoined?: boolean }
    | { ok: false; status: 400 | 429; body: Record<string, unknown> }
  >(ctx, async (tx) => {
    const docs = await fsBatchGet(ctx, [uidTryPath, ipTryPath, codePath], tx);
    const uidTry = readTryState(docs.get(uidTryPath) ?? null, ctx.now);
    const ipTry = readTryState(docs.get(ipTryPath) ?? null, ctx.now);

    const uidBlocked = uidTry.wrong >= MAX_WRONG_PER_UID;
    const ipBlocked = ipTry.wrong >= MAX_WRONG_PER_IP;
    if (uidBlocked || ipBlocked) {
      let resetAt = uidBlocked ? uidTry.resetAt : ipTry.resetAt;
      if (uidBlocked && ipBlocked && ipTry.resetAt.getTime() > resetAt.getTime()) {
        resetAt = ipTry.resetAt;
      }
      return {
        writes: [],
        value: {
          ok: false,
          status: 429,
          body: {
            error: 'Too many wrong codes. Try again later.',
            code: 'rate_limited',
            triesLeft: 0,
            resetAt: resetAt.toISOString(),
          },
        },
      };
    }

    const codeDoc = docs.get(codePath) ?? null;
    const codeClubId = getString(codeDoc, 'clubId');
    let validClubDoc: FirestoreDoc | null = null;
    if (codeDoc && getBool(codeDoc, 'active') && CLUB_ID_RE.test(codeClubId)) {
      const candidate = await fsGetDoc(ctx, `clubs/${codeClubId}`, tx);
      if (candidate && getBool(candidate, 'active')) {
        validClubDoc = candidate;
      }
    }

    if (!validClubDoc) {
      const nextUidWrong = uidTry.wrong + 1;
      const nextIpWrong = ipTry.wrong + 1;
      const triesLeft = Math.max(
        0,
        Math.min(MAX_WRONG_PER_UID - nextUidWrong, MAX_WRONG_PER_IP - nextIpWrong),
      );
      const resetAt =
        nextIpWrong >= MAX_WRONG_PER_IP &&
        (nextUidWrong < MAX_WRONG_PER_UID || ipTry.resetAt.getTime() > uidTry.resetAt.getTime())
          ? ipTry.resetAt
          : uidTry.resetAt;
      return {
        writes: [
          writeSet(ctx, uidTryPath, { wrong: nextUidWrong, resetAt: uidTry.resetAt }),
          writeSet(ctx, ipTryPath, { wrong: nextIpWrong, resetAt: ipTry.resetAt }),
        ],
        value: {
          ok: false,
          status: 400,
          body: {
            error: 'Wrong code',
            code: 'wrong_code',
            triesLeft,
            resetAt: resetAt.toISOString(),
          },
        },
      };
    }

    const club = clubSummaryFromDoc(validClubDoc);
    if (!join) {
      return {
        writes: [],
        value: { ok: true, club },
      };
    }

    const coordPath = `clubs/${club.id}/coordinators/${verified.uid}`;
    const existingCoord = await fsGetDoc(ctx, coordPath, tx);
    const linkPath = coordinatorLinkPath(club.id, verifiedStudentHash);
    const existingLink = await fsGetDoc(ctx, linkPath, tx);
    const linked = getBool(existingLink, 'active');
    const sameDeviceMembership = !existingLink &&
      getBool(existingCoord, 'active') && isLegacyMember(existingCoord, verifiedStudentId);
    const membership = {
      active: true,
      studentHash: verifiedStudentHash,
      studentId: verifiedStudentId,
      membershipId: linked ? getString(existingLink, 'membershipId') : crypto.randomUUID(),
      joinedAt: getTimestamp(linked ? existingLink : (sameDeviceMembership ? existingCoord : null), 'joinedAt') ?? ctx.now,
      displayName: incomingDisplayName || getString(existingLink, 'displayName') ||
        (sameDeviceMembership ? getString(existingCoord, 'displayName') : ''),
      department: incomingDepartment || getString(existingLink, 'department') ||
        (sameDeviceMembership ? getString(existingCoord, 'department') : ''),
    };
    const writes = [
      writeSet(ctx, coordPath, membership),
      writeSet(ctx, linkPath, {
        ...membership, clubId: club.id, currentUid: verified.uid, updatedAt: ctx.now,
      }),
    ];

    return {
      writes,
      value: { ok: true, alreadyJoined: linked || sameDeviceMembership, club },
    };
  });

  if (!outcome.ok) {
    return json(outcome.body, outcome.status);
  }
  return json(outcome);
}

async function readOptionalJsonBody(request: Request): Promise<Record<string, unknown>> {
  const bytes = await readBodyWithLimit(request, MAX_JSON_BYTES);
  if (bytes.byteLength === 0) return {};
  try {
    const parsed: unknown = JSON.parse(new TextDecoder().decode(bytes));
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return {};
    return parsed as Record<string, unknown>;
  } catch {
    return {};
  }
}

async function requireCoordinatorStudent(
  request: Request, body: Record<string, unknown>, ctx: ResolvedContext,
): Promise<string> {
  const token = extractIumsToken(request, body);
  if (!token) {
    throw new HttpError(400, {
      error: 'Sign in to IUMS to link your coordinator access to your student account.',
      code: 'missing_iums_token',
    });
  }
  const identity = await ctx.verifyIumsToken(token);
  if (identity.status === 'invalid') {
    throw new HttpError(401, {
      error: 'Your IUMS session expired. Sign in again to sync your coordinator access.',
      code: 'iums_token_invalid',
    });
  }
  if (identity.status === 'unavailable') {
    throw new HttpError(503, {
      error: 'Could not verify AUST IUMS session right now',
      code: 'iums_unavailable',
    });
  }
  return identity.studentId;
}

function isLegacyMember(doc: FirestoreDoc | null, verifiedStudentId: string): boolean {
  const studentId = getString(doc, 'studentId').trim().toLowerCase();
  return studentId === '' || studentId === verifiedStudentId.trim().toLowerCase();
}

async function handleRecoverCoordinatorAccess(
  request: Request,
  env: Env,
  deps?: ClubHandlerDeps,
): Promise<Response> {
  const { verified, ctx } = await resolveAuthAndContext(request, env, deps, false);
  const secret = requireClubCodeSecret(env);
  const body = await readOptionalJsonBody(request);
  const studentId = await requireCoordinatorStudent(request, body, ctx);
  const studentHash = await hashCoordinatorStudent(secret, studentId);
  const displayName = typeof body.displayName === 'string' ? body.displayName.trim().slice(0, 80) : '';
  const department = typeof body.department === 'string' ? body.department.trim().slice(0, 48) : '';
  const clubDocs = await fsRunQuery(ctx, '', {
    from: [{ collectionId: 'clubs' }],
    where: equalityFilter('active', { booleanValue: true }),
  });
  const clubIds = clubDocs.map(doc => docIdFromName(doc.name));
  const pathsFor = (clubId: string) => ({
    linkPath: coordinatorLinkPath(clubId, studentHash),
    coordPath: 'clubs/' + clubId + '/coordinators/' + verified.uid,
  });
  const initialDocs = await fsBatchGet(ctx, clubIds.flatMap(id => Object.values(pathsFor(id))));
  const recoveredClubIds: string[] = [];
  const activeClubIds: string[] = [];

  for (const clubId of clubIds) {
    const { linkPath, coordPath } = pathsFor(clubId);
    const link = initialDocs.get(linkPath) ?? null;
    const coord = initialDocs.get(coordPath) ?? null;
    if (link && !getBool(link, 'active')) continue;
    if (link && getString(coord, 'studentHash') === studentHash && membershipMatches(coord, link)) {
      activeClubIds.push(clubId);
      continue;
    }
    // Historical client-supplied student IDs are only used with the original
    // Firebase session. Fresh IUMS proof can then establish the account link.
    if (!link && (!getBool(coord, 'active') || !isLegacyMember(coord, studentId))) continue;
    const result = await runTransaction(ctx, async tx => {
      const clubPath = 'clubs/' + clubId;
      const docs = await fsBatchGet(ctx, [clubPath, linkPath, coordPath], tx);
      const currentLink = docs.get(linkPath) ?? null;
      const currentCoord = docs.get(coordPath) ?? null;
      if (!getBool(docs.get(clubPath) ?? null, 'active') ||
          (currentLink && !getBool(currentLink, 'active')) ||
          (!currentLink && (!getBool(currentCoord, 'active') || !isLegacyMember(currentCoord, studentId)))) {
        return { writes: [], value: null };
      }
      const source = currentLink ?? currentCoord;
      const membership = {
        active: true,
        studentId,
        studentHash,
        membershipId: currentLink ? getString(currentLink, 'membershipId') : crypto.randomUUID(),
        joinedAt: getTimestamp(source, 'joinedAt') ?? ctx.now,
        displayName: getString(source, 'displayName') || displayName,
        department: getString(source, 'department') || department,
      };
      const writes = [writeSet(ctx, coordPath, membership)];
      if (!currentLink) {
        writes.push(writeSet(ctx, linkPath, {
          ...membership, clubId, currentUid: verified.uid, updatedAt: ctx.now,
        }));
      }
      return { writes, value: { recovered: !membershipMatches(currentCoord, currentLink) } };
    });
    if (!result) continue;
    activeClubIds.push(clubId);
    if (result.recovered) recoveredClubIds.push(clubId);
  }
  return json({ ok: true, recoveredClubIds, activeClubIds });
}


async function handleLeaveClub(
  request: Request,
  env: Env,
  deps?: ClubHandlerDeps,
): Promise<Response> {
  const { verified, ctx } = await resolveAuthAndContext(request, env, deps, false);
  const body = await readJsonBody(request);
  const clubId = validateClubId(body.clubId);
  const coordPath = `clubs/${clubId}/coordinators/${verified.uid}`;

  await runTransaction(ctx, async (tx) => {
    const existing = await fsGetDoc(ctx, coordPath, tx);
    if (!existing || !await hasCoordinatorAccess(ctx, clubId, existing, tx)) {
      return { writes: [], value: null };
    }
    return { writes: await revokeCoordinatorAccount(ctx, clubId, existing, tx), value: null };
  });

  return json({ ok: true });
}

async function handleGetMyClubs(
  request: Request,
  env: Env,
  deps?: ClubHandlerDeps,
): Promise<Response> {
  const { verified, ctx } = await resolveAuthAndContext(request, env, deps, false);
  const clubDocs = await fsRunQuery(ctx, '', {
    from: [{ collectionId: 'clubs' }],
    where: {
      fieldFilter: {
        field: { fieldPath: 'active' },
        op: 'EQUAL',
        value: { booleanValue: true },
      },
    },
  });

  if (clubDocs.length === 0) {
    return json({ ok: true, clubs: [] });
  }

  const coordPaths = clubDocs.map(
    (c) => `clubs/${docIdFromName(c.name)}/coordinators/${verified.uid}`,
  );
  const coordDocs = await fsBatchGet(ctx, coordPaths);
  const linkPaths = clubDocs.flatMap(doc => {
    const id = docIdFromName(doc.name);
    const hash = getString(coordDocs.get(`clubs/${id}/coordinators/${verified.uid}`) ?? null, 'studentHash');
    return hash ? [coordinatorLinkPath(id, hash)] : [];
  });
  const linkDocs = await fsBatchGet(ctx, linkPaths);

  const clubsOut: Array<ClubSummary & { joinedAt: string; posts: PostResponse[] }> = [];
  for (const clubDoc of clubDocs) {
    const club = clubSummaryFromDoc(clubDoc);
    const coord = coordDocs.get(`clubs/${club.id}/coordinators/${verified.uid}`) ?? null;
    const hash = getString(coord, 'studentHash');
    if (!coord || !membershipMatches(coord, linkDocs.get(coordinatorLinkPath(club.id, hash)) ?? null)) continue;

    const postDocs = await fsRunQuery(ctx, `clubs/${club.id}`, {
      from: [{ collectionId: 'posts' }],
      where: {
        fieldFilter: {
          field: { fieldPath: 'status' },
          op: 'EQUAL',
          value: { stringValue: 'active' },
        },
      },
      orderBy: [{ field: { fieldPath: 'createdAt' }, direction: 'DESCENDING' }],
      limit: MAX_POSTS_FEED,
    });

    const authorPaths = postDocs.map((p) => `clubPostAuthors/${docIdFromName(p.name)}`);
    const authorDocs = await fsBatchGet(ctx, authorPaths);
    const coordHash = getString(coord, 'studentHash');
    const posts = postDocs.map((p) => {
      const postId = docIdFromName(p.name);
      const authorDoc = authorDocs.get(`clubPostAuthors/${postId}`) ?? null;
      const mine =
        getString(authorDoc, 'uid') === verified.uid ||
        (coordHash !== '' && getString(authorDoc, 'studentHash') === coordHash);
      return postFromDoc(p, mine);
    });

    clubsOut.push({
      ...club,
      joinedAt: (getTimestamp(coord, 'joinedAt') ?? ctx.now).toISOString(),
      posts,
    });
  }

  return json({ ok: true, clubs: clubsOut });
}

async function handlePosterUpload(
  request: Request,
  env: Env,
  deps?: ClubHandlerDeps,
  admin = false,
): Promise<Response> {
  const { verified, ctx } = await resolveAuthAndContext(request, env, deps, admin);

  const contentTypeHeader = (request.headers.get('Content-Type') ?? '').toLowerCase();
  const url = new URL(request.url);
  let rawClubId: unknown = request.headers.get('X-Club-Id') ?? url.searchParams.get('clubId');
  let bytes: Uint8Array;

  if (contentTypeHeader.includes('multipart/form-data')) {
    const rawMultipart = await readBodyWithLimit(request, MAX_MULTIPART_BYTES);
    const parsedReq = new Request(request.url, {
      method: 'POST',
      headers: { 'Content-Type': request.headers.get('Content-Type') ?? '' },
      body: rawMultipart,
    });
    let formData: FormData;
    try {
      formData = await parsedReq.formData();
    } catch {
      throw new HttpError(400, { error: 'Invalid multipart form data' });
    }
    const formClubId = formData.get('clubId');
    if (typeof formClubId === 'string' && formClubId.trim()) {
      rawClubId = formClubId;
    }
    const file: unknown = formData.get('file');
    if (
      !file ||
      typeof file !== 'object' ||
      !('size' in file) ||
      !('arrayBuffer' in file) ||
      typeof file.size !== 'number' ||
      typeof file.arrayBuffer !== 'function'
    ) {
      throw new HttpError(400, { error: 'Missing poster file field' });
    }
    if (file.size === 0) {
      throw new HttpError(400, { error: 'Poster file is empty' });
    }
    if (file.size > MAX_POSTER_BYTES) {
      throw new HttpError(413, { error: 'Poster must be 2 MB or smaller' });
    }
    bytes = new Uint8Array(await (file.arrayBuffer() as Promise<ArrayBuffer>));
  } else {
    bytes = await readBodyWithLimit(request, MAX_POSTER_BYTES);
  }

  const clubId = validateClubId(rawClubId);
  if (bytes.byteLength === 0) {
    throw new HttpError(400, { error: 'Poster file is empty' });
  }
  if (bytes.byteLength > MAX_POSTER_BYTES) {
    throw new HttpError(413, { error: 'Poster must be 2 MB or smaller' });
  }

  const authDocs = await fsBatchGet(ctx, [
    `clubs/${clubId}`,
    `clubs/${clubId}/coordinators/${verified.uid}`,
  ]);
  const clubDoc = authDocs.get(`clubs/${clubId}`) ?? null;
  if (!clubDoc || !getBool(clubDoc, 'active')) {
    throw new HttpError(404, { error: 'Club not found' });
  }
  const coordDoc = authDocs.get(`clubs/${clubId}/coordinators/${verified.uid}`) ?? null;
  if (!admin && !await hasCoordinatorAccess(ctx, clubId, coordDoc)) {
    throw new HttpError(403, { error: 'You are not a coordinator of this club' });
  }

  const fmt = detectImageFormat(bytes);
  if (!fmt) {
    throw new HttpError(400, {
      error: 'Poster must be a valid JPEG, PNG, or WebP image',
    });
  }

  const posterId = crypto.randomUUID().replace(/-/g, '');
  const pathname = `club-posters/${clubId}/${posterId}.${fmt.ext}`;
  const uploaded = await storeClubMedia(ctx, pathname, bytes, fmt.mime);

  await runTransaction(ctx, async () => ({
    writes: [
      writeSet(ctx, `clubPosterUploads/${posterId}`, {
        clubId,
        uid: verified.uid,
        url: uploaded.url,
        contentType: fmt.mime,
        sizeBytes: bytes.byteLength,
        createdAt: ctx.now,
      }),
    ],
    value: null,
  }));

  return json({ ok: true, posterId, posterUrl: uploaded.url });
}

async function handleCreatePost(
  request: Request,
  env: Env,
  deps?: ClubHandlerDeps,
  admin = false,
): Promise<Response> {
  const { verified, ctx } = await resolveAuthAndContext(request, env, deps, admin);
  const body = await readJsonBody(request);
  rejectDirectPosterUrl(body);

  const clubId = validateClubId(body.clubId);
  const kind = body.kind;
  if (kind !== 'poster' && kind !== 'announcement') {
    throw new HttpError(400, { error: 'kind must be poster or announcement' });
  }
  const content = parsePostContent(body);
  const notify = body.notify !== false;
  const requestId = typeof body.requestId === 'string' ? body.requestId.trim() : '';
  if (!REQUEST_ID_RE.test(requestId)) {
    throw new HttpError(400, { error: 'Valid requestId (8..64 chars) is required' });
  }

  let posterId: string | null = null;
  if (kind === 'poster') {
    const rawPosterId = typeof body.posterId === 'string' ? body.posterId.trim() : '';
    if (!POST_ID_RE.test(rawPosterId)) {
      throw new HttpError(400, { error: 'Valid posterId is required for poster posts' });
    }
    posterId = rawPosterId;
  } else if (body.posterId !== undefined && body.posterId !== null && body.posterId !== '') {
    const rawPosterId = typeof body.posterId === 'string' ? body.posterId.trim() : '';
    if (!POST_ID_RE.test(rawPosterId)) {
      throw new HttpError(400, { error: 'Invalid posterId' });
    }
    posterId = rawPosterId;
  }

  const utcDay = ctx.now.toISOString().slice(0, 10);
  const requestPath = `clubPostRequests/${verified.uid}_${requestId}`;
  const clubPath = `clubs/${clubId}`;
  const coordPath = `clubs/${clubId}/coordinators/${verified.uid}`;
  const countPath = `clubDailyPostCounts/${clubId}_${utcDay}`;
  const uploadPath = posterId ? `clubPosterUploads/${posterId}` : null;

  const result = await runTransaction<{
    deduplicated: boolean;
    existingClubId?: string;
    existingPostId?: string;
    clubName: string;
    post?: PostResponse;
  }>(ctx, async (tx) => {
    const paths = [requestPath, clubPath, coordPath, countPath];
    if (uploadPath) paths.push(uploadPath);
    const docs = await fsBatchGet(ctx, paths, tx);

    const existingReq = docs.get(requestPath) ?? null;
    if (existingReq) {
      return {
        writes: [],
        value: {
          deduplicated: true,
          existingClubId: getString(existingReq, 'clubId'),
          existingPostId: getString(existingReq, 'postId'),
          clubName: '',
        },
      };
    }

    const clubDoc = docs.get(clubPath) ?? null;
    if (!clubDoc || !getBool(clubDoc, 'active')) {
      throw new HttpError(404, { error: 'Club not found' });
    }
    const coordDoc = docs.get(coordPath) ?? null;
    if (!admin && !await hasCoordinatorAccess(ctx, clubId, coordDoc, tx)) {
      throw new HttpError(403, { error: 'You are not a coordinator of this club' });
    }

    const countDoc = docs.get(countPath) ?? null;
    const prevCount = getInt(countDoc, 'count');
    if (prevCount >= MAX_POSTS_PER_CLUB_PER_DAY) {
      throw new HttpError(429, { error: 'Daily post limit reached for this club (10/day)' });
    }

    let posterUrl: string | null = null;
    if (uploadPath) {
      const uploadDoc = docs.get(uploadPath) ?? null;
      if (!uploadDoc) {
        throw new HttpError(400, { error: 'Poster upload not found' });
      }
      if (getString(uploadDoc, 'clubId') !== clubId) {
        throw new HttpError(400, { error: 'Poster was not uploaded for this club' });
      }
      const candidateUrl = getString(uploadDoc, 'url');
      if (!isValidPublicPosterUrl(candidateUrl, ctx.origin)) {
        throw new HttpError(400, { error: 'Stored poster URL is invalid' });
      }
      posterUrl = candidateUrl;
    }

    const postId = crypto.randomUUID().replace(/-/g, '');
    const postPath = `clubs/${clubId}/posts/${postId}`;
    const postData: Record<string, unknown> = {
      clubId,
      kind,
      title: content.title,
      details: content.details,
      eventAt: content.eventAt,
      hasTime: content.hasTime,
      place: content.place,
      posterUrl,
      createdAt: ctx.now,
      updatedAt: ctx.now,
      status: 'active',
    };

    const postResponse: PostResponse = {
      id: postId,
      clubId,
      kind,
      title: content.title,
      details: content.details,
      eventAt: content.eventAt ? content.eventAt.toISOString() : null,
      hasTime: content.hasTime,
      place: content.place,
      posterUrl,
      createdAt: ctx.now.toISOString(),
      updatedAt: ctx.now.toISOString(),
      status: 'active',
      mine: true,
    };

    const coordStudentHash = getString(coordDoc, 'studentHash');
    return {
      writes: [
        writeSet(ctx, postPath, postData),
        writeSet(ctx, `clubPostAuthors/${postId}`, {
          uid: verified.uid,
          clubId,
          ...(coordStudentHash ? { studentHash: coordStudentHash } : {}),
          createdAt: ctx.now,
        }),
        writeSet(ctx, requestPath, {
          clubId,
          postId,
          uid: verified.uid,
          createdAt: ctx.now,
        }),
        writeSet(ctx, countPath, {
          clubId,
          day: utcDay,
          count: prevCount + 1,
          updatedAt: ctx.now,
        }),
        ...(admin ? [writeAdminAudit(ctx, verified.uid, 'club.post_create', postPath)] : []),
      ],
      value: {
        deduplicated: false,
        clubName: getString(clubDoc, 'name') || clubId.toUpperCase(),
        post: postResponse,
      },
    };
  });

  if (result.deduplicated) {
    let existingPost: PostResponse | null = null;
    if (result.existingClubId && result.existingPostId) {
      const doc = await fsGetDoc(
        ctx,
        `clubs/${result.existingClubId}/posts/${result.existingPostId}`,
      );
      if (doc) existingPost = postFromDoc(doc, true);
    }
    return json({ ok: true, deduplicated: true, notified: false, post: existingPost });
  }

  let notified = false;
  if (notify && result.post) {
    const fcmTitle = `${result.clubName}: ${content.title}`;
    const fcmBody = buildFcmBody(content);
    try {
      await ctx.sendFcm(env, {
        topic: `club_${clubId}`,
        title: fcmTitle,
        body: fcmBody,
        data: {
          type: 'club_post',
          clubId,
          postId: result.post.id,
          title: fcmTitle,
          body: fcmBody,
        },
      });
      notified = true;
    } catch (err) {
      console.error('Club post FCM send failed', err);
      notified = false;
    }
  }

  return json({ ok: true, deduplicated: false, notified, post: result.post });
}

async function handleUpdatePost(
  request: Request,
  env: Env,
  deps?: ClubHandlerDeps,
  admin = false,
): Promise<Response> {
  const { verified, ctx } = await resolveAuthAndContext(request, env, deps, admin);
  const body = await readJsonBody(request);
  rejectDirectPosterUrl(body);

  const clubId = validateClubId(body.clubId);
  const postId = validatePostId(body.postId);
  const content = parsePostContent(body);

  let posterId: string | null = null;
  if (body.posterId !== undefined && body.posterId !== null && body.posterId !== '') {
    const rawPosterId = typeof body.posterId === 'string' ? body.posterId.trim() : '';
    if (!POST_ID_RE.test(rawPosterId)) {
      throw new HttpError(400, { error: 'Invalid posterId' });
    }
    posterId = rawPosterId;
  }

  const coordPath = `clubs/${clubId}/coordinators/${verified.uid}`;
  const postPath = `clubs/${clubId}/posts/${postId}`;
  const uploadPath = posterId ? `clubPosterUploads/${posterId}` : null;

  const updatedPost = await runTransaction<PostResponse>(ctx, async (tx) => {
    const clubPath = `clubs/${clubId}`;
    const paths = [clubPath, coordPath, postPath];
    if (uploadPath) paths.push(uploadPath);
    const docs = await fsBatchGet(ctx, paths, tx);

    const club = docs.get(clubPath) ?? null;
    if (!getBool(club, 'active')) throw new HttpError(404, { error: 'Club not found' });
    const coordDoc = docs.get(coordPath) ?? null;
    if (!admin && !await hasCoordinatorAccess(ctx, clubId, coordDoc, tx)) {
      throw new HttpError(403, { error: 'You are not a coordinator of this club' });
    }

    const postDoc = docs.get(postPath) ?? null;
    if (!postDoc) {
      throw new HttpError(404, { error: 'Post not found' });
    }
    if (getString(postDoc, 'status') !== 'active') {
      throw new HttpError(409, { error: 'This post was already removed' });
    }

    const kind = getString(postDoc, 'kind') === 'poster' ? 'poster' : 'announcement';
    const removePoster = body.removePoster === true;
    let posterUrl = getNullableString(postDoc, 'posterUrl');
    if (uploadPath) {
      const uploadDoc = docs.get(uploadPath) ?? null;
      if (!uploadDoc) {
        throw new HttpError(400, { error: 'Poster upload not found' });
      }
      if (getString(uploadDoc, 'clubId') !== clubId) {
        throw new HttpError(400, { error: 'Poster was not uploaded for this club' });
      }
      const candidateUrl = getString(uploadDoc, 'url');
      if (!isValidPublicPosterUrl(candidateUrl, ctx.origin)) {
        throw new HttpError(400, { error: 'Stored poster URL is invalid' });
      }
      posterUrl = candidateUrl;
    } else if (removePoster) {
      if (kind === 'poster') {
        throw new HttpError(400, { error: 'Poster posts must keep a poster image' });
      }
      posterUrl = null;
    }

    const createdAt = getTimestamp(postDoc, 'createdAt') ?? ctx.now;
    const nextData: Record<string, unknown> = {
      clubId,
      kind,
      title: content.title,
      details: content.details,
      eventAt: content.eventAt,
      hasTime: content.hasTime,
      place: content.place,
      posterUrl,
      createdAt,
      updatedAt: ctx.now,
      status: 'active',
    };

    return {
      writes: [
        writeSet(ctx, postPath, nextData),
        ...(admin ? [writeAdminAudit(ctx, verified.uid, 'club.post_edit', postPath)] : []),
      ],
      value: {
        id: postId,
        clubId,
        kind,
        title: content.title,
        details: content.details,
        eventAt: content.eventAt ? content.eventAt.toISOString() : null,
        hasTime: content.hasTime,
        place: content.place,
        posterUrl,
        createdAt: createdAt.toISOString(),
        updatedAt: ctx.now.toISOString(),
        status: 'active',
      },
    };
  });

  return json({ ok: true, post: updatedPost });
}

async function handleRemovePost(
  request: Request,
  env: Env,
  deps?: ClubHandlerDeps,
): Promise<Response> {
  const { verified, ctx } = await resolveAuthAndContext(request, env, deps, false);
  const body = await readJsonBody(request);
  const clubId = validateClubId(body.clubId);
  const postId = validatePostId(body.postId);

  const coordPath = `clubs/${clubId}/coordinators/${verified.uid}`;
  const postPath = `clubs/${clubId}/posts/${postId}`;

  const isAdminCaller =
    verified.signInProvider !== 'anonymous' && (await isAdminUserInFs(ctx, verified.uid));

  await runTransaction(ctx, async (tx) => {
    const docs = await fsBatchGet(ctx, [coordPath, postPath], tx);
    const coordDoc = docs.get(coordPath) ?? null;
    const isCoordCaller = await hasCoordinatorAccess(ctx, clubId, coordDoc, tx);
    if (!isCoordCaller && !isAdminCaller) {
      throw new HttpError(403, { error: 'Not authorized to remove this post' });
    }

    const postDoc = docs.get(postPath) ?? null;
    if (!postDoc) {
      throw new HttpError(404, { error: 'Post not found' });
    }
    if (getString(postDoc, 'status') === 'removed') {
      return { writes: [], value: null };
    }

    const nextData: Record<string, unknown> = {
      clubId: getString(postDoc, 'clubId') || clubId,
      kind: getString(postDoc, 'kind') === 'poster' ? 'poster' : 'announcement',
      title: getString(postDoc, 'title'),
      details: getString(postDoc, 'details'),
      eventAt: getTimestamp(postDoc, 'eventAt'),
      hasTime: getBool(postDoc, 'hasTime'),
      place: getString(postDoc, 'place'),
      posterUrl: getNullableString(postDoc, 'posterUrl'),
      createdAt: getTimestamp(postDoc, 'createdAt') ?? ctx.now,
      updatedAt: ctx.now,
      status: 'removed',
    };

    return {
      writes: [
        writeSet(ctx, postPath, nextData),
        ...(isAdminCaller ? [writeAdminAudit(ctx, verified.uid, 'club.post_remove', postPath)] : []),
      ],
      value: null,
    };
  });

  return json({ ok: true });
}

async function handleAdminGenerateCode(
  request: Request,
  env: Env,
  deps?: ClubHandlerDeps,
): Promise<Response> {
  const { verified, ctx } = await resolveAuthAndContext(request, env, deps, true);
  const secret = requireClubCodeSecret(env);
  const body = await readJsonBody(request);
  const clubId = validateClubId(body.clubId);

  const newCode = generateClubCode();
  const newHash = await hashClubCode(secret, newCode);
  const codeEncrypted = await encryptClubCode(secret, newCode);

  await runTransaction(ctx, async (tx) => {
    const clubDoc = await fsGetDoc(ctx, `clubs/${clubId}`, tx);
    if (!clubDoc || !getBool(clubDoc, 'active')) {
      throw new HttpError(404, { error: 'Club not found' });
    }

    const activeCodes = await fsRunQuery(
      ctx,
      '',
      {
        from: [{ collectionId: 'clubCodes' }],
        where: {
          compositeFilter: {
            op: 'AND',
            filters: [
              {
                fieldFilter: {
                  field: { fieldPath: 'clubId' },
                  op: 'EQUAL',
                  value: { stringValue: clubId },
                },
              },
              {
                fieldFilter: {
                  field: { fieldPath: 'active' },
                  op: 'EQUAL',
                  value: { booleanValue: true },
                },
              },
            ],
          },
        },
      },
      tx,
    );

    const writes: Array<Record<string, unknown>> = [];
    for (const oldDoc of activeCodes) {
      const oldHash = docIdFromName(oldDoc.name);
      writes.push(
        writeSet(ctx, `clubCodes/${oldHash}`, {
          clubId,
          active: false,
          createdAt: getTimestamp(oldDoc, 'createdAt') ?? ctx.now,
        }),
      );
    }
    writes.push(
      writeSet(ctx, `clubCodes/${newHash}`, {
        clubId,
        active: true,
        codeEncrypted,
        createdAt: ctx.now,
      }),
    );

    writes.push(writeAdminAudit(ctx, verified.uid, 'club.code_rotate', 'clubs/' + clubId));
    return { writes, value: null };
  });

  return json({
    ok: true,
    clubId,
    code: newCode,
    createdAt: ctx.now.toISOString(),
  });
}

async function handleAdminGetActiveCode(
  request: Request,
  env: Env,
  deps?: ClubHandlerDeps,
): Promise<Response> {
  const { ctx } = await resolveAuthAndContext(request, env, deps, true);
  const url = new URL(request.url);
  const clubId = validateClubId(url.searchParams.get('clubId'));

  const clubDoc = await fsGetDoc(ctx, `clubs/${clubId}`);
  if (!clubDoc || !getBool(clubDoc, 'active')) {
    throw new HttpError(404, { error: 'Club not found' });
  }

  const activeCodes = await fsRunQuery(ctx, '', {
    from: [{ collectionId: 'clubCodes' }],
    where: {
      compositeFilter: {
        op: 'AND',
        filters: [
          {
            fieldFilter: {
              field: { fieldPath: 'clubId' },
              op: 'EQUAL',
              value: { stringValue: clubId },
            },
          },
          {
            fieldFilter: {
              field: { fieldPath: 'active' },
              op: 'EQUAL',
              value: { booleanValue: true },
            },
          },
        ],
      },
    },
  });

  if (activeCodes.length === 0) {
    return json({
      ok: true,
      clubId,
      code: null,
      hasLegacyCode: false,
      createdAt: null,
    });
  }

  activeCodes.sort((a, b) => {
    const ta = getTimestamp(a, 'createdAt')?.getTime() ?? 0;
    const tb = getTimestamp(b, 'createdAt')?.getTime() ?? 0;
    return tb - ta;
  });
  const newest = activeCodes[0];
  const createdAtIso = getNullableTimestampIso(newest, 'createdAt');
  const encrypted = getString(newest, 'codeEncrypted');
  if (encrypted) {
    const secret = requireClubCodeSecret(env);
    const decrypted = await decryptClubCode(secret, encrypted);
    if (decrypted) {
      return json({
        ok: true,
        clubId,
        code: decrypted,
        hasLegacyCode: false,
        createdAt: createdAtIso,
      });
    }
  }

  return json({
    ok: true,
    clubId,
    code: null,
    hasLegacyCode: true,
    createdAt: createdAtIso,
  });
}

async function handleAdminUploadClubLogo(
  request: Request,
  env: Env,
  deps?: ClubHandlerDeps,
): Promise<Response> {
  const { verified, ctx } = await resolveAuthAndContext(request, env, deps, true);
  const contentTypeHeader = (request.headers.get('Content-Type') ?? '').toLowerCase();
  const url = new URL(request.url);
  let rawClubId: unknown = request.headers.get('X-Club-Id') ?? url.searchParams.get('clubId');
  let bytes: Uint8Array;

  if (contentTypeHeader.includes('multipart/form-data')) {
    const rawMultipart = await readBodyWithLimit(request, MAX_LOGO_MULTIPART_BYTES);
    const parsedReq = new Request(request.url, {
      method: 'POST',
      headers: { 'Content-Type': request.headers.get('Content-Type') ?? '' },
      body: rawMultipart,
    });
    let formData: FormData;
    try {
      formData = await parsedReq.formData();
    } catch {
      throw new HttpError(400, { error: 'Invalid multipart form data' });
    }
    const formClubId = formData.get('clubId');
    if (typeof formClubId === 'string' && formClubId.trim()) {
      rawClubId = formClubId;
    }
    const file: unknown = formData.get('file');
    if (
      !file ||
      typeof file !== 'object' ||
      !('size' in file) ||
      !('arrayBuffer' in file) ||
      typeof file.size !== 'number' ||
      typeof file.arrayBuffer !== 'function'
    ) {
      throw new HttpError(400, { error: 'Missing logo file field' });
    }
    if (file.size === 0) {
      throw new HttpError(400, { error: 'Logo file is empty' });
    }
    if (file.size > MAX_LOGO_BYTES) {
      throw new HttpError(413, { error: 'Club logo must be 512 KB or smaller' });
    }
    bytes = new Uint8Array(await (file.arrayBuffer() as Promise<ArrayBuffer>));
  } else {
    bytes = await readBodyWithLimit(request, MAX_LOGO_BYTES);
  }

  if (bytes.byteLength === 0) {
    throw new HttpError(400, { error: 'Logo file is empty' });
  }
  if (bytes.byteLength > MAX_LOGO_BYTES) {
    throw new HttpError(413, { error: 'Club logo must be 512 KB or smaller' });
  }

  const fmt = detectImageFormat(bytes);
  if (!fmt) {
    throw new HttpError(400, {
      error: 'Club logo must be a valid JPEG, PNG, or WebP image',
    });
  }

  const cleanClubId = typeof rawClubId === 'string' ? rawClubId.trim().toLowerCase() : '';
  const slug = cleanClubId && CLUB_ID_RE.test(cleanClubId) ? cleanClubId : 'new';
  const logoId = crypto.randomUUID().replace(/-/g, '');
  const pathname = `club-logos/${slug}/${logoId}.${fmt.ext}`;
  const uploaded = await storeClubMedia(ctx, pathname, bytes, fmt.mime);

  await runTransaction(ctx, async () => ({
    writes: [
      writeSet(ctx, `clubLogoUploads/${logoId}`, {
        uid: verified.uid,
        url: uploaded.url,
        contentType: fmt.mime,
        sizeBytes: bytes.byteLength,
        createdAt: ctx.now,
      }),
    ],
    value: null,
  }));

  return json({
    ok: true,
    logoId,
    logoUrl: uploaded.url,
    sizeBytes: bytes.byteLength,
  });
}

const DEFAULT_CLUBS: ReadonlyArray<Omit<ClubSummary, 'followerCount' | 'logoUrl' | 'defaultDepartments'>> = [
  {
    id: 'austpic',
    name: 'AUSTPIC',
    fullName: 'AUST Programming and Informatics Club',
    color: '#2456E6',
    icon: 'austpic-code',
  },
  {
    id: 'austidc',
    name: 'AUSTIDC',
    fullName: 'AUST Innovation and Design Club',
    color: '#6B2149',
    icon: 'austidc-bulb',
  },
  {
    id: 'austrc',
    name: 'AUSTRC',
    fullName: 'AUST Robotics Club',
    color: '#0B6B74',
    icon: 'austrc-robot',
  },
];

function slugifyClubId(name: string): string {
  return name
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '')
    .slice(0, 24);
}

function validateClubFields(body: Record<string, unknown>, { requireIcon }: { requireIcon: boolean }) {
  const name = typeof body.name === 'string' ? body.name.trim() : '';
  if (name.length < 2 || name.length > 40) {
    throw new HttpError(400, { error: 'Club name must be 2 to 40 characters' });
  }
  const rawDesc =
    typeof body.description === 'string'
      ? body.description
      : typeof body.fullName === 'string'
        ? body.fullName
        : '';
  const description = rawDesc.trim();
  if (description.length > 160) {
    throw new HttpError(400, { error: 'Description must be 160 characters or fewer' });
  }
  const rawIcon = typeof body.icon === 'string' ? body.icon.trim() : '';
  const icon = rawIcon || (requireIcon ? '' : 'flag');
  if (!ALLOWED_CLUB_ICONS.has(icon)) {
    throw new HttpError(400, { error: 'Selected club icon is invalid' });
  }
  const rawColor = typeof body.color === 'string' ? body.color.trim() : '';
  const color = rawColor || '#0F7039';
  if (!HEX_COLOR_RE.test(color)) {
    throw new HttpError(400, { error: 'Color must be a #RRGGBB hex value' });
  }
  return { name, description, icon, color: color.toUpperCase() };
}

function parseOptionalDepartments(raw: unknown): string[] | undefined {
  if (raw === undefined) return undefined;
  if (!Array.isArray(raw)) {
    throw new HttpError(400, { error: 'defaultDepartments must be an array' });
  }
  const set = new Set<string>();
  for (const item of raw) {
    if (typeof item !== 'string') {
      throw new HttpError(400, { error: 'defaultDepartments entries must be strings' });
    }
    const clean = item.trim().toLowerCase();
    if (!ALLOWED_DEPARTMENT_SET.has(clean)) {
      throw new HttpError(400, { error: `Unknown department: ${clean}` });
    }
    set.add(clean);
  }
  return ALLOWED_DEPARTMENTS.filter((d) => set.has(d));
}

function buildClubDocFields(
  doc: FirestoreDoc,
  overrides: Record<string, unknown>,
  now: Date,
): Record<string, unknown> {
  const createdAt = getTimestamp(doc, 'createdAt');
  const existingDepts = getNullableStringArray(doc, 'defaultDepartments');
  const fields: Record<string, unknown> = {
    name: getString(doc, 'name'),
    fullName: getString(doc, 'fullName'),
    color: getString(doc, 'color') || '#0F7039',
    icon: getString(doc, 'icon') || 'flag',
    logoUrl: getNullableString(doc, 'logoUrl'),
    active: getBool(doc, 'active'),
    followerCount: Math.max(0, getInt(doc, 'followerCount')),
    ...(existingDepts !== null ? { defaultDepartments: existingDepts } : {}),
    updatedAt: now,
    ...overrides,
  };
  if (createdAt) {
    fields.createdAt = createdAt;
  }
  return fields;
}

async function handleFollowSync(
  request: Request,
  env: Env,
  deps?: ClubHandlerDeps,
): Promise<Response> {
  const { verified, ctx } = await resolveAuthAndContext(request, env, deps, false);
  const body = await readJsonBody(request);
  if (!Array.isArray(body.followedClubIds)) {
    throw new HttpError(400, { error: 'followedClubIds must be an array' });
  }
  const nextSet = new Set<string>();
  for (const raw of body.followedClubIds.slice(0, MAX_FOLLOWED_CLUBS_SYNC)) {
    if (typeof raw !== 'string') continue;
    const clean = raw.trim().toLowerCase();
    if (CLUB_ID_RE.test(clean)) nextSet.add(clean);
  }

  const followPath = `clubFollowers/${verified.uid}`;
  const changed = await runTransaction<boolean>(ctx, async (tx) => {
    const followDoc = await fsGetDoc(ctx, followPath, tx);
    const prevCsv = getString(followDoc, 'clubIdsCsv');
    const prevSet = new Set<string>(
      prevCsv
        ? prevCsv
            .split(',')
            .map((s) => s.trim().toLowerCase())
            .filter((s) => CLUB_ID_RE.test(s))
        : [],
    );

    const added: string[] = [];
    const removed: string[] = [];
    for (const id of nextSet) {
      if (!prevSet.has(id)) added.push(id);
    }
    for (const id of prevSet) {
      if (!nextSet.has(id)) removed.push(id);
    }
    if (added.length === 0 && removed.length === 0) {
      return { writes: [], value: false };
    }

    const clubPaths = [...added, ...removed].map((id) => `clubs/${id}`);
    const clubDocs = await fsBatchGet(ctx, clubPaths, tx);
    const writes: Array<Record<string, unknown>> = [];

    for (const id of added) {
      const doc = clubDocs.get(`clubs/${id}`) ?? null;
      if (!doc || !getBool(doc, 'active')) continue;
      const nextCount = Math.max(0, getInt(doc, 'followerCount')) + 1;
      writes.push(
        writeSet(ctx, `clubs/${id}`, buildClubDocFields(doc, { followerCount: nextCount }, ctx.now)),
      );
    }
    for (const id of removed) {
      const doc = clubDocs.get(`clubs/${id}`) ?? null;
      if (!doc) continue;
      const nextCount = Math.max(0, getInt(doc, 'followerCount') - 1);
      writes.push(
        writeSet(ctx, `clubs/${id}`, buildClubDocFields(doc, { followerCount: nextCount }, ctx.now)),
      );
    }

    writes.push(
      writeSet(ctx, followPath, {
        clubIdsCsv: [...nextSet].sort().join(','),
        updatedAt: ctx.now,
      }),
    );

    return { writes, value: true };
  });

  return json({ ok: true, changed });
}

async function handleAdminCreateClub(
  request: Request,
  env: Env,
  deps?: ClubHandlerDeps,
): Promise<Response> {
  const { ctx } = await resolveAuthAndContext(request, env, deps, true);
  const body = await readJsonBody(request);
  if ('logoUrl' in body && body.logoUrl !== null && body.logoUrl !== undefined && String(body.logoUrl).trim().length > 0) {
    throw new HttpError(400, {
      error: 'Direct logoUrl is not accepted. Upload logo via /admin/club/logo/upload first.',
    });
  }
  const { name, description, icon, color } = validateClubFields(body, { requireIcon: false });
  const parsedDepts = parseOptionalDepartments(body.defaultDepartments) ?? [];
  const rawClubId =
    typeof body.clubId === 'string' && body.clubId.trim()
      ? body.clubId.trim().toLowerCase()
      : slugifyClubId(name);
  if (!CLUB_ID_RE.test(rawClubId)) {
    throw new HttpError(400, { error: 'Club name must contain at least 2 letters or digits' });
  }
  let logoId: string | null = null;
  if (body.logoId !== undefined && body.logoId !== null && body.logoId !== '') {
    const rawLogoId = typeof body.logoId === 'string' ? body.logoId.trim() : '';
    if (!POST_ID_RE.test(rawLogoId)) {
      throw new HttpError(400, { error: 'Invalid logoId' });
    }
    logoId = rawLogoId;
  }
  const generateCode = body.generateCode === true;
  let newCode: string | null = null;
  let newHash: string | null = null;
  let codeEncrypted: string | null = null;
  if (generateCode) {
    const secret = requireClubCodeSecret(env);
    newCode = generateClubCode();
    newHash = await hashClubCode(secret, newCode);
    codeEncrypted = await encryptClubCode(secret, newCode);
  }

  const club = await runTransaction<ClubSummary>(ctx, async (tx) => {
    const paths = [`clubs/${rawClubId}`];
    if (logoId) paths.push(`clubLogoUploads/${logoId}`);
    const docs = await fsBatchGet(ctx, paths, tx);
    const existing = docs.get(`clubs/${rawClubId}`) ?? null;
    if (existing && getBool(existing, 'active')) {
      throw new HttpError(409, { error: 'A club with this ID already exists' });
    }
    let logoUrl: string | null = null;
    if (logoId) {
      const uploadDoc = docs.get(`clubLogoUploads/${logoId}`) ?? null;
      if (!uploadDoc) {
        throw new HttpError(400, { error: 'Logo upload not found' });
      }
      const candidateUrl = getString(uploadDoc, 'url');
      if (!isValidPublicPosterUrl(candidateUrl, ctx.origin)) {
        throw new HttpError(400, { error: 'Stored logo URL is invalid' });
      }
      logoUrl = candidateUrl;
    }
    const writes: Array<Record<string, unknown>> = [
      writeSet(ctx, `clubs/${rawClubId}`, {
        name,
        fullName: description,
        color,
        icon,
        logoUrl,
        defaultDepartments: parsedDepts,
        active: true,
        followerCount: 0,
        createdAt: ctx.now,
        updatedAt: ctx.now,
      }),
    ];
    if (newHash && codeEncrypted) {
      writes.push(
        writeSet(ctx, `clubCodes/${newHash}`, {
          clubId: rawClubId,
          active: true,
          codeEncrypted,
          createdAt: ctx.now,
        }),
      );
    }
    return {
      writes,
      value: {
        id: rawClubId,
        name,
        fullName: description,
        color,
        icon,
        logoUrl,
        followerCount: 0,
        defaultDepartments: parsedDepts,
      },
    };
  });

  return json({
    ok: true,
    club,
    ...(newCode ? { code: newCode, codeCreatedAt: ctx.now.toISOString() } : {}),
  });
}

async function handleAdminUpdateClub(
  request: Request,
  env: Env,
  deps?: ClubHandlerDeps,
): Promise<Response> {
  const { ctx } = await resolveAuthAndContext(request, env, deps, true);
  const body = await readJsonBody(request);
  if ('logoUrl' in body && body.logoUrl !== null && body.logoUrl !== undefined && String(body.logoUrl).trim().length > 0) {
    throw new HttpError(400, {
      error: 'Direct logoUrl is not accepted. Upload logo via /admin/club/logo/upload first.',
    });
  }
  const clubId = validateClubId(body.clubId);
  const { name, description, icon, color } = validateClubFields(body, { requireIcon: true });
  const parsedDepts = parseOptionalDepartments(body.defaultDepartments);
  const clearLogo = body.clearLogo === true;
  let logoId: string | null = null;
  if (body.logoId !== undefined && body.logoId !== null && body.logoId !== '') {
    const rawLogoId = typeof body.logoId === 'string' ? body.logoId.trim() : '';
    if (!POST_ID_RE.test(rawLogoId)) {
      throw new HttpError(400, { error: 'Invalid logoId' });
    }
    logoId = rawLogoId;
  }

  const club = await runTransaction<ClubSummary>(ctx, async (tx) => {
    const paths = [`clubs/${clubId}`];
    if (logoId) paths.push(`clubLogoUploads/${logoId}`);
    const docs = await fsBatchGet(ctx, paths, tx);
    const existing = docs.get(`clubs/${clubId}`) ?? null;
    if (!existing || !getBool(existing, 'active')) {
      throw new HttpError(404, { error: 'Club not found' });
    }
    let logoUrl = getNullableString(existing, 'logoUrl');
    if (logoId) {
      const uploadDoc = docs.get(`clubLogoUploads/${logoId}`) ?? null;
      if (!uploadDoc) {
        throw new HttpError(400, { error: 'Logo upload not found' });
      }
      const candidateUrl = getString(uploadDoc, 'url');
      if (!isValidPublicPosterUrl(candidateUrl, ctx.origin)) {
        throw new HttpError(400, { error: 'Stored logo URL is invalid' });
      }
      logoUrl = candidateUrl;
    } else if (clearLogo) {
      logoUrl = null;
    }
    const followerCount = Math.max(0, getInt(existing, 'followerCount'));
    const nextDepts =
      parsedDepts !== undefined
        ? parsedDepts
        : getNullableStringArray(existing, 'defaultDepartments');
    return {
      writes: [
        writeSet(
          ctx,
          `clubs/${clubId}`,
          buildClubDocFields(
            existing,
            {
              name,
              fullName: description,
              icon,
              color,
              logoUrl,
              active: true,
              followerCount,
              ...(nextDepts !== null ? { defaultDepartments: nextDepts } : {}),
            },
            ctx.now,
          ),
        ),
      ],
      value: {
        id: clubId,
        name,
        fullName: description,
        color,
        icon,
        logoUrl,
        followerCount,
        defaultDepartments: nextDepts,
      },
    };
  });

  return json({ ok: true, club });
}

async function handleAdminResolveFeedback(
  request: Request, env: Env, deps?: ClubHandlerDeps,
): Promise<Response> {
  const { verified, ctx } = await resolveAuthAndContext(request, env, deps, true);
  const body = await readJsonBody(request);
  const id = validatePostId(body.id);
  if (typeof body.resolved !== 'boolean') {
    throw new HttpError(400, { error: 'resolved must be a boolean' });
  }
  const path = 'feedback/' + id;
  const status = body.resolved ? 'resolved' : 'open';
  await runTransaction(ctx, async (tx) => {
    const doc = await fsGetDoc(ctx, path, tx);
    if (!doc) throw new HttpError(404, { error: 'Feedback not found' });
    if (getString(doc, 'status') === status) return { writes: [], value: null };
    return {
      writes: [
        updateFields(doc, { status, updatedAt: ctx.now }),
        writeAdminAudit(ctx, verified.uid, 'feedback.' + status, path),
      ],
      value: null,
    };
  });
  return json({ ok: true });
}

async function handleAdminModerateQuiz(
  request: Request,
  env: Env,
  action: 'clear-reports' | 'delete' | 'move',
  deps?: ClubHandlerDeps,
): Promise<Response> {
  const { verified, ctx } = await resolveAuthAndContext(request, env, deps, true);
  const body = await readJsonBody(request);
  const section = typeof body.sectionKey === 'string' ? body.sectionKey.trim() : '';
  const quizId = typeof body.quizId === 'string' ? body.quizId.trim() : '';
  const target = typeof body.targetSectionKey === 'string' ? body.targetSectionKey.trim() : '';
  const sectionPattern = /^[a-z0-9_-]{5,40}$/;
  if (!sectionPattern.test(section) || !POST_ID_RE.test(quizId) ||
      (action === 'move' && (!sectionPattern.test(target) || target === section))) {
    throw new HttpError(400, { error: 'Invalid quiz or section' });
  }

  const path = `sections/${section}/quizzes/${quizId}`;
  const targetPath = `sections/${target}/quizzes/${quizId}`;
  const ownerPath = `quizOwners/${quizId}`;
  await runTransaction(ctx, async (tx) => {
    const paths = ['admins/' + verified.uid, path];
    if (action === 'move') paths.push(targetPath, ownerPath);
    if (action === 'delete') paths.push(ownerPath);
    const docs = await fsBatchGet(ctx, paths, tx);
    if (!getBool(docs.get(paths[0]) ?? null, 'active')) {
      throw new HttpError(403, { error: 'Admin access required' });
    }
    const quiz = docs.get(path);
    if (!quiz?.fields) {
      if (action === 'move' && docs.get(targetPath)) {
        return { writes: [], value: undefined };
      }
      if (action === 'delete') return { writes: [], value: undefined };
      throw new HttpError(404, { error: 'Quiz not found' });
    }
    if (action === 'move') {
      if ((getTimestamp(quiz, 'dateTime')?.getTime() ?? 0) <= ctx.now.getTime()) {
        throw new HttpError(409, { error: 'Only upcoming quizzes can be moved' });
      }
      if (docs.get(targetPath)) {
        throw new HttpError(409, { error: 'The target section already has this quiz' });
      }
    }

    const reports = await fsRunQuery(ctx, path, {
      from: [{ collectionId: 'reports' }],
      limit: 451,
    }, tx);
    if (reports.length > 450) {
      throw new HttpError(409, { error: 'Too many reports to change this quiz atomically' });
    }

    const writes: Array<Record<string, unknown>> = reports.map((doc) => ({ delete: doc.name }));
    const zeroReports = { integerValue: '0' };
    if (action === 'clear-reports') {
      writes.push({
        update: { name: quiz.name, fields: { reportCount: zeroReports } },
        updateMask: { fieldPaths: ['reportCount'] },
      });
    } else {
      writes.push({ delete: quiz.name });
      const owner = docs.get(ownerPath);
      const ownsSource = owner && getString(owner, 'sectionKey') === section;
      if (action === 'move') {
        writes.push({
          update: {
            name: fullDocName(ctx, targetPath),
            fields: { ...quiz.fields, reportCount: zeroReports },
          },
          currentDocument: { exists: false },
        });
        if (owner && ownsSource) {
          writes.push({
            update: { name: owner.name, fields: { sectionKey: { stringValue: target } } },
            updateMask: { fieldPaths: ['sectionKey'] },
          });
        }
      } else if (owner && ownsSource) {
        writes.push({ delete: owner.name });
      }
    }
    writes.push(writeAdminAudit(ctx, verified.uid, 'quiz.' + action, path,
      action === 'move' ? targetPath : null));
    return { writes, value: undefined };
  });

  return json({ ok: true, quizId });
}

const CLUB_DELETE_BATCH = 100;

function equalityFilter(fieldPath: string, value: FirestoreValue) {
  return { fieldFilter: { field: { fieldPath }, op: 'EQUAL', value } };
}

async function coordinatorRevocations(
  ctx: ResolvedContext, clubId: string, docs: FirestoreDoc[], tx: string,
): Promise<Array<Record<string, unknown>>> {
  const links = new Map<string, FirestoreDoc>();
  for (const doc of docs) {
    const hash = getString(doc, 'studentHash');
    if (hash) links.set(coordinatorLinkPath(clubId, hash), doc);
  }
  const currentLinks = await fsBatchGet(ctx, [...links.keys()], tx);
  const writes = docs.map(doc => updateFields(doc, { active: false }));
  for (const [path, doc] of links) {
    const current = currentLinks.get(path) ?? null;
    if (current && !docs.some(candidate =>
      getString(candidate, 'studentHash') === getString(doc, 'studentHash') &&
      membershipMatches(candidate, current))) continue;
    writes.push(writeSet(ctx, path, {
      clubId,
      studentHash: getString(doc, 'studentHash'),
      membershipId: getString(current ?? doc, 'membershipId'),
      active: false,
      currentUid: getString(current, 'currentUid') || docIdFromName(doc.name),
      joinedAt: getTimestamp(current ?? doc, 'joinedAt') ?? ctx.now,
      displayName: getString(current ?? doc, 'displayName'),
      studentId: getString(current ?? doc, 'studentId'),
      department: getString(current ?? doc, 'department'),
      updatedAt: ctx.now,
    }));
  }
  return writes;
}

async function revokeCoordinatorAccount(
  ctx: ResolvedContext, clubId: string, coord: FirestoreDoc, tx: string,
): Promise<Array<Record<string, unknown>>> {
  const studentHash = getString(coord, 'studentHash');
  if (!studentHash) return [updateFields(coord, { active: false })];
  const devices = await fsRunQuery(ctx, 'clubs/' + clubId, {
    from: [{ collectionId: 'coordinators' }],
    where: equalityFilter('studentHash', { stringValue: studentHash }),
    // The shared link denies access even if older device rows remain.
    limit: 200,
  }, tx);
  const active = devices.filter(doc => getBool(doc, 'active'));
  if (!active.some(doc => doc.name === coord.name)) active.push(coord);
  return coordinatorRevocations(ctx, clubId, active, tx);
}


async function drainClubDeletion(ctx: ResolvedContext, clubId: string, batches: number) {
  let removedCoordinators = 0;
  let removedPosts = 0;
  let revokedCodes = 0;
  let pending = true;
  for (let batch = 0; batch < batches && pending; batch++) {
    const result = await runTransaction(ctx, async (tx) => {
      const path = 'clubs/' + clubId;
      const club = await fsGetDoc(ctx, path, tx);
      if (!club || !getBool(club, 'deletionPending')) {
        return { writes: [], value: { coordinators: 0, posts: 0, codes: 0, pending: false } };
      }
      const activeFilter = equalityFilter('active', { booleanValue: true });
      const [coordinators, posts, codes] = await Promise.all([
        fsRunQuery(ctx, path, {
          from: [{ collectionId: 'coordinators' }],
          where: activeFilter,
          limit: CLUB_DELETE_BATCH,
        }, tx),
        fsRunQuery(ctx, path, {
          from: [{ collectionId: 'posts' }],
          where: equalityFilter('status', { stringValue: 'active' }),
          limit: CLUB_DELETE_BATCH,
        }, tx),
        fsRunQuery(ctx, '', {
          from: [{ collectionId: 'clubCodes' }],
          where: { compositeFilter: { op: 'AND', filters: [
            equalityFilter('clubId', { stringValue: clubId }), activeFilter,
          ] } },
          limit: CLUB_DELETE_BATCH,
        }, tx),
      ]);
      const more = [coordinators, posts, codes].some((docs) => docs.length === CLUB_DELETE_BATCH);
      const writes = [
        ...await coordinatorRevocations(ctx, clubId, coordinators, tx),
        ...posts.map((doc) => updateFields(doc, { status: 'removed', updatedAt: ctx.now })),
        ...codes.map((doc) => updateFields(doc, { active: false })),
      ];
      if (!more) writes.push(updateFields(club, { deletionPending: false }));
      return { writes, value: {
        coordinators: coordinators.length, posts: posts.length, codes: codes.length, pending: more,
      } };
    });
    removedCoordinators += result.coordinators;
    removedPosts += result.posts;
    revokedCodes += result.codes;
    pending = result.pending;
  }
  return { removedCoordinators, removedPosts, revokedCodes, pending };
}

async function handleAdminDeleteClub(
  request: Request,
  env: Env,
  deps?: ClubHandlerDeps,
): Promise<Response> {
  const { verified, ctx } = await resolveAuthAndContext(request, env, deps, true);
  const body = await readJsonBody(request);
  const clubId = validateClubId(body.clubId);
  const confirmName = typeof body.confirmName === 'string' ? body.confirmName.trim() : '';
  const path = 'clubs/' + clubId;
  await runTransaction(ctx, async (tx) => {
    const club = await fsGetDoc(ctx, path, tx);
    if (!club) throw new HttpError(404, { error: 'Club not found' });
    if (!confirmName || confirmName.toLowerCase() !== getString(club, 'name').trim().toLowerCase()) {
      throw new HttpError(400, { error: 'Club name confirmation does not match' });
    }
    if (!getBool(club, 'active')) return { writes: [], value: null };
    return {
      writes: [
        updateFields(club, { active: false, deletedAt: ctx.now, updatedAt: ctx.now, deletionPending: true }),
        writeAdminAudit(ctx, verified.uid, 'club.delete', path),
      ],
      value: null,
    };
  });

  return json({ ok: true, clubId, ...await drainClubDeletion(ctx, clubId, 4) });
}

export async function cleanupPendingClubDeletions(env: Env, deps?: ClubHandlerDeps): Promise<void> {
  const ctx = await createContext(env, '', deps);
  const clubs = await fsRunQuery(ctx, '', {
    from: [{ collectionId: 'clubs' }],
    where: equalityFilter('deletionPending', { booleanValue: true }),
    limit: 5,
  });
  for (const club of clubs) {
    await drainClubDeletion(ctx, docIdFromName(club.name), 1);
  }
}

export async function cleanupExpiredQuizzes(env: Env, deps?: ClubHandlerDeps): Promise<number> {
  const ctx = await createContext(env, '', deps);
  const cutoff = new Date(ctx.now.getTime() - 2 * 24 * 60 * 60 * 1000);
  return runTransaction(ctx, async (tx) => {
    const quizzes = await fsRunQuery(ctx, '', {
      from: [{ collectionId: 'quizzes', allDescendants: true }],
      where: { fieldFilter: {
        field: { fieldPath: 'dateTime' }, op: 'LESS_THAN',
        value: { timestampValue: cutoff.toISOString() },
      } },
      orderBy: [{ field: { fieldPath: 'dateTime' }, direction: 'ASCENDING' }],
      limit: 18,
    }, tx);
    const prefixLength = ctx.docsPrefix.length + 1;
    const writes: Array<Record<string, unknown>> = [];
    let deleted = 0;
    for (const quiz of quizzes) {
      const path = quiz.name.slice(prefixLength);
      const parts = path.split('/');
      if (parts.length !== 4 || parts[0] !== 'sections' || parts[2] !== 'quizzes') continue;
      const remaining = 450 - writes.length;
      if (remaining < 3) break;
      const reports = await fsRunQuery(ctx, path, {
        from: [{ collectionId: 'reports' }], limit: remaining - 2,
      }, tx);
      writes.push(...reports.map((doc) => ({ delete: doc.name })));
      if (reports.length === remaining - 2) break;
      const owner = await fsGetDoc(ctx, 'quizOwners/' + parts[3], tx);
      if (owner && getString(owner, 'sectionKey') === parts[1]) {
        writes.push({ delete: owner.name });
      }
      writes.push({ delete: quiz.name });
      deleted++;
    }
    return { writes, value: deleted };
  });
}

export async function cleanupOrphanQuizOwners(env: Env, deps?: ClubHandlerDeps): Promise<number> {
  const ctx = await createContext(env, '', deps);
  const cursorKey = 'quizOwnersCleanupCursor';
  const cursor = await env.STATE.get(cursorKey);
  const result = await runTransaction(ctx, async (tx) => {
    const owners = await fsRunQuery(ctx, '', {
      from: [{ collectionId: 'quizOwners' }],
      orderBy: [{ field: { fieldPath: '__name__' }, direction: 'ASCENDING' }],
      ...(cursor?.startsWith(ctx.docsPrefix + '/quizOwners/')
        ? { startAt: { values: [{ referenceValue: cursor }], before: false } }
        : {}),
      limit: 100,
    }, tx);
    const minimumAge = ctx.now.getTime() - 2 * 24 * 60 * 60 * 1000;
    const candidates = owners.flatMap((owner) => {
      const section = getString(owner, 'sectionKey');
      const id = docIdFromName(owner.name);
      const createdAt = getTimestamp(owner, 'createdAt');
      if (!createdAt || createdAt.getTime() >= minimumAge ||
          !/^[a-z0-9_-]{5,40}$/.test(section) || !POST_ID_RE.test(id)) return [];
      return [{ owner, quizPath: 'sections/' + section + '/quizzes/' + id }];
    });
    const quizzes = await fsBatchGet(ctx, candidates.map(({ quizPath }) => quizPath), tx);
    const writes = candidates.filter(({ quizPath }) => !quizzes.get(quizPath))
      .map(({ owner }) => ({ delete: owner.name }));
    return {
      writes,
      value: { deleted: writes.length, cursor: owners.length === 100 ? owners.at(-1)?.name : null },
    };
  });
  if (result.cursor) {
    await env.STATE.put(cursorKey, result.cursor);
  } else {
    await env.STATE.delete(cursorKey);
  }
  return result.deleted;
}

async function handleAdminSetDepartmentDefaults(
  request: Request,
  env: Env,
  deps?: ClubHandlerDeps,
): Promise<Response> {
  const { ctx } = await resolveAuthAndContext(request, env, deps, true);
  const body = await readJsonBody(request);
  const department =
    typeof body.department === 'string' ? body.department.trim().toLowerCase() : '';
  if (!ALLOWED_DEPARTMENT_SET.has(department)) {
    throw new HttpError(400, { error: 'Invalid department' });
  }
  if (!Array.isArray(body.clubIds)) {
    throw new HttpError(400, { error: 'clubIds must be an array' });
  }
  const selectedSet = new Set<string>();
  for (const raw of body.clubIds) {
    if (typeof raw !== 'string') continue;
    const clean = raw.trim().toLowerCase();
    if (CLUB_ID_RE.test(clean)) selectedSet.add(clean);
  }

  const appliedClubIds = await runTransaction<string[]>(ctx, async (tx) => {
    const activeClubs = await fsRunQuery(
      ctx,
      '',
      {
        from: [{ collectionId: 'clubs' }],
        where: {
          fieldFilter: {
            field: { fieldPath: 'active' },
            op: 'EQUAL',
            value: { booleanValue: true },
          },
        },
      },
      tx,
    );

    const writes: Array<Record<string, unknown>> = [];
    const applied: string[] = [];
    for (const doc of activeClubs) {
      const clubId = docIdFromName(doc.name).toLowerCase();
      const storedDepts = getNullableStringArray(doc, 'defaultDepartments');
      const currentDepts =
        storedDepts !== null
          ? storedDepts
          : DEFAULT_FOLLOWED_CLUB_IDS.has(clubId)
            ? [...ALLOWED_DEPARTMENTS]
            : [];
      const nextSet = new Set<string>(currentDepts);
      if (selectedSet.has(clubId)) {
        nextSet.add(department);
        applied.push(clubId);
      } else {
        nextSet.delete(department);
      }
      const nextDepts = ALLOWED_DEPARTMENTS.filter((d) => nextSet.has(d));
      writes.push(
        writeSet(
          ctx,
          `clubs/${clubId}`,
          buildClubDocFields(doc, { defaultDepartments: nextDepts }, ctx.now),
        ),
      );
    }

    return { writes, value: applied };
  });

  return json({ ok: true, department, clubIds: appliedClubIds });
}

async function handleAdminSeedClubs(
  request: Request,
  env: Env,
  deps?: ClubHandlerDeps,
): Promise<Response> {
  const { ctx } = await resolveAuthAndContext(request, env, deps, true);
  await runTransaction(ctx, async (tx) => {
    const existingDocs = await fsBatchGet(
      ctx,
      DEFAULT_CLUBS.map((club) => `clubs/${club.id}`),
      tx,
    );
    const writes = DEFAULT_CLUBS.map((club) => {
      const existing = existingDocs.get(`clubs/${club.id}`) ?? null;
      const existingDepts = getNullableStringArray(existing, 'defaultDepartments');
      const fields: Record<string, unknown> = {
        name: club.name,
        fullName: club.fullName,
        color: club.color,
        icon: club.icon,
        logoUrl: existing ? getNullableString(existing, 'logoUrl') : null,
        defaultDepartments: existingDepts !== null ? existingDepts : [...ALLOWED_DEPARTMENTS],
        active: true,
        followerCount: existing ? Math.max(0, getInt(existing, 'followerCount')) : 0,
        createdAt: getTimestamp(existing, 'createdAt') ?? ctx.now,
        updatedAt: ctx.now,
      };
      return writeSet(ctx, `clubs/${club.id}`, fields);
    });
    return { writes, value: null };
  });
  return json({
    ok: true,
    seeded: DEFAULT_CLUBS.map((club) => club.id),
  });
}

async function handleAdminRemoveCoordinators(
  request: Request,
  env: Env,
  deps?: ClubHandlerDeps,
): Promise<Response> {
  const { ctx } = await resolveAuthAndContext(request, env, deps, true);
  const body = await readJsonBody(request);
  const clubId = validateClubId(body.clubId);
  const removeAll = body.all === true;
  const targetUid = typeof body.uid === 'string' ? body.uid.trim() : '';

  if (!removeAll && (!targetUid || targetUid.length > 128)) {
    throw new HttpError(400, { error: 'Specify uid or all: true' });
  }

  if (removeAll) {
    const batchSize = 200;
    let removedCount = 0;
    for (let batch = 0; batch < 10; batch++) {
      const removed = await runTransaction(ctx, async (tx) => {
        const docs = await fsRunQuery(ctx, 'clubs/' + clubId, {
          from: [{ collectionId: 'coordinators' }],
          where: equalityFilter('active', { booleanValue: true }),
          limit: batchSize,
        }, tx);
        return { writes: await coordinatorRevocations(ctx, clubId, docs, tx), value: docs.length };
      });
      removedCount += removed;
      if (removed < batchSize) return json({ ok: true, clubId, removedCount });
    }
    return json({ ok: true, clubId, removedCount, pending: true });
  }

  const removedCount = await runTransaction<number>(ctx, async (tx) => {
    const coordPath = `clubs/${clubId}/coordinators/${targetUid}`;
    const existing = await fsGetDoc(ctx, coordPath, tx);
    if (!existing || !await hasCoordinatorAccess(ctx, clubId, existing, tx)) {
      return { writes: [], value: 0 };
    }
    return { writes: await revokeCoordinatorAccount(ctx, clubId, existing, tx), value: 1 };
  });

  return json({ ok: true, clubId, uid: targetUid, removedCount });
}

/** Handles coordinator membership and the routes that depend on it. */
export async function handleCoordinatorRoute(
  request: Request, env: Env, path: string, deps?: ClubHandlerDeps,
): Promise<Response | null> {
  try {
    if (request.method === 'POST' && path === '/club/join') {
      return await handleVerifyOrJoinCode(request, env, true, deps);
    }
    if (request.method === 'POST' && path === '/club/leave') {
      return await handleLeaveClub(request, env, deps);
    }
    if (request.method === 'POST' && path === '/club/recover') {
      return await handleRecoverCoordinatorAccess(request, env, deps);
    }
    if (request.method === 'GET' && path === '/club/mine') {
      return await handleGetMyClubs(request, env, deps);
    }
    if (request.method === 'POST' && path === '/club/posters/upload') {
      return await handlePosterUpload(request, env, deps);
    }
    if (request.method === 'POST' && path === '/club/posts') {
      return await handleCreatePost(request, env, deps);
    }
    if (request.method === 'POST' && path === '/club/posts/update') {
      return await handleUpdatePost(request, env, deps);
    }
    if (request.method === 'POST' && path === '/club/posts/remove') {
      return await handleRemovePost(request, env, deps);
    }
    if (request.method === 'POST' && path === '/admin/club/delete') {
      return await handleAdminDeleteClub(request, env, deps);
    }
    if (request.method === 'POST' && path === '/admin/club/coordinators/remove') {
      return await handleAdminRemoveCoordinators(request, env, deps);
    }
    return null;
  } catch (err) {
    if (err instanceof HttpError) return json(err.body, err.status);
    throw err;
  }
}

/**
 * Handles all `/club/*` and `/admin/club/*` routes.
 * Returns `null` when the path does not belong to the Clubs API.
 */
export async function handleClubRoute(
  request: Request,
  env: Env,
  path: string,
  deps?: ClubHandlerDeps,
): Promise<Response | null> {
  const coordinator = await handleCoordinatorRoute(request, env, path, deps);
  if (coordinator) return coordinator;
  try {
    if (request.method === 'GET' && path.startsWith('/media/')) {
      return await handleGetMedia(request, env, path);
    }
    if (request.method === 'POST' && path === '/club/check-code') {
      return await handleVerifyOrJoinCode(request, env, false, deps);
    }
    if (request.method === 'POST' && path === '/club/follow-sync') {
      return await handleFollowSync(request, env, deps);
    }
    if (request.method === 'GET' && path === '/admin/club/code') {
      return await handleAdminGetActiveCode(request, env, deps);
    }
    if (request.method === 'POST' && path === '/admin/club/code') {
      return await handleAdminGenerateCode(request, env, deps);
    }
    if (request.method === 'POST' && path === '/admin/club/logo/upload') {
      return await handleAdminUploadClubLogo(request, env, deps);
    }
    if (request.method === 'POST' && path === '/admin/club/seed') {
      return await handleAdminSeedClubs(request, env, deps);
    }
    if (request.method === 'POST' && path === '/admin/club/create') {
      return await handleAdminCreateClub(request, env, deps);
    }
    if (request.method === 'POST' && path === '/admin/club/update') {
      return await handleAdminUpdateClub(request, env, deps);
    }
    if (request.method === 'POST') {
      switch (path) {
        case '/admin/feedback/resolve':
          return await handleAdminResolveFeedback(request, env, deps);
        case '/admin/club/posters/upload':
          return await handlePosterUpload(request, env, deps, true);
        case '/admin/club/posts':
          return await handleCreatePost(request, env, deps, true);
        case '/admin/club/posts/update':
          return await handleUpdatePost(request, env, deps, true);
        case '/admin/quiz/clear-reports':
          return await handleAdminModerateQuiz(request, env, 'clear-reports', deps);
        case '/admin/quiz/delete':
          return await handleAdminModerateQuiz(request, env, 'delete', deps);
        case '/admin/quiz/move':
          return await handleAdminModerateQuiz(request, env, 'move', deps);
      }
    }
    if (request.method === 'POST' && path === '/admin/club/department-defaults') {
      return await handleAdminSetDepartmentDefaults(request, env, deps);
    }
    return null;
  } catch (err) {
    if (err instanceof HttpError) {
      return json(err.body, err.status);
    }
    throw err;
  }
}
