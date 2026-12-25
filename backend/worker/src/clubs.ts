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
const MAX_WRONG_PER_UID = 5;
const MAX_WRONG_PER_IP = 30;
const RATE_WINDOW_MS = 60 * 60 * 1000;
const MAX_POSTS_PER_CLUB_PER_DAY = 10;
const MAX_TX_ATTEMPTS = 3;
const MAX_POSTS_FEED = 30;

const PUBLIC_BLOB_SUFFIX = '.public.blob.vercel-storage.com';
const DEFAULT_FIRESTORE_BASE_URL = 'https://firestore.googleapis.com/v1';

export interface ClubHandlerDeps {
  verifyToken?: (env: Env, idToken: string) => Promise<VerifiedFirebaseToken | null>;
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
  firestoreBaseUrl: string;
  documentsRoot: string;
  docsPrefix: string;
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
}

interface FirestoreDoc {
  name: string;
  fields?: Record<string, FirestoreValue>;
}

interface ClubSummary {
  id: string;
  name: string;
  fullName: string;
  color: string;
  icon: string;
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

function isValidPublicPosterUrl(rawUrl: string): boolean {
  try {
    const u = new URL(rawUrl);
    return (
      u.protocol === 'https:' &&
      u.hostname.toLowerCase().endsWith(PUBLIC_BLOB_SUFFIX)
    );
  } catch {
    return false;
  }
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

  const getTokenFn = deps?.getAccessToken ?? getGoogleAccessToken;
  const accessToken = await getTokenFn(env);
  const firestoreBaseUrl = (deps?.firestoreBaseUrl ?? DEFAULT_FIRESTORE_BASE_URL).replace(
    /\/+$/,
    '',
  );
  const projectId = env.FIREBASE_PROJECT_ID;
  const docsPrefix = `projects/${projectId}/databases/(default)/documents`;
  const documentsRoot = `${firestoreBaseUrl}/${docsPrefix}`;
  const ctx: ResolvedContext = {
    env,
    projectId,
    token: accessToken,
    firestoreBaseUrl,
    documentsRoot,
    docsPrefix,
    sendFcm: deps?.sendFcm ?? sendFcmTopicMessage,
    uploadPosterBlob: deps?.uploadPosterBlob ?? defaultUploadPosterBlob,
    now: (deps?.now ?? (() => new Date()))(),
  };

  if (requireAdmin) {
    const allowed = await isAdminUserInFs(ctx, verified.uid);
    if (!allowed) {
      throw new HttpError(403, { error: 'Admin access required' });
    }
  }

  return { verified, ctx };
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
  if (!joined) return 'Open Amraust to view this update.';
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
    const alreadyJoined = existingCoord !== null && getBool(existingCoord, 'active');
    const joinedAt = alreadyJoined
      ? (getTimestamp(existingCoord, 'joinedAt') ?? ctx.now)
      : ctx.now;
    return {
      writes: [
        writeSet(ctx, coordPath, {
          active: true,
          joinedAt,
        }),
      ],
      value: { ok: true, alreadyJoined, club },
    };
  });

  if (!outcome.ok) {
    return json(outcome.body, outcome.status);
  }
  return json(outcome);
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
    if (!existing || !getBool(existing, 'active')) {
      return { writes: [], value: null };
    }
    const joinedAt = getTimestamp(existing, 'joinedAt') ?? ctx.now;
    return {
      writes: [writeSet(ctx, coordPath, { active: false, joinedAt })],
      value: null,
    };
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

  const clubsOut: Array<ClubSummary & { joinedAt: string; posts: PostResponse[] }> = [];
  for (const clubDoc of clubDocs) {
    const club = clubSummaryFromDoc(clubDoc);
    const coord = coordDocs.get(`clubs/${club.id}/coordinators/${verified.uid}`) ?? null;
    if (!coord || !getBool(coord, 'active')) continue;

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
    const posts = postDocs.map((p) => {
      const postId = docIdFromName(p.name);
      const authorDoc = authorDocs.get(`clubPostAuthors/${postId}`) ?? null;
      const mine = getString(authorDoc, 'uid') === verified.uid;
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
): Promise<Response> {
  const { verified, ctx } = await resolveAuthAndContext(request, env, deps, false);
  const blobToken = (env.VERCEL_CLUB_POSTERS_BLOB_TOKEN ?? '').trim();
  if (!blobToken) {
    throw new HttpError(503, { error: 'Poster upload storage is not configured' });
  }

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
  if (!coordDoc || !getBool(coordDoc, 'active')) {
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
  const uploaded = await ctx.uploadPosterBlob(blobToken, pathname, bytes, fmt.mime);
  if (!isValidPublicPosterUrl(uploaded.url)) {
    throw new HttpError(502, {
      error: 'Poster storage did not return a valid public Blob URL',
    });
  }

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
): Promise<Response> {
  const { verified, ctx } = await resolveAuthAndContext(request, env, deps, false);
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
    if (!coordDoc || !getBool(coordDoc, 'active')) {
      throw new HttpError(403, { error: 'You are not a coordinator of this club' });
    }

    const countDoc = docs.get(countPath) ?? null;
    const prevCount = getInt(countDoc, 'count');
    if (prevCount >= MAX_POSTS_PER_CLUB_PER_DAY) {
      throw new HttpError(429, { error: 'Daily post limit reached for this club (10/day)' });
    }

    let posterUrl: string | null = null;
    if (kind === 'poster' && uploadPath) {
      const uploadDoc = docs.get(uploadPath) ?? null;
      if (!uploadDoc) {
        throw new HttpError(400, { error: 'Poster upload not found' });
      }
      if (getString(uploadDoc, 'clubId') !== clubId) {
        throw new HttpError(400, { error: 'Poster was not uploaded for this club' });
      }
      const candidateUrl = getString(uploadDoc, 'url');
      if (!isValidPublicPosterUrl(candidateUrl)) {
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

    return {
      writes: [
        writeSet(ctx, postPath, postData),
        writeSet(ctx, `clubPostAuthors/${postId}`, {
          uid: verified.uid,
          clubId,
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
        channelId: 'clubs',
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
): Promise<Response> {
  const { verified, ctx } = await resolveAuthAndContext(request, env, deps, false);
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
    const paths = [coordPath, postPath];
    if (uploadPath) paths.push(uploadPath);
    const docs = await fsBatchGet(ctx, paths, tx);

    const coordDoc = docs.get(coordPath) ?? null;
    if (!coordDoc || !getBool(coordDoc, 'active')) {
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
    let posterUrl = getNullableString(postDoc, 'posterUrl');
    if (uploadPath) {
      if (kind !== 'poster') {
        throw new HttpError(400, { error: 'Announcements cannot have a poster image' });
      }
      const uploadDoc = docs.get(uploadPath) ?? null;
      if (!uploadDoc) {
        throw new HttpError(400, { error: 'Poster upload not found' });
      }
      if (getString(uploadDoc, 'clubId') !== clubId) {
        throw new HttpError(400, { error: 'Poster was not uploaded for this club' });
      }
      const candidateUrl = getString(uploadDoc, 'url');
      if (!isValidPublicPosterUrl(candidateUrl)) {
        throw new HttpError(400, { error: 'Stored poster URL is invalid' });
      }
      posterUrl = candidateUrl;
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
      writes: [writeSet(ctx, postPath, nextData)],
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
    const isCoordCaller = coordDoc !== null && getBool(coordDoc, 'active');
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
      writes: [writeSet(ctx, postPath, nextData)],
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
  const { ctx } = await resolveAuthAndContext(request, env, deps, true);
  const secret = requireClubCodeSecret(env);
  const body = await readJsonBody(request);
  const clubId = validateClubId(body.clubId);

  const newCode = generateClubCode();
  const newHash = await hashClubCode(secret, newCode);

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
        createdAt: ctx.now,
      }),
    );

    return { writes, value: null };
  });

  return json({
    ok: true,
    clubId,
    code: newCode,
    createdAt: ctx.now.toISOString(),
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
    const removedCount = await runTransaction<number>(ctx, async (tx) => {
      const activeDocs = await fsRunQuery(
        ctx,
        `clubs/${clubId}`,
        {
          from: [{ collectionId: 'coordinators' }],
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
      const writes = activeDocs.map((doc) => {
        const uid = docIdFromName(doc.name);
        return writeSet(ctx, `clubs/${clubId}/coordinators/${uid}`, {
          active: false,
          joinedAt: getTimestamp(doc, 'joinedAt') ?? ctx.now,
        });
      });
      return { writes, value: activeDocs.length };
    });

    return json({ ok: true, clubId, removedCount });
  }

  const removedCount = await runTransaction<number>(ctx, async (tx) => {
    const coordPath = `clubs/${clubId}/coordinators/${targetUid}`;
    const existing = await fsGetDoc(ctx, coordPath, tx);
    if (!existing || !getBool(existing, 'active')) {
      return { writes: [], value: 0 };
    }
    return {
      writes: [
        writeSet(ctx, coordPath, {
          active: false,
          joinedAt: getTimestamp(existing, 'joinedAt') ?? ctx.now,
        }),
      ],
      value: 1,
    };
  });

  return json({ ok: true, clubId, uid: targetUid, removedCount });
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
  try {
    if (request.method === 'POST' && path === '/club/check-code') {
      return await handleVerifyOrJoinCode(request, env, false, deps);
    }
    if (request.method === 'POST' && path === '/club/join') {
      return await handleVerifyOrJoinCode(request, env, true, deps);
    }
    if (request.method === 'POST' && path === '/club/leave') {
      return await handleLeaveClub(request, env, deps);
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
    if (request.method === 'POST' && path === '/admin/club/code') {
      return await handleAdminGenerateCode(request, env, deps);
    }
    if (request.method === 'POST' && path === '/admin/club/coordinators/remove') {
      return await handleAdminRemoveCoordinators(request, env, deps);
    }
    return null;
  } catch (err) {
    if (err instanceof HttpError) {
      return json(err.body, err.status);
    }
    throw err;
  }
}
