import assert from 'node:assert/strict';
import { rmSync } from 'node:fs';
import { createRequire } from 'node:module';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { after, before, beforeEach, describe, it } from 'node:test';
import { pathToFileURL } from 'node:url';
import { CLUBS } from '../scripts/seed-clubs.mjs';

const require = createRequire(import.meta.url);
const esbuild = require('../worker/node_modules/esbuild/lib/main.js');

const PROJECT_ID = 'aust-iums-companion';
const EMULATOR_BASE = 'http://127.0.0.1:8080/v1';
const DOCS_URL = `${EMULATOR_BASE}/projects/${PROJECT_ID}/databases/(default)/documents`;
const CLEAR_URL = `http://127.0.0.1:8080/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`;

const kvStore = new Map();
const TEST_ENV = {
  STATE: {
    get: async (key) => kvStore.get(key)?.value ?? null,
    getWithMetadata: async (key) => {
      const entry = kvStore.get(key);
      return entry
        ? { value: entry.value, metadata: entry.metadata ?? null }
        : { value: null, metadata: null };
    },
    put: async (key, value, options) => {
      kvStore.set(key, { value, metadata: options?.metadata ?? null });
    },
    delete: async (key) => {
      kvStore.delete(key);
    },
  },
  FCM_SERVICE_ACCOUNT_JSON: '{}',
  ADMIN_PUSH_KEY: 'unused-in-club-tests',
  FIREBASE_PROJECT_ID: PROJECT_ID,
  CLUB_CODE_SECRET: 'test-only-hmac-secret-do-not-use-in-prod',
  VERCEL_CLUB_POSTERS_BLOB_TOKEN: 'test-only-blob-token',
};

const VALID_JPEG = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46]);
const VALID_PNG = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00]);
const VALID_WEBP = new Uint8Array([
  0x52, 0x49, 0x46, 0x46, 0x24, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50,
]);

let handleRequest;
let cleanupExpiredQuizzes;
let cleanupOrphanQuizOwners;
let bundlePath;
let fcmCalls = [];
let blobUploadOverride = null;
let currentTimeMs = Date.parse('2026-12-26T10:00:00.000Z');

const TOKEN_USERS = {
  student_a: { uid: 'student_a', adminClaim: false, signInProvider: 'anonymous' },
  student_b: { uid: 'student_b', adminClaim: false, signInProvider: 'anonymous' },
  student_c: { uid: 'student_c', adminClaim: false, signInProvider: 'anonymous' },
  student_a_second: { uid: 'student_a_second', adminClaim: false, signInProvider: 'anonymous' },
  anon_admin: { uid: 'anon_admin', adminClaim: true, signInProvider: 'anonymous' },
  non_admin_pw: { uid: 'non_admin_pw', adminClaim: false, signInProvider: 'password' },
  real_admin: { uid: 'real_admin', adminClaim: false, signInProvider: 'password' },
};

function makeDeps() {
  return {
    verifyIumsToken: async token => ({
      'iums-student_a': { status: 'ok', studentId: 'student-a' },
      'iums-student_b': { status: 'ok', studentId: 'student-b' },
      'iums-student_c': { status: 'ok', studentId: 'student-c' },
    })[token] ?? { status: 'invalid' },
    firestoreBaseUrl: EMULATOR_BASE,
    getAccessToken: async () => 'owner',
    verifyToken: async (_env, token) => {
      if (TOKEN_USERS[token]) return TOKEN_USERS[token];
      if (token.startsWith('ip_user_')) {
        return { uid: token, adminClaim: false, signInProvider: 'anonymous' };
      }
      return null;
    },
    sendFcm: async (_env, payload) => {
      fcmCalls.push(payload);
    },
    uploadPosterBlob: async (_token, pathname, bytes, contentType) => {
      if (blobUploadOverride) return blobUploadOverride(pathname, bytes, contentType);
      return {
        url: `https://clubstore.public.blob.vercel-storage.com/${pathname}`,
      };
    },
    now: () => new Date(currentTimeMs),
  };
}

async function callWorker(method, path, { token, body, headers = {}, rawBody, env = TEST_ENV } = {}) {
  const reqHeaders = new Headers(headers);
  if (token) reqHeaders.set('Authorization', `Bearer ${token}`);
  let payload;
  if (rawBody !== undefined) {
    payload = rawBody;
  } else if (body !== undefined) {
    reqHeaders.set('Content-Type', 'application/json');
    payload = JSON.stringify(body);
  }
  const req = new Request(`https://worker.test${path}`, {
    method,
    headers: reqHeaders,
    body: payload,
  });
  const res = await handleRequest(req, env, makeDeps());
  const data = await res.json();
  return { status: res.status, data };
}

async function seedDoc(relPath, fields) {
  const res = await fetch(`${DOCS_URL}/${relPath}`, {
    method: 'PATCH',
    headers: {
      Authorization: 'Bearer owner',
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ fields }),
  });
  assert.ok(res.ok, `Failed to seed ${relPath}: HTTP ${res.status}`);
}

async function getRawDoc(relPath) {
  const res = await fetch(`${DOCS_URL}/${relPath}`, {
    headers: { Authorization: 'Bearer owner' },
  });
  if (res.status === 404) return null;
  assert.ok(res.ok, `Failed to read ${relPath}: HTTP ${res.status}`);
  return res.json();
}

