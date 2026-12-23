import { verifyBearerSecret, verifyFirebaseIdToken } from './auth';
import { sendFcmTopicMessage } from './fcm';
import { cleanupExpiredQuizzes, isAdminUser, readQuizDocument } from './firestore';
import { checkAndPushNewNotices } from './notices';
import type { Env } from './types';

const SECTION_KEY_RE = /^[a-z0-9_-]{5,40}$/;
const QUIZ_ID_RE = /^[a-zA-Z0-9_-]{4,64}$/;
const MAX_QUIZ_AGE_MS = 10 * 60 * 1000; // 10 minutes
const MAX_QUIZ_NOTIFIES_PER_DAY = 10;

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

  let body: { sectionKey?: string; quizId?: string };
  try {
    body = (await request.json()) as { sectionKey?: string; quizId?: string };
  } catch {
    return json({ error: 'Invalid JSON body' }, 400);
  }

  const sectionKey = (body.sectionKey ?? '').trim().toLowerCase();
  const quizId = (body.quizId ?? '').trim();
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

  const when = formatDhakaDateTime(quiz.dateTimeIso);
  const title = `New quiz added: ${quiz.subjectName}`;
  const msgBody = `${quiz.subjectName} · ${when}. Added by a classmate.`;

  await sendFcmTopicMessage(env, {
    topic: `sec_${sectionKey}`,
    title,
    body: msgBody,
    channelId: 'quizzes',
    data: {
      type: 'quiz_new',
      sectionKey,
      quizId,
      createdByUid: verified.uid,
      title,
      body: msgBody,
    },
  });

  await env.STATE.put(dedupeKey, '1', { expirationTtl: 7 * 24 * 60 * 60 });
  await env.STATE.put(rateKey, String(currentCount + 1), {
    expirationTtl: 36 * 60 * 60,
  });

  return json({ ok: true });
}

async function handleAdminQuizNotify(request: Request, env: Env): Promise<Response> {
  const auth = request.headers.get('Authorization') ?? '';
  if (!auth.startsWith('Bearer ')) {
    return json({ error: 'Missing Firebase ID token' }, 401);
  }

  const verified = await verifyFirebaseIdToken(env, auth.slice(7).trim());
  if (!verified) {
    return json({ error: 'Invalid Firebase ID token' }, 401);
  }

  if (verified.signInProvider === 'anonymous') {
    return json({ error: 'Forbidden' }, 403);
  }

  const authorized = verified.adminClaim || (await isAdminUser(env, verified.uid));
  if (!authorized) {
    return json({ error: 'Admin access required' }, 403);
  }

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

  await sendFcmTopicMessage(env, {
    topic: `sec_${sectionKey}`,
    title,
    body: msgBody,
    channelId: 'quizzes',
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

async function handleAdminDataUpdated(request: Request, env: Env): Promise<Response> {
  if (!verifyBearerSecret(request.headers.get('Authorization'), env.ADMIN_PUSH_KEY)) {
    return json({ error: 'Unauthorized' }, 401);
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

async function handleAdminTestNotice(request: Request, env: Env): Promise<Response> {
  if (!verifyBearerSecret(request.headers.get('Authorization'), env.ADMIN_PUSH_KEY)) {
    return json({ error: 'Unauthorized' }, 401);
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
    channelId: 'notices',
    data: {
      type: 'notice',
      noticeId: `test_${Date.now()}`,
      title,
      body: msgBody,
    },
  });

  return json({ ok: true });
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, '') || '/';

    if (request.method === 'GET' && path === '/health') {
      return json({ ok: true, service: 'aust-iums-worker' });
    }
    if (request.method === 'POST' && path === '/quiz/notify') {
      return handleQuizNotify(request, env);
    }
    if (request.method === 'POST' && path === '/admin/quiz/notify') {
      return handleAdminQuizNotify(request, env);
    }
    if (request.method === 'POST' && path === '/admin/data-updated') {
      return handleAdminDataUpdated(request, env);
    }
    if (request.method === 'POST' && path === '/admin/test-notice') {
      return handleAdminTestNotice(request, env);
    }
    return json({ error: 'Not found' }, 404);
  },

  async scheduled(event: ScheduledEvent, env: Env, ctx: ExecutionContext): Promise<void> {
    if (event.cron === '0 3 * * *') {
      ctx.waitUntil(cleanupExpiredQuizzes(env));
      return;
    }
    ctx.waitUntil(checkAndPushNewNotices(env));
  },
};
