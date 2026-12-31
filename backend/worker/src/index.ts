import { getGoogleAccessToken, verifyBearerSecret, verifyFirebaseIdToken } from './auth';
import { handleCgpaPin } from './cgpa-pin';
import { handleBusReminders } from './bus-reminders';
import { cleanupExpiredQuizzes, cleanupOrphanQuizOwners, cleanupPendingClubDeletions, handleClubRoute, type ClubHandlerDeps } from './clubs';
import { sendFcmTopicMessage } from './fcm';
import {
  batchReadQuizOwnerHashes,
  createAdminRecord,
  readFeedbackDevice,
  isAdminUser,
  listActiveSectionQuizIds,
  markQuizWithdrawn,
  readQuizDocument,
  readQuizOwnerDoc,
  writeQuizOwnerHash,
} from './firestore';
import { checkAndPushNewNotices, getOfficialNotices } from './notices';
import type { Env } from './types';

const SECTION_KEY_RE = /^[a-z0-9_-]{5,40}$/;
const QUIZ_ID_RE = /^[a-zA-Z0-9_-]{4,64}$/;
const OWNER_KEY_RE = /^[a-f0-9]{64}$/i;
const MAX_QUIZ_AGE_MS = 10 * 60 * 1000; // 10 minutes
const MAX_QUIZ_NOTIFIES_PER_DAY = 10;
const MAX_FEEDBACK_PER_DAY = 5;

async function deriveQuizOwnerHash(env: Env, ownerKey: string): Promise<string | null> {
  const secret = (env.CLUB_CODE_SECRET ?? env.ADMIN_PUSH_KEY ?? '').trim();
  if (!secret || !OWNER_KEY_RE.test(ownerKey)) return null;
  const encoder = new TextEncoder();
  const key = await crypto.subtle.importKey(
    'raw',
    encoder.encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sig = new Uint8Array(
    await crypto.subtle.sign(
      'HMAC',
      key,
      encoder.encode(`quiz-owner:v1:${ownerKey.toLowerCase()}`),
    ),
  );
  let hex = '';
  for (let i = 0; i < sig.length; i++) {
    hex += sig[i].toString(16).padStart(2, '0');
  }
  return hex;
}

function constantTimeEqualHex(a: string, b: string): boolean {
  if (a.length !== b.length || a.length === 0) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });
}

function formatDhakaDateTime(iso: string): string {
  const dt = new Date(iso);
  if (Number.isNaN(dt.getTime())) return iso;
  try {
    return new Intl.DateTimeFormat('en-GB', {
      timeZone: 'Asia/Dhaka',
      day: '2-digit',
      month: 'short',
      hour: 'numeric',
      minute: '2-digit',
      hour12: true,
    }).format(dt);
  } catch {
    return iso;
  }
}