async function generateClubCode(clubId) {
  const res = await callWorker('POST', '/admin/club/code', {
    token: 'real_admin',
    body: { clubId },
  });
  assert.equal(res.status, 200);
  return res.data.code;
}

async function joinClub(token, code) {
  const res = await callWorker('POST', '/club/join', {
    token,
    headers: { 'X-IUMS-Token': token === 'student_a_second' ? 'iums-student_a' : 'iums-' + token },
    body: { code },
  });
  assert.equal(res.status, 200);
  return res.data;
}

before(async () => {
  bundlePath = join(tmpdir(), `amraust-worker-test-${process.pid}-${Date.now()}.mjs`);
  await esbuild.build({
    entryPoints: [resolve('../worker/src/index.ts')],
    outfile: bundlePath,
    bundle: true,
    format: 'esm',
    platform: 'neutral',
    target: 'es2022',
  });
  const mod = await import(pathToFileURL(bundlePath).href);
  handleRequest = mod.handleRequest;
  cleanupExpiredQuizzes = mod.cleanupExpiredQuizzes;
  cleanupOrphanQuizOwners = mod.cleanupOrphanQuizOwners;
});

after(() => {
  if (bundlePath) {
    rmSync(bundlePath, { force: true });
  }
});

beforeEach(async () => {
  fcmCalls = [];
  blobUploadOverride = null;
  kvStore.clear();
  currentTimeMs = Date.parse('2026-12-26T10:00:00.000Z');

  const clearRes = await fetch(CLEAR_URL, { method: 'DELETE' });
  assert.ok(clearRes.ok, `Failed to clear Firestore emulator: ${clearRes.status}`);

  for (const club of CLUBS) {
    await seedDoc(`clubs/${club.id}`, {
      name: { stringValue: club.name },
      fullName: { stringValue: club.fullName },
      color: { stringValue: club.color },
      icon: { stringValue: club.icon },
      active: { booleanValue: club.active },
    });
  }
  await seedDoc('admins/real_admin', { active: { booleanValue: true } });
  await seedDoc('admins/anon_admin', { active: { booleanValue: true } });
});