async function handleQuizNotify(request: Request, env: Env): Promise<Response> {
  const auth = request.headers.get('Authorization') ?? '';
  if (!auth.startsWith('Bearer ')) {
    return json({ error: 'Missing Firebase ID token' }, 401);
  }

  const verified = await verifyFirebaseIdToken(env, auth.slice(7).trim());
  if (!verified) {
    return json({ error: 'Invalid Firebase ID token' }, 401);
  }

  let body: { sectionKey?: string; quizId?: string; ownerKey?: string };
  try {
    body = (await request.json()) as {
      sectionKey?: string;
      quizId?: string;
      ownerKey?: string;
    };
  } catch {
    return json({ error: 'Invalid JSON body' }, 400);
  }

  const sectionKey = (body.sectionKey ?? '').trim().toLowerCase();
  const quizId = (body.quizId ?? '').trim();
  const ownerKey = (body.ownerKey ?? '').trim().toLowerCase();
  if (!SECTION_KEY_RE.test(sectionKey) || !QUIZ_ID_RE.test(quizId)) {
    return json({ error: 'Invalid sectionKey or quizId' }, 400);
  }

  // De-duplicate via KV so a quiz never triggers multiple pushes.
  const dedupeKey = `quizpush:${quizId}`;
  if (await env.STATE.get(dedupeKey)) {
    return json({ ok: true, deduplicated: true });
  }

  // Rate limit: max 10 quiz notifications per uid per UTC day.
  const todayKey = new Date().toISOString().slice(0, 10);
  const rateKey = `quizrate:${verified.uid}:${todayKey}`;
  const currentCount = Number.parseInt((await env.STATE.get(rateKey)) ?? '0', 10) || 0;
  if (currentCount >= MAX_QUIZ_NOTIFIES_PER_DAY) {
    return json({ error: 'Daily quiz notification limit reached' }, 429);
  }

  // Verify the quiz document directly in Firestore.
  const quiz = await readQuizDocument(env, sectionKey, quizId);
  if (!quiz) {
    return json({ error: 'Quiz not found' }, 404);
  }
  if (quiz.createdByUid !== verified.uid) {
    return json({ error: 'Only the creator can notify for this quiz' }, 403);
  }
  if (quiz.status !== 'active') {
    return json({ error: 'Quiz is not active' }, 409);
  }
  if (quiz.createdAtMs <= 0 || Date.now() - quiz.createdAtMs > MAX_QUIZ_AGE_MS) {
    return json({ error: 'Quiz creation window expired' }, 409);
  }

  if (OWNER_KEY_RE.test(ownerKey)) {
    try {
      const ownerHash = await deriveQuizOwnerHash(env, ownerKey);
      if (ownerHash) {
        await writeQuizOwnerHash(env, {
          quizId,
          sectionKey,
          ownerHash,
          createdByUid: verified.uid,
        });
      }
    } catch (err) {
      console.error('Failed to record quiz owner hash', err);
    }
  }

  const when = formatDhakaDateTime(quiz.dateTimeIso);
  const title = `New quiz added: ${quiz.subjectName}`;
  const msgBody = `${quiz.subjectName} · ${when}. Added by a classmate.`;

  // Claim the dedupe slot before the FCM call to narrow concurrent TOCTOU races.
  await env.STATE.put(dedupeKey, 'pending', { expirationTtl: 7 * 24 * 60 * 60 });
  try {
    await sendFcmTopicMessage(env, {
      topic: `sec_${sectionKey}`,
      title,
      body: msgBody,
      data: {
        type: 'quiz_new',
        sectionKey,
        quizId,
        createdByUid: verified.uid,
        title,
        body: msgBody,
      },
    });
  } catch (err) {
    await env.STATE.delete(dedupeKey);
    throw err;
  }

  await env.STATE.put(dedupeKey, '1', { expirationTtl: 7 * 24 * 60 * 60 });
  await env.STATE.put(rateKey, String(currentCount + 1), {
    expirationTtl: 36 * 60 * 60,
  });

  return json({ ok: true });
}

async function handleQuizMine(request: Request, env: Env): Promise<Response> {
  const auth = request.headers.get('Authorization') ?? '';
  if (!auth.startsWith('Bearer ')) {
    return json({ error: 'Missing Firebase ID token' }, 401);
  }
  const verified = await verifyFirebaseIdToken(env, auth.slice(7).trim());
  if (!verified) {
    return json({ error: 'Invalid Firebase ID token' }, 401);
  }

  let body: { sectionKey?: string; ownerKey?: string };
  try {
    body = (await request.json()) as { sectionKey?: string; ownerKey?: string };
  } catch {
    return json({ error: 'Invalid JSON body' }, 400);
  }

  const sectionKey = (body.sectionKey ?? '').trim().toLowerCase();
  const ownerKey = (body.ownerKey ?? '').trim().toLowerCase();
  if (!SECTION_KEY_RE.test(sectionKey) || !OWNER_KEY_RE.test(ownerKey)) {
    return json({ error: 'Invalid sectionKey or ownerKey' }, 400);
  }

  const expectedHash = await deriveQuizOwnerHash(env, ownerKey);
  const quizzes = await listActiveSectionQuizIds(env, sectionKey);
  const ownerMap = expectedHash
    ? await batchReadQuizOwnerHashes(
        env,
        quizzes.map((q) => q.id),
      )
    : new Map<string, string>();

  const quizIds: string[] = [];
  for (const q of quizzes) {
    const storedHash = ownerMap.get(q.id);
    if (
      q.createdByUid === verified.uid ||
      (expectedHash !== null &&
        storedHash !== undefined &&
        constantTimeEqualHex(storedHash, expectedHash))
    ) {
      quizIds.push(q.id);
    }
  }

  return json({ ok: true, quizIds });
}

async function handleQuizWithdraw(request: Request, env: Env): Promise<Response> {
  const auth = request.headers.get('Authorization') ?? '';
  if (!auth.startsWith('Bearer ')) {
    return json({ error: 'Missing Firebase ID token' }, 401);
  }
  const verified = await verifyFirebaseIdToken(env, auth.slice(7).trim());
  if (!verified) {
    return json({ error: 'Invalid Firebase ID token' }, 401);
  }

  let body: { sectionKey?: string; quizId?: string; ownerKey?: string };
  try {
    body = (await request.json()) as {
      sectionKey?: string;
      quizId?: string;
      ownerKey?: string;
    };
  } catch {
    return json({ error: 'Invalid JSON body' }, 400);
  }

  const sectionKey = (body.sectionKey ?? '').trim().toLowerCase();
  const quizId = (body.quizId ?? '').trim();
  const ownerKey = (body.ownerKey ?? '').trim().toLowerCase();
  if (!SECTION_KEY_RE.test(sectionKey) || !QUIZ_ID_RE.test(quizId)) {
    return json({ error: 'Invalid sectionKey or quizId' }, 400);
  }

  const quiz = await readQuizDocument(env, sectionKey, quizId);
  if (!quiz) {
    return json({ error: 'Quiz not found' }, 404);
  }
  if (quiz.status === 'withdrawn') {
    return json({ ok: true, alreadyWithdrawn: true });
  }

  let authorized = quiz.createdByUid === verified.uid;
  if (!authorized && OWNER_KEY_RE.test(ownerKey)) {
    const expectedHash = await deriveQuizOwnerHash(env, ownerKey);
    const ownerDoc = await readQuizOwnerDoc(env, quizId);
    if (
      expectedHash !== null &&
      ownerDoc !== null &&
      ownerDoc.sectionKey === sectionKey &&
      constantTimeEqualHex(ownerDoc.ownerHash, expectedHash)
    ) {
      authorized = true;
    }
  }
  if (!authorized) {
    return json({ error: 'Only the creator can withdraw this quiz' }, 403);
  }

  await markQuizWithdrawn(env, sectionKey, quizId);
  return json({ ok: true });
}

async function authorizeAdmin(
  request: Request, env: Env, deps?: ClubHandlerDeps,
): Promise<string | Response> {
  const auth = request.headers.get('Authorization') ?? '';
  if (!auth.startsWith('Bearer ')) {
    return json({ error: 'Missing Firebase ID token' }, 401);
  }

  const verified = await (deps?.verifyToken ?? verifyFirebaseIdToken)(env, auth.slice(7).trim());
  if (!verified) {
    return json({ error: 'Invalid Firebase ID token' }, 401);
  }

  if (verified.signInProvider === 'anonymous') {
    return json({ error: 'Forbidden' }, 403);
  }

  // Always check live Firestore admin status so revocations take effect immediately.
  const authorized = await isAdminUser(
    env, verified.uid, deps?.firestoreBaseUrl, deps?.getAccessToken,
  );
  if (!authorized) {
    return json({ error: 'Admin access required' }, 403);
  }

  return verified.uid;
}

async function auditPush(
  env: Env, actorUid: string, action: string, target: string, deps?: ClubHandlerDeps,
): Promise<void> {
  const root = deps?.firestoreBaseUrl
    ? `${deps.firestoreBaseUrl}/projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents`
    : undefined;
  await createAdminRecord(env, 'adminAuditLogs', {
    actorUid: { stringValue: actorUid },
    action: { stringValue: action },
    target: { stringValue: target },
    createdAt: { timestampValue: new Date().toISOString() },
  }, await deps?.getAccessToken?.(env), root);
}