describe('Clubs Worker API (Phase 8)', () => {
  it('restores one membership on two verified devices and revokes it on both', async () => {
    const code = await generateClubCode('austpic');
    const noProof = await callWorker('POST', '/club/join', {
      token: 'student_a', body: { code, studentId: 'student-a' },
    });
    assert.equal(noProof.status, 400);
    assert.equal(await getRawDoc('clubs/austpic/coordinators/student_a'), null);
    await joinClub('student_a', code);

    const recover = (token, studentToken) => callWorker('POST', '/club/recover', {
      token, headers: { 'X-IUMS-Token': studentToken }, body: {},
    });
    const mine = async token =>
      (await callWorker('GET', '/club/mine', { token })).data.clubs.map(club => club.id);
    assert.deepEqual((await recover('student_b', 'iums-student_b')).data.activeClubIds, []);
    assert.deepEqual((await recover('student_a_second', 'iums-student_a')).data.recoveredClubIds, ['austpic']);
    assert.deepEqual(await mine('student_a'), ['austpic']);
    assert.deepEqual(await mine('student_a_second'), ['austpic']);
    assert.deepEqual((await recover('student_a', 'iums-student_a')).data.recoveredClubIds, []);
    const postBody = {
      clubId: 'austpic', kind: 'announcement', title: 'Posted from the second device',
      requestId: 'req_coordinator_second_device',
    };
    assert.equal((await callWorker('POST', '/club/posts', {
      token: 'student_a_second', body: postBody,
    })).status, 200);
    const originalView = await callWorker('GET', '/club/mine', { token: 'student_a' });
    assert.equal(originalView.data.clubs[0].posts[0].mine, true);
    assert.equal((await callWorker('POST', '/admin/club/coordinators/remove', {
      token: 'real_admin', body: { clubId: 'austpic', uid: 'student_a_second' },
    })).status, 200);
    assert.deepEqual(await mine('student_a'), []);
    assert.deepEqual(await mine('student_a_second'), []);
    assert.equal((await callWorker('POST', '/club/posts', {
      token: 'student_a_second',
      body: { ...postBody, requestId: 'req_coordinator_revoked' },
    })).status, 403);
    assert.deepEqual((await recover('student_a', 'iums-student_a')).data.activeClubIds, []);

    await joinClub('student_a', code);
    assert.deepEqual(await mine('student_a_second'), []);
    await recover('student_a_second', 'iums-student_a');
    assert.deepEqual(await mine('student_a_second'), ['austpic']);
    assert.equal((await callWorker('POST', '/club/leave', {
      token: 'student_a', body: { clubId: 'austpic' },
    })).status, 200);
    assert.deepEqual(await mine('student_a_second'), []);
  });

  it('links a legacy assignment after IUMS verification on the original device', async () => {
    await seedDoc('clubs/austpic/coordinators/student_a', {
      active: { booleanValue: true },
      studentId: { stringValue: 'student-a' },
    });
    const recover = token => callWorker('POST', '/club/recover', {
      token, headers: { 'X-IUMS-Token': 'iums-student_a' }, body: {},
    });
    assert.deepEqual((await recover('student_a_second')).data.activeClubIds, []);
    assert.deepEqual((await recover('student_a')).data.activeClubIds, ['austpic']);
    assert.deepEqual((await recover('student_a_second')).data.recoveredClubIds, ['austpic']);
  });
  it('blocks unauthenticated callers, non-admins, and anonymous admins from admin endpoints', async () => {
    assert.equal((await callWorker('GET', '/club/mine')).status, 401);
    assert.equal(
      (await callWorker('POST', '/admin/club/code', { token: 'anon_admin', body: { clubId: 'austpic' } })).status,
      403,
    );
    assert.equal(
      (await callWorker('POST', '/admin/club/code', { token: 'non_admin_pw', body: { clubId: 'austpic' } })).status,
      403,
    );
    assert.equal(
      (
        await callWorker('POST', '/admin/club/coordinators/remove', {
          token: 'anon_admin',
          body: { clubId: 'austpic', all: true },
        })
      ).status,
      403,
    );
  });

  it('refuses non-coordinators and cross-club coordinators on upload, create, update, and remove', async () => {
    const picCode = await generateClubCode('austpic');
    const rcCode = await generateClubCode('austrc');
    await joinClub('student_a', picCode);
    await joinClub('student_b', rcCode);

    // Non-coordinator blocked on create/upload.
    assert.equal(
      (
        await callWorker('POST', '/club/posts', {
          token: 'student_c',
          body: {
            clubId: 'austpic',
            kind: 'announcement',
            title: 'Nope',
            requestId: 'req_noncoord_1',
          },
        })
      ).status,
      403,
    );
    assert.equal(
      (
        await callWorker('POST', '/club/posters/upload', {
          token: 'student_c',
          headers: { 'X-Club-Id': 'austpic' },
          rawBody: VALID_PNG,
        })
      ).status,
      403,
    );

    // Student B creates a post in austrc.
    const rcPost = await callWorker('POST', '/club/posts', {
      token: 'student_b',
      body: {
        clubId: 'austrc',
        kind: 'announcement',
        title: 'Robomania',
        requestId: 'req_austrc_0001',
      },
    });
    assert.equal(rcPost.status, 200);
    const postId = rcPost.data.post.id;

    // Student A (austpic only) is refused on austrc upload, create, update, remove.
    assert.equal(
      (
        await callWorker('POST', '/club/posters/upload', {
          token: 'student_a',
          headers: { 'X-Club-Id': 'austrc' },
          rawBody: VALID_PNG,
        })
      ).status,
      403,
    );
    assert.equal(
      (
        await callWorker('POST', '/club/posts', {
          token: 'student_a',
          body: {
            clubId: 'austrc',
            kind: 'announcement',
            title: 'Cross club',
            requestId: 'req_cross_0001',
          },
        })
      ).status,
      403,
    );
    assert.equal(
      (
        await callWorker('POST', '/club/posts/update', {
          token: 'student_a',
          body: { clubId: 'austrc', postId, title: 'Hijacked' },
        })
      ).status,
      403,
    );
    assert.equal(
      (
        await callWorker('POST', '/club/posts/remove', {
          token: 'student_a',
          body: { clubId: 'austrc', postId },
        })
      ).status,
      403,
    );
  });

  it('enforces 5 wrong tries per uid and 30 per hashed IP (6th try refused even with right code)', async () => {
    const validCode = await generateClubCode('austpic');

    for (let i = 0; i < 5; i++) {
      const res = await callWorker('POST', '/club/check-code', {
        token: 'student_a',
        headers: { 'CF-Connecting-IP': '203.0.113.10' },
        body: { code: 'ZZZZZZ' },
      });
      assert.equal(res.status, 400);
      assert.equal(res.data.triesLeft, 4 - i);
      assert.ok(res.data.resetAt);
    }

    // 6th try refused even with the valid code.
    const sixth = await callWorker('POST', '/club/check-code', {
      token: 'student_a',
      headers: { 'CF-Connecting-IP': '203.0.113.10' },
      body: { code: validCode },
    });
    assert.equal(sixth.status, 429);
    assert.equal(sixth.data.triesLeft, 0);

    // Raw IP is never stored in clubCodeTries.
    const triesListRes = await fetch(`${DOCS_URL}/clubCodeTries`, {
      headers: { Authorization: 'Bearer owner' },
    });
    const triesJson = await triesListRes.text();
    assert.equal(triesJson.includes('203.0.113.10'), false);

    // Exhaust 30 wrong tries across distinct anonymous uids on a new IP.
    for (let i = 0; i < 30; i++) {
      const res = await callWorker('POST', '/club/check-code', {
        token: `ip_user_${i}`,
        headers: { 'CF-Connecting-IP': '198.51.100.77' },
        body: { code: 'YYYYYY' },
      });
      assert.equal(res.status, 400);
    }
    const thirtyFirst = await callWorker('POST', '/club/check-code', {
      token: 'ip_user_99',
      headers: { 'CF-Connecting-IP': '198.51.100.77' },
      body: { code: validCode },
    });
    assert.equal(thirtyFirst.status, 429);
    assert.equal(thirtyFirst.data.triesLeft, 0);
  });

  it('rotates club code (old stops working, existing coordinator stays active) and supports single/all removal', async () => {
    const oldCode = await generateClubCode('austidc');
    assert.equal(oldCode.length, 6);
    assert.match(oldCode, /^[23456789ABCDEFGHJKMNPQRSTUVWXYZ]{6}$/);

    // Check-code returns club without joining.
    const check = await callWorker('POST', '/club/check-code', {
      token: 'student_a',
      body: { code: oldCode.toLowerCase() },
    });
    assert.equal(check.status, 200);
    assert.equal(check.data.club.id, 'austidc');
    const beforeJoin = await callWorker('GET', '/club/mine', { token: 'student_a' });
    assert.equal(beforeJoin.data.clubs.length, 0);

    // Join with old code.
    await joinClub('student_a', oldCode);
    await joinClub('student_b', oldCode);

    // Rotate code.
    const newCode = await generateClubCode('austidc');
    assert.notEqual(newCode, oldCode);

    // Old code stops working immediately.
    const oldTry = await callWorker('POST', '/club/check-code', {
      token: 'student_c',
      body: { code: oldCode },
    });
    assert.equal(oldTry.status, 400);

    // Existing coordinator stays active and can still post.
    const postWhileOld = await callWorker('POST', '/club/posts', {
      token: 'student_a',
      body: {
        clubId: 'austidc',
        kind: 'announcement',
        title: 'Still active',
        requestId: 'req_after_rotate_1',
      },
    });
    assert.equal(postWhileOld.status, 200);

    // Remove student_a only -> refused at once; student_b stays active.
    const rmOne = await callWorker('POST', '/admin/club/coordinators/remove', {
      token: 'real_admin',
      body: { clubId: 'austidc', uid: 'student_a' },
    });
    assert.equal(rmOne.status, 200);
    assert.equal(rmOne.data.removedCount, 1);

    const deniedA = await callWorker('POST', '/club/posts', {
      token: 'student_a',
      body: {
        clubId: 'austidc',
        kind: 'announcement',
        title: 'Blocked',
        requestId: 'req_removed_a_1',
      },
    });
    assert.equal(deniedA.status, 403);

    // Remove all remaining coordinators.
    const rmAll = await callWorker('POST', '/admin/club/coordinators/remove', {
      token: 'real_admin',
      body: { clubId: 'austidc', all: true },
    });
    assert.equal(rmAll.status, 200);
    assert.equal(rmAll.data.removedCount, 1);

    const deniedB = await callWorker('POST', '/club/posts', {
      token: 'student_b',
      body: {
        clubId: 'austidc',
        kind: 'announcement',
        title: 'Blocked B',
        requestId: 'req_removed_b_1',
      },
    });
    assert.equal(deniedB.status, 403);
  });

  it('deduplicates same requestId, enforces 10 posts/day, hides author uid, and handles edit/mine/leave/admin remove', async () => {
    const code = await generateClubCode('austpic');
    await joinClub('student_a', code);
    await joinClub('student_b', code);

    // Double-tap with same requestId -> 1 post, 1 FCM notification.
    const first = await callWorker('POST', '/club/posts', {
      token: 'student_a',
      body: {
        clubId: 'austpic',
        kind: 'announcement',
        title: 'Workshop',
        details: 'Bring laptops',
        place: 'Lab 7A02',
        eventAt: '2026-12-30T09:00:00.000Z',
        hasTime: true,
        notify: true,
        requestId: 'req_dedupe_12345',
      },
    });
    const second = await callWorker('POST', '/club/posts', {
      token: 'student_a',
      body: {
        clubId: 'austpic',
        kind: 'announcement',
        title: 'Workshop',
        details: 'Bring laptops',
        place: 'Lab 7A02',
        eventAt: '2026-12-30T09:00:00.000Z',
        hasTime: true,
        notify: true,
        requestId: 'req_dedupe_12345',
      },
    });
    assert.equal(first.status, 200);
    assert.equal(second.status, 200);
    assert.equal(first.data.deduplicated, false);
    assert.equal(second.data.deduplicated, true);
    assert.equal(second.data.post.id, first.data.post.id);
    assert.equal(fcmCalls.length, 1);
    assert.equal(fcmCalls[0].topic, 'club_austpic');
    assert.equal(fcmCalls[0].data.type, 'club_post');
    assert.equal(fcmCalls[0].data.type, 'club_post');
    assert.equal(fcmCalls[0].data.postId, first.data.post.id);

    // Public post doc never contains author uid.
    const rawPost = await getRawDoc(`clubs/austpic/posts/${first.data.post.id}`);
    assert.equal('uid' in (rawPost.fields ?? {}), false);
    assert.equal('createdByUid' in (rawPost.fields ?? {}), false);

    // GET /club/mine shows mine: true for author, mine: false for fellow coordinator.
    const mineA = await callWorker('GET', '/club/mine', { token: 'student_a' });
    const mineB = await callWorker('GET', '/club/mine', { token: 'student_b' });
    assert.equal(mineA.data.clubs[0].posts[0].mine, true);
    assert.equal(mineB.data.clubs[0].posts[0].mine, false);

    // Fellow coordinator can edit without sending FCM.
    const edit = await callWorker('POST', '/club/posts/update', {
      token: 'student_b',
      body: {
        clubId: 'austpic',
        postId: first.data.post.id,
        title: 'Workshop (Updated)',
        details: 'Room moved',
        place: 'Lab 7A04',
        eventAt: '2026-12-30T10:00:00.000Z',
        hasTime: true,
      },
    });
    assert.equal(edit.status, 200);
    assert.equal(edit.data.post.title, 'Workshop (Updated)');
    assert.equal(fcmCalls.length, 1);

    // Daily limit: 9 more posts succeed (total 10), 11th fails 429.
    for (let i = 2; i <= 10; i++) {
      const p = await callWorker('POST', '/club/posts', {
        token: 'student_a',
        body: {
          clubId: 'austpic',
          kind: 'announcement',
          title: `Post ${i}`,
          notify: false,
          requestId: `req_daily_limit_${i}`,
        },
      });
      assert.equal(p.status, 200);
    }
    const eleventh = await callWorker('POST', '/club/posts', {
      token: 'student_a',
      body: {
        clubId: 'austpic',
        kind: 'announcement',
        title: 'Post 11',
        notify: false,
        requestId: 'req_daily_limit_11',
      },
    });
    assert.equal(eleventh.status, 429);

    // Leave club: posts stay active, access revoked.
    assert.equal(
      (await callWorker('POST', '/club/leave', { token: 'student_a', body: { clubId: 'austpic' } })).status,
      200,
    );
    const afterLeave = await getRawDoc(`clubs/austpic/posts/${first.data.post.id}`);
    assert.equal(afterLeave.fields.status.stringValue, 'active');
    assert.equal(
      (
        await callWorker('POST', '/club/posts/update', {
          token: 'student_a',
          body: { clubId: 'austpic', postId: first.data.post.id, title: 'No' },
        })
      ).status,
      403,
    );

    // Admin can remove any post; doc is retained with status: 'removed'.
    const adminRm = await callWorker('POST', '/club/posts/remove', {
      token: 'real_admin',
      body: { clubId: 'austpic', postId: first.data.post.id },
    });
    assert.equal(adminRm.status, 200);
    const afterRm = await getRawDoc(`clubs/austpic/posts/${first.data.post.id}`);
    assert.equal(afterRm.fields.status.stringValue, 'removed');
  });

  it('validates poster uploads (magic bytes, size, public URL) and post field rules', async () => {
    const picCode = await generateClubCode('austpic');
    const rcCode = await generateClubCode('austrc');
    await joinClub('student_a', picCode);
    await joinClub('student_b', rcCode);

    // Spoofed bytes rejected.
    assert.equal(
      (
        await callWorker('POST', '/club/posters/upload', {
          token: 'student_a',
          headers: { 'X-Club-Id': 'austpic', 'Content-Type': 'image/jpeg' },
          rawBody: new TextEncoder().encode('not-an-image'),
        })
      ).status,
      400,
    );

    // >2 MB rejected.
    const oversized = new Uint8Array(2 * 1024 * 1024 + 10);
    oversized.set(VALID_JPEG, 0);
    assert.equal(
      (
        await callWorker('POST', '/club/posters/upload', {
          token: 'student_a',
          headers: { 'X-Club-Id': 'austpic' },
          rawBody: oversized,
        })
      ).status,
      413,
    );

    // Private blob URL rejected (502).
    blobUploadOverride = async (pathname) => ({
      url: `https://secret.private.blob.vercel-storage.com/${pathname}`,
    });
    assert.equal(
      (
        await callWorker('POST', '/club/posters/upload', {
          token: 'student_a',
          headers: { 'X-Club-Id': 'austpic' },
          rawBody: VALID_WEBP,
        })
      ).status,
      502,
    );
    blobUploadOverride = null;

    // Valid JPEG (raw), PNG (multipart), WebP (raw) succeed.
    const jpgUp = await callWorker('POST', '/club/posters/upload', {
      token: 'student_a',
      headers: { 'X-Club-Id': 'austpic' },
      rawBody: VALID_JPEG,
    });
    assert.equal(jpgUp.status, 200);
    assert.ok(jpgUp.data.posterUrl.includes('.public.blob.vercel-storage.com/'));

    const form = new FormData();
    form.set('clubId', 'austpic');
    form.set('file', new File([VALID_PNG], 'poster.png', { type: 'image/png' }));
    const pngUp = await callWorker('POST', '/club/posters/upload', {
      token: 'student_a',
      rawBody: form,
    });
    assert.equal(pngUp.status, 200);

    const webpUp = await callWorker('POST', '/club/posters/upload', {
      token: 'student_a',
      headers: { 'X-Club-Id': 'austpic' },
      rawBody: VALID_WEBP,
    });
    assert.equal(webpUp.status, 200);

    // Direct posterUrl rejected.
    assert.equal(
      (
        await callWorker('POST', '/club/posts', {
          token: 'student_a',
          body: {
            clubId: 'austpic',
            kind: 'poster',
            title: 'Direct URL',
            posterUrl: 'https://evil.example/a.jpg',
            requestId: 'req_direct_url_1',
          },
        })
      ).status,
      400,
    );

    // Cross-club posterId rejected.
    assert.equal(
      (
        await callWorker('POST', '/club/posts', {
          token: 'student_b',
          body: {
            clubId: 'austrc',
            kind: 'poster',
            title: 'Steal poster',
            posterId: jpgUp.data.posterId,
            requestId: 'req_steal_poster_1',
          },
        })
      ).status,
      400,
    );

    // Field length limits.
    assert.equal(
      (
        await callWorker('POST', '/club/posts', {
          token: 'student_a',
          body: {
            clubId: 'austpic',
            kind: 'announcement',
            title: 'x'.repeat(81),
            requestId: 'req_long_title_1',
          },
        })
      ).status,
      400,
    );
    assert.equal(
      (
        await callWorker('POST', '/club/posts', {
          token: 'student_a',
          body: {
            clubId: 'austpic',
            kind: 'announcement',
            title: 'Valid',
            details: 'x'.repeat(1001),
            requestId: 'req_long_details_1',
          },
        })
      ).status,
      400,
    );
    assert.equal(
      (
        await callWorker('POST', '/club/posts', {
          token: 'student_a',
          body: {
            clubId: 'austpic',
            kind: 'announcement',
            title: 'Valid',
            place: 'x'.repeat(81),
            requestId: 'req_long_place_1',
          },
        })
      ).status,
      400,
    );

    // Valid poster post saves the server-minted public URL.
    const posterPost = await callWorker('POST', '/club/posts', {
      token: 'student_a',
      body: {
        clubId: 'austpic',
        kind: 'poster',
        title: 'Software Engineering Fest',
        posterId: jpgUp.data.posterId,
        notify: true,
        requestId: 'req_valid_poster_1',
      },
    });
    assert.equal(posterPost.status, 200);
    assert.equal(posterPost.data.post.posterUrl, jpgUp.data.posterUrl);
  });

  it('supports GET /admin/club/code decryption, legacy codes, KV media fallback, club logos, and announcement posters', async () => {
    const kvEnv = { ...TEST_ENV, VERCEL_CLUB_POSTERS_BLOB_TOKEN: '' };

    // Non-admin blocked from reading active code.
    assert.equal(
      (await callWorker('GET', '/admin/club/code?clubId=austpic', { token: 'student_a' })).status,
      403,
    );

    // Initially no active code.
    const emptyCode = await callWorker('GET', '/admin/club/code?clubId=austpic', {
      token: 'real_admin',
    });
    assert.equal(emptyCode.status, 200);
    assert.equal(emptyCode.data.code, null);
    assert.equal(emptyCode.data.hasLegacyCode, false);

    // Generate code -> GET returns exact decrypted code.
    const generated = await generateClubCode('austpic');
    const fetched = await callWorker('GET', '/admin/club/code?clubId=austpic', {
      token: 'real_admin',
    });
    assert.equal(fetched.status, 200);
    assert.equal(fetched.data.code, generated);
    assert.equal(fetched.data.hasLegacyCode, false);

    // Rotate code -> GET returns new code; old doc no longer carries codeEncrypted.
    const rotated = await generateClubCode('austpic');
    assert.notEqual(rotated, generated);
    const fetched2 = await callWorker('GET', '/admin/club/code?clubId=austpic', {
      token: 'real_admin',
    });
    assert.equal(fetched2.data.code, rotated);

    // Legacy active code without codeEncrypted reports hasLegacyCode: true.
    await seedDoc('clubCodes/legacyhash001', {
      clubId: { stringValue: 'austidc' },
      active: { booleanValue: true },
      createdAt: { timestampValue: '2026-12-26T08:00:00.000Z' },
    });
    const legacy = await callWorker('GET', '/admin/club/code?clubId=austidc', {
      token: 'real_admin',
    });
    assert.equal(legacy.status, 200);
    assert.equal(legacy.data.code, null);
    assert.equal(legacy.data.hasLegacyCode, true);

    // Club logo upload via KV fallback (no Vercel Blob token).
    const logoUp = await callWorker('POST', '/admin/club/logo/upload', {
      token: 'real_admin',
      env: kvEnv,
      headers: { 'X-Club-Id': 'austdc' },
      rawBody: VALID_PNG,
    });
    assert.equal(logoUp.status, 200);
    assert.ok(logoUp.data.logoUrl.startsWith('https://worker.test/media/club-logos/austdc/'));

    // Public GET /media/... serves image bytes with immutable cache header; rejects traversal.
    const mediaPath = new URL(logoUp.data.logoUrl).pathname;
    const mediaRes = await handleRequest(new Request(`https://worker.test${mediaPath}`), kvEnv, makeDeps());
    assert.equal(mediaRes.status, 200);
    assert.equal(mediaRes.headers.get('Content-Type'), 'image/png');
    assert.ok(mediaRes.headers.get('Cache-Control')?.includes('immutable'));
    assert.equal(
      (await handleRequest(new Request('https://worker.test/media/club-logos/../secret.png'), kvEnv, makeDeps())).status,
      404,
    );

    // Create club with logoId + generateCode, verify GET /admin/club/code & clearLogo on update.
    const created = await callWorker('POST', '/admin/club/create', {
      token: 'real_admin',
      env: kvEnv,
      body: {
        name: 'AUSTDC',
        description: 'Debating Club',
        icon: 'flag',
        color: '#3F4F6B',
        logoId: logoUp.data.logoId,
        generateCode: true,
      },
    });
    assert.equal(created.status, 200);
    assert.equal(created.data.club.logoUrl, logoUp.data.logoUrl);
    const dcFetched = await callWorker('GET', '/admin/club/code?clubId=austdc', {
      token: 'real_admin',
    });
    assert.equal(dcFetched.data.code, created.data.code);

    const cleared = await callWorker('POST', '/admin/club/update', {
      token: 'real_admin',
      env: kvEnv,
      body: {
        clubId: 'austdc',
        name: 'AUSTDC',
        description: 'Debating Club',
        icon: 'flag',
        color: '#3F4F6B',
        clearLogo: true,
      },
    });
    assert.equal(cleared.status, 200);
    assert.equal(cleared.data.club.logoUrl, null);

    // Coordinator uploads poster via KV fallback and attaches/removes it on an announcement.
    await joinClub('student_a', rotated);
    const kvPoster = await callWorker('POST', '/club/posters/upload', {
      token: 'student_a',
      env: kvEnv,
      headers: { 'X-Club-Id': 'austpic' },
      rawBody: VALID_JPEG,
    });
    assert.equal(kvPoster.status, 200);
    assert.ok(kvPoster.data.posterUrl.startsWith('https://worker.test/media/club-posters/austpic/'));

    const annWithPoster = await callWorker('POST', '/club/posts', {
      token: 'student_a',
      env: kvEnv,
      body: {
        clubId: 'austpic',
        kind: 'announcement',
        title: 'Orientation',
        posterId: kvPoster.data.posterId,
        notify: false,
        requestId: 'req_ann_poster_01',
      },
    });
    assert.equal(annWithPoster.status, 200);
    assert.equal(annWithPoster.data.post.posterUrl, kvPoster.data.posterUrl);

    const annCleared = await callWorker('POST', '/club/posts/update', {
      token: 'student_a',
      env: kvEnv,
      body: {
        clubId: 'austpic',
        postId: annWithPoster.data.post.id,
        title: 'Orientation (No Poster)',
        details: '',
        place: '',
        removePoster: true,
      },
    });
    assert.equal(annCleared.status, 200);
    assert.equal(annCleared.data.post.posterUrl, null);
  });

  it('updates department default followed clubs via POST /admin/club/department-defaults', async () => {
    assert.equal(
      (
        await callWorker('POST', '/admin/club/department-defaults', {
          token: 'student_a',
          body: { department: 'cse', clubIds: ['austpic'] },
        })
      ).status,
      403,
    );

    const res = await callWorker('POST', '/admin/club/department-defaults', {
      token: 'real_admin',
      body: { department: 'cse', clubIds: ['austpic', 'austrc'] },
    });
    assert.equal(res.status, 200);
    assert.deepEqual(res.data.clubIds.sort(), ['austpic', 'austrc']);

    const picDoc = await getRawDoc('clubs/austpic');
    const idcDoc = await getRawDoc('clubs/austidc');
    const picDepts = (picDoc.fields.defaultDepartments.arrayValue?.values ?? []).map((v) => v.stringValue);
    const idcDepts = (idcDoc.fields.defaultDepartments.arrayValue?.values ?? []).map((v) => v.stringValue);
    assert.equal(picDepts.includes('cse'), true);
    assert.equal(idcDepts.includes('cse'), false);
    assert.equal(idcDepts.includes('eee'), true);
  });
});