async function handleAdminQuizNotify(request: Request, env: Env, deps?: ClubHandlerDeps): Promise<Response> {
  const actor = await authorizeAdmin(request, env, deps);
  if (actor instanceof Response) return actor;
  let body: { sectionKey?: string; quizId?: string; force?: boolean };
  try {
    body = (await request.json()) as {
      sectionKey?: string;
      quizId?: string;
      force?: boolean;
    };
  } catch {
    return json({ error: 'Invalid JSON body' }, 400);
  }

  const sectionKey = (body.sectionKey ?? '').trim().toLowerCase();
  const quizId = (body.quizId ?? '').trim();
  const force = body.force === true;
  if (!SECTION_KEY_RE.test(sectionKey) || !QUIZ_ID_RE.test(quizId)) {
    return json({ error: 'Invalid sectionKey or quizId' }, 400);
  }

  const dedupeKey = `quizpush:${quizId}`;
  if (!force && (await env.STATE.get(dedupeKey))) {
    return json({ ok: true, deduplicated: true });
  }

  const quiz = await readQuizDocument(env, sectionKey, quizId);
  if (!quiz) {
    return json({ error: 'Quiz not found' }, 404);
  }
  if (quiz.status !== 'active') {
    return json({ error: 'Quiz is not active' }, 409);
  }

  const when = formatDhakaDateTime(quiz.dateTimeIso);
  const title = `New quiz added: ${quiz.subjectName}`;
  const msgBody = `${quiz.subjectName} · ${when}. Added by Admin.`;

  if (force) await auditPush(env, actor, 'quiz.push_requested', sectionKey + '/' + quizId, deps);
  await sendFcmTopicMessage(env, {
    topic: `sec_${sectionKey}`,
    title,
    body: msgBody,
    data: {
      type: 'quiz_new',
      sectionKey,
      quizId,
      createdByUid: quiz.createdByUid,
      title,
      body: msgBody,
    },
  });

  await env.STATE.put(dedupeKey, '1', { expirationTtl: 7 * 24 * 60 * 60 });
  return json({ ok: true });
}

async function handleAdminDataUpdated(request: Request, env: Env, deps?: ClubHandlerDeps): Promise<Response> {
  if (!(await verifyBearerSecret(request.headers.get('Authorization'), env.ADMIN_PUSH_KEY))) {
    const actor = await authorizeAdmin(request, env, deps);
    if (actor instanceof Response) return actor;
    await auditPush(env, actor, 'data.push_requested', 'all_users', deps);
  }

  await sendFcmTopicMessage(env, {
    topic: 'all_users',
    data: {
      type: 'data_updated',
      ts: String(Date.now()),
    },
  });
  return json({ ok: true });
}

async function handleAdminTestNotice(request: Request, env: Env, deps?: ClubHandlerDeps): Promise<Response> {
  if (!(await verifyBearerSecret(request.headers.get('Authorization'), env.ADMIN_PUSH_KEY))) {
    const actor = await authorizeAdmin(request, env, deps);
    if (actor instanceof Response) return actor;
    await auditPush(env, actor, 'notice.push_requested', 'all_users', deps);
  }

  let body: { title?: string; body?: string } = {};
  try {
    body = (await request.json()) as { title?: string; body?: string };
  } catch {
    // Use defaults.
  }

  const title = (body.title ?? 'Test AUST Notice').trim();
  const msgBody = (
    body.body ?? 'Push notification pipeline verified from Cloudflare Worker.'
  ).trim();

  await sendFcmTopicMessage(env, {
    topic: 'all_users',
    title,
    body: msgBody,
    data: {
      type: 'notice',
      noticeId: `test_${Date.now()}`,
      title,
      body: msgBody,
    },
  });

  return json({ ok: true });
}

function sanitizeAsciiHeader(input: string, maxLen = 100): string {
  const cleaned = input
    .replace(/[\r\n]+/g, ' ')
    .replace(/[^\x20-\x7E]/g, '')
    .trim();
  if (!cleaned) return 'amraust Feedback';
  return cleaned.length > maxLen ? cleaned.slice(0, maxLen) : cleaned;
}

async function handleFeedback(request: Request, env: Env, deps?: ClubHandlerDeps): Promise<Response> {
  const auth = request.headers.get('Authorization') ?? '';
  if (!auth.startsWith('Bearer ')) {
    return json({ error: 'Missing Firebase ID token' }, 401);
  }

  const verified = await (deps?.verifyToken ?? verifyFirebaseIdToken)(env, auth.slice(7).trim());
  if (!verified) {
    return json({ error: 'Invalid Firebase ID token' }, 401);
  }

  const topic = (env.NTFY_FEEDBACK_TOPIC ?? '').trim();

  let body: {
    senderName?: unknown;
    category?: unknown;
    subject?: unknown;
    message?: unknown;
  };
  try {
    body = (await request.json()) as {
      senderName?: unknown;
      category?: unknown;
      subject?: unknown;
      message?: unknown;
    };
  } catch {
    return json({ error: 'Invalid JSON body' }, 400);
  }

  const rawSender = typeof body.senderName === 'string' ? body.senderName.trim() : '';
  const senderName = (rawSender || 'AUST Student').slice(0, 80);
  const rawCategory = typeof body.category === 'string' ? body.category.trim() : '';
  const category = (rawCategory || 'General').slice(0, 40);
  const subject = typeof body.subject === 'string' ? body.subject.trim() : '';
  const message = typeof body.message === 'string' ? body.message.trim() : '';

  if (subject.length < 3 || subject.length > 120) {
    return json({ error: 'Subject must be 3 to 120 characters' }, 400);
  }
  if (message.length < 8 || message.length > 2000) {
    return json({ error: 'Message must be 8 to 2000 characters' }, 400);
  }

  const todayKey = new Date().toISOString().slice(0, 10);
  const rateKey = `feedbackrate:${verified.uid}:${todayKey}`;
  const currentCount = Number.parseInt((await env.STATE.get(rateKey)) ?? '0', 10) || 0;
  if (currentCount >= MAX_FEEDBACK_PER_DAY) {
    return json({ error: 'Daily feedback limit reached' }, 429);
  }

  const cleanMessage = message.replace(/\r\n/g, '\n').replace(/\n{3,}/g, '\n\n');
  const token = await (deps?.getAccessToken ?? getGoogleAccessToken)(env);
  const root = deps?.firestoreBaseUrl
    ? `${deps.firestoreBaseUrl}/projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents`
    : undefined;
  const device = await readFeedbackDevice(env, verified.uid, token, root);
  const appVersion = device.appVersion?.stringValue ?? '';
  const sectionKey = device.sectionKey?.stringValue ?? '';
  await createAdminRecord(env, 'feedback', {
    subject: { stringValue: subject },
    message: { stringValue: cleanMessage },
    category: { stringValue: category },
    status: { stringValue: 'open' },
    appVersion: { stringValue: /^[0-9A-Za-z.+-]{1,30}$/.test(appVersion) ? appVersion : '' },
    sectionKey: { stringValue: SECTION_KEY_RE.test(sectionKey) ? sectionKey : '' },
    createdAt: { timestampValue: new Date().toISOString() },
  }, token, root);

  await env.STATE.put(rateKey, String(currentCount + 1), {
    expirationTtl: 36 * 60 * 60,
  });

  if (topic) {
    try {
      const payload = [
        `Sender: ${senderName}`,
        `Category: ${category}`,
        '',
        cleanMessage,
      ].join('\n');

      const headers: Record<string, string> = {
        'Content-Type': 'text/plain; charset=utf-8',
        Title: sanitizeAsciiHeader(`${category}: ${subject}`),
        Priority: 'default',
      };
      const ntfyToken = (env.NTFY_AUTH_TOKEN ?? '').trim();
      if (ntfyToken) {
        headers.Authorization = `Bearer ${ntfyToken}`;
      }

      const ntfyRes = await fetch(`https://ntfy.sh/${encodeURIComponent(topic)}`, {
        method: 'POST',
        headers,
        body: payload,
        signal: AbortSignal.timeout(3500),
      });

      if (!ntfyRes.ok) {
        console.warn('Feedback notification returned HTTP ' + ntfyRes.status);
      }

    } catch (error) {
      console.warn('Feedback notification failed', error);
    }
  }

  return json({ ok: true });
}