describe('Phase 2 administrative transactions', () => {
  const origin = 'spring2026_cse_3-2_a';
  const destination = 'spring2026_cse_3-2_b';
  const quizId = 'phase2_quiz';
  const quizPath = (section) => `sections/${section}/quizzes/${quizId}`;
  const ownerPath = 'quizOwners/' + quizId;

  async function seedQuiz(date, section = origin) {
    await seedDoc(quizPath(section), {
      subjectName: { stringValue: 'Distributed Systems' },
      topic: { stringValue: 'Transactions' },
      dateTime: { timestampValue: date },
      createdByUid: { stringValue: 'student_a' },
      createdAt: { timestampValue: '2026-12-24T08:00:00Z' },
      status: { stringValue: 'active' },
      reportCount: { integerValue: '1' },
    });
    await seedDoc(quizPath(section) + '/reports/student_b', {
      reason: { stringValue: 'wrong_date' },
      createdAt: { timestampValue: '2026-12-24T09:00:00Z' },
    });
    await seedDoc(ownerPath, {
      sectionKey: { stringValue: section },
      createdByUid: { stringValue: 'student_a' },
      ownerHash: { stringValue: 'fixture-owner' },
    });
  }

  it('moves and deletes a quiz with its reports and ownership record', async () => {
    await seedQuiz('2027-01-02T08:00:00Z');
    const body = { sectionKey: origin, targetSectionKey: destination, quizId };
    const forbidden = await callWorker('POST', '/admin/quiz/move', { token: 'student_a', body });
    assert.equal(forbidden.status, 403);
    assert.ok(await getRawDoc(quizPath(origin)));
    const moved = await callWorker('POST', '/admin/quiz/move', { token: 'real_admin', body });
    assert.equal(moved.status, 200, JSON.stringify(moved.data));
    assert.equal(await getRawDoc(quizPath(origin)), null);
    assert.equal(await getRawDoc(quizPath(origin) + '/reports/student_b'), null);
    const quiz = await getRawDoc(quizPath(destination));
    assert.equal(quiz.fields.createdByUid.stringValue, 'student_a');
    assert.equal(quiz.fields.reportCount.integerValue, '0');
    assert.equal((await getRawDoc(ownerPath)).fields.sectionKey.stringValue, destination);
    assert.equal((await callWorker('POST', '/admin/quiz/move', { token: 'real_admin', body })).status, 200);
    const removed = await callWorker('POST', '/admin/quiz/delete', {
      token: 'real_admin',
      body: { sectionKey: destination, quizId },
    });
    assert.equal(removed.status, 200, JSON.stringify(removed.data));
    assert.equal(await getRawDoc(quizPath(destination)), null);
    assert.equal(await getRawDoc(ownerPath), null);
  });

  it('clears reports, then prunes an expired quiz with its owner', async () => {
    await seedQuiz('2026-12-22T08:00:00Z');
    const cleared = await callWorker('POST', '/admin/quiz/clear-reports', {
      token: 'real_admin',
      body: { sectionKey: origin, quizId },
    });
    assert.equal(cleared.status, 200, JSON.stringify(cleared.data));
    assert.equal(await getRawDoc(quizPath(origin) + '/reports/student_b'), null);
    assert.equal((await getRawDoc(quizPath(origin))).fields.reportCount.integerValue, '0');
    assert.equal(await cleanupExpiredQuizzes(TEST_ENV, makeDeps()), 1);
    assert.equal(await getRawDoc(quizPath(origin)), null);
    assert.equal(await getRawDoc(ownerPath), null);
  });

  it('removes a legacy orphan without removing the owner of an existing quiz', async () => {
    await seedQuiz('2027-01-02T08:00:00Z');
    await seedDoc('quizOwners/orphaned_quiz', {
      sectionKey: { stringValue: origin },
      createdAt: { timestampValue: '2026-12-20T09:00:00Z' },
    });
    assert.equal(await cleanupOrphanQuizOwners(TEST_ENV, makeDeps()), 1);
    assert.equal(await getRawDoc('quizOwners/orphaned_quiz'), null);
    assert.ok(await getRawDoc(ownerPath));
  });

  it('limits feedback before auth and stores an admin inbox submission without ntfy', async () => {
    const options = {
      token: 'student_a',
      body: {
        senderName: 'AUST Student',
        category: 'Bug report',
        subject: 'Missing details',
        message: 'The details did not load.',
      },
      headers: { 'CF-Connecting-IP': '192.0.2.1' },
    };
    const limited = await callWorker('POST', '/feedback', {
      ...options,
      env: { ...TEST_ENV, FEEDBACK_RATE_LIMIT: { limit: async () => ({ success: false }) } },
    });
    assert.equal(limited.status, 429);
    const received = await callWorker('POST', '/feedback', options);
    assert.equal(received.status, 200, JSON.stringify(received.data));
    const inbox = await fetch(DOCS_URL + '/feedback', { headers: { Authorization: 'Bearer owner' } });
    assert.ok(inbox.ok);
    const records = (await inbox.json()).documents;
    assert.equal(records.length, 1);
    assert.equal(records[0].fields.subject.stringValue, options.body.subject);
    assert.equal(records[0].fields.status.stringValue, 'open');
    assert.equal(records[0].fields.senderName, undefined);
    const id = records[0].name.split('/').at(-1);
    const resolved = await callWorker('POST', '/admin/feedback/resolve', {
      token: 'real_admin', body: { id, resolved: true },
    });
    assert.equal(resolved.status, 200, JSON.stringify(resolved.data));
    assert.equal((await getRawDoc('feedback/' + id)).fields.status.stringValue, 'resolved');
  });

  it('lets active admins create and edit official posts without joining a club', async () => {
    const post = {
      clubId: 'austpic', kind: 'announcement', requestId: 'admin_official_post',
      title: 'Official club post', details: 'First draft', notify: false,
    };
    const denied = await callWorker('POST', '/admin/club/posts', {
      token: 'non_admin_pw', body: post,
    });
    assert.equal(denied.status, 403);
    const created = await callWorker('POST', '/admin/club/posts', {
      token: 'real_admin', body: post,
    });
    assert.equal(created.status, 200, JSON.stringify(created.data));
    const postId = created.data.post.id;
    const updated = await callWorker('POST', '/admin/club/posts/update', {
      token: 'real_admin', body: { ...post, postId, details: 'Edited by an admin' },
    });
    assert.equal(updated.status, 200, JSON.stringify(updated.data));
    assert.equal(updated.data.post.details, 'Edited by an admin');
    assert.equal(fcmCalls.length, 0);
    const audit = await fetch(DOCS_URL + '/adminAuditLogs', {
      headers: { Authorization: 'Bearer owner' },
    });
    const actions = (await audit.json()).documents.map((doc) => doc.fields.action.stringValue).sort();
    assert.deepEqual(actions, ['club.post_create', 'club.post_edit']);
  });

  it('deactivates a club with over 500 active posts and resumes the cascade', async () => {
    const club = 'clubs/austpic';
    for (let offset = 0; offset < 505; offset += 100) {
      const length = Math.min(100, 505 - offset);
      const writes = Array.from({ length }, (_, index) => ({
        update: {
          name: `projects/${PROJECT_ID}/databases/(default)/documents/${club}/posts/post_${offset + index}`,
          fields: { status: { stringValue: 'active' } },
        },
      }));
      const seed = await fetch(`${DOCS_URL}:commit`, {
        method: 'POST',
        headers: { Authorization: 'Bearer owner', 'Content-Type': 'application/json' },
        body: JSON.stringify({ writes }),
      });
      assert.ok(seed.ok);
    }
    const options = { token: 'real_admin', body: { clubId: 'austpic', confirmName: 'AUSTPIC' } };
    const removed = await callWorker('POST', '/admin/club/delete', options);
    assert.equal(removed.status, 200, JSON.stringify(removed.data));
    assert.equal(removed.data.pending, true);
    assert.equal(removed.data.removedPosts, 400);
    assert.equal((await getRawDoc(club)).fields.active.booleanValue, false);
    const resumed = await callWorker('POST', '/admin/club/delete', options);
    assert.equal(resumed.status, 200, JSON.stringify(resumed.data));
    assert.equal(resumed.data.pending, false);
    assert.equal(resumed.data.removedPosts, 105);
    assert.equal((await getRawDoc(club + '/posts/post_504')).fields.status.stringValue, 'removed');
  });
});