export async function handleRequest(
  request: Request,
  env: Env,
  clubDeps?: ClubHandlerDeps,
): Promise<Response> {
  try {
    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, '') || '/';
    if (request.method === 'POST' && path === '/cgpa-pin') {
      return await handleCgpaPin(request, env);
    }
    if (request.method === 'POST' && path === '/bus-reminders') {
      return await handleBusReminders(request, env);
    }

    if (request.method === 'GET' && path === '/health') {
      return json({ ok: true, service: 'aust-iums-worker' });
    }
    if (request.method === 'GET' && path === '/notices') {
      try {
        const payload = await getOfficialNotices(env);
        return new Response(JSON.stringify(payload), {
          status: 200,
          headers: {
            'Content-Type': 'application/json; charset=utf-8',
            'Cache-Control': 'no-cache',
          },
        });
      } catch (err) {
        console.error('Failed to serve /notices', err);
        return json({ error: 'Unable to fetch AUST notices' }, 502);
      }
    }
    if (request.method === 'POST' && (path === '/feedback' || path === '/quiz/notify')) {
      const ip = request.headers.get('CF-Connecting-IP');
      const limiter = path === '/feedback' ? env.FEEDBACK_RATE_LIMIT : env.QUIZ_NOTIFY_RATE_LIMIT;
      if (ip && limiter && !(await limiter.limit({ key: ip })).success) {
        return json({ error: 'Too many requests. Please retry in a minute.' }, 429);
      }
    }
    if (request.method === 'POST' && path === '/feedback') {
      return await handleFeedback(request, env, clubDeps);
    }
    if (request.method === 'POST' && path === '/quiz/notify') {
      return await handleQuizNotify(request, env);
    }
    if (request.method === 'POST' && path === '/quiz/mine') {
      return await handleQuizMine(request, env);
    }
    if (request.method === 'POST' && path === '/quiz/withdraw') {
      return await handleQuizWithdraw(request, env);
    }
    if (request.method === 'POST' && path === '/admin/quiz/notify') {
      return await handleAdminQuizNotify(request, env, clubDeps);
    }
    if (request.method === 'POST' && path === '/admin/data-updated') {
      return await handleAdminDataUpdated(request, env, clubDeps);
    }
    if (request.method === 'POST' && path === '/admin/test-notice') {
      return await handleAdminTestNotice(request, env, clubDeps);
    }

    if (request.method === 'POST' && path === '/admin/notices/refresh') {
      const actor = await authorizeAdmin(request, env, clubDeps);
      if (actor instanceof Response) return actor;
      return json(await getOfficialNotices(env, { force: true }));
    }

    const clubRes = await handleClubRoute(request, env, path, clubDeps);
    if (clubRes) return clubRes;

    return json({ error: 'Not found' }, 404);
  } catch (err) {
    console.error('Unhandled worker error', err);
    return json({ error: 'Internal server error' }, 500);
  }
}

export { cleanupExpiredQuizzes, cleanupOrphanQuizOwners };

export default {
  fetch(request: Request, env: Env): Promise<Response> {
    return handleRequest(request, env);
  },

  async scheduled(event: ScheduledEvent, env: Env, ctx: ExecutionContext): Promise<void> {
    switch (event.cron) {
      case '15 * * * *':
        ctx.waitUntil(cleanupExpiredQuizzes(env));
        return;
      case '30 * * * *':
        ctx.waitUntil(cleanupPendingClubDeletions(env));
        ctx.waitUntil(cleanupOrphanQuizOwners(env));
        return;
      default:
        ctx.waitUntil(checkAndPushNewNotices(env));
    }
  },
};
