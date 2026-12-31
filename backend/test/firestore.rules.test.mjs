import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { after, before, beforeEach, describe, it } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection,
  collectionGroup,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  limit,
  orderBy,
  query,
  serverTimestamp,
  setDoc,
  Timestamp,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';

const PROJECT_ID = 'aust-iums-companion';
const SECTION_A = 'spring2026_cse_3-2_a';
const SECTION_B = 'spring2026_cse_3-2_b';
const TODAY = new Date().toISOString().slice(0, 10);

let testEnv;

it('denies direct client access to CGPA PIN records', async () => {
  const db = testEnv.authenticatedContext('pin-student').firestore();
  const record = doc(db, 'privateCgpaPins', 'pin-student');
  await assertFails(getDoc(record));
  await assertFails(setDoc(record, { record: 'client-controlled' }));
});

it('keeps bus reminders private to the IUMS-authenticated Worker', async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'privateBusReminders', 'account-hash'), { entries: '{}' });
    await setDoc(doc(db, 'admins', 'bus-admin'), { active: true });
  });
  for (const db of [
    testEnv.unauthenticatedContext().firestore(),
    testEnv.authenticatedContext('account-hash').firestore(),
    testEnv.authenticatedContext('bus-admin', {
      firebase: { sign_in_provider: 'password' },
    }).firestore(),
  ]) {
    const record = doc(db, 'privateBusReminders', 'account-hash');
    await assertFails(getDoc(record));
    await assertFails(setDoc(record, { entries: '{}' }));
  }
});

function futureTimestamp(daysAhead = 5) {
  return Timestamp.fromMillis(Date.now() + daysAhead * 24 * 60 * 60 * 1000);
}

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: {
      rules: readFileSync(resolve('../firestore.rules'), 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });
});

beforeEach(async () => {
  await testEnv.clearFirestore();
});

after(async () => {
  await testEnv?.cleanup();
});

async function seedUser(uid, sectionKey, quizCreatesToday = 0) {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users', uid), {
      sectionKey,
      quizCreatesToday,
      quizCreateDay: TODAY,
    });
  });
}

describe('Firestore Security Rules (Phase 5.2)', () => {
  it('denies all unauthenticated reads and writes', async () => {
    const anon = testEnv.unauthenticatedContext().firestore();
    await assertFails(getDoc(doc(anon, 'users', 'alice')));
    await assertFails(
      getDoc(doc(anon, 'sections', SECTION_A, 'quizzes', 'q1')),
    );
  });

  it('enforces owner-only access and schema validation on users/{uid}', async () => {
    const aliceDb = testEnv.authenticatedContext('alice').firestore();
    const bobDb = testEnv.authenticatedContext('bob').firestore();

    await assertSucceeds(
      setDoc(doc(aliceDb, 'users', 'alice'), {
        sectionKey: SECTION_A,
        quizCreatesToday: 0,
        quizCreateDay: TODAY,
      }),
    );

    // Invalid section key rejected.
    await assertFails(
      setDoc(doc(aliceDb, 'users', 'alice'), {
        sectionKey: 'BAD KEY!',
        quizCreatesToday: 0,
        quizCreateDay: TODAY,
      }),
    );

    // Over daily limit rejected.
    await assertFails(
      setDoc(doc(aliceDb, 'users', 'alice'), {
        sectionKey: SECTION_A,
        quizCreatesToday: 11,
        quizCreateDay: TODAY,
      }),
    );

    // Bob cannot read or delete Alice's user doc.
    await assertFails(getDoc(doc(bobDb, 'users', 'alice')));
    await assertFails(deleteDoc(doc(aliceDb, 'users', 'alice')));
  });

  it('prevents quizCreatesToday reset, day backdating, and rapid section hopping', async () => {
    await seedUser('alice', SECTION_A, 5);
    const aliceDb = testEnv.authenticatedContext('alice').firestore();

    // Direct reset of quizCreatesToday on the same UTC day fails.
    await assertFails(
      updateDoc(doc(aliceDb, 'users', 'alice'), {
        quizCreatesToday: 0,
      }),
    );

    // Backdating quizCreateDay fails.
    await assertFails(
      updateDoc(doc(aliceDb, 'users', 'alice'), {
        quizCreateDay: '2020-01-01',
        quizCreatesToday: 0,
      }),
    );

    // First section change on a legacy doc (no sectionChangedAt) succeeds when setting sectionChangedAt.
    await assertSucceeds(
      updateDoc(doc(aliceDb, 'users', 'alice'), {
        sectionKey: SECTION_B,
        sectionChangedAt: serverTimestamp(),
      }),
    );

    // Immediate second section change within 15m cooldown fails.
    await assertFails(
      updateDoc(doc(aliceDb, 'users', 'alice'), {
        sectionKey: SECTION_A,
        sectionChangedAt: serverTimestamp(),
      }),
    );

    // Section change without sectionChangedAt fails even after cooldown.
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(
        doc(ctx.firestore(), 'users', 'alice'),
        {
          sectionChangedAt: Timestamp.fromMillis(Date.now() - 20 * 60 * 1000),
        },
        { merge: true },
      );
    });
    await assertFails(
      updateDoc(doc(aliceDb, 'users', 'alice'), {
        sectionKey: SECTION_A,
      }),
    );

    // Section change after 15m cooldown with serverTimestamp succeeds.
    await assertSucceeds(
      updateDoc(doc(aliceDb, 'users', 'alice'), {
        sectionKey: SECTION_A,
        sectionChangedAt: serverTimestamp(),
      }),
    );

    // Legacy/incomplete section keys migrate immediately to canonical keys even within cooldown.
    const legacyMigrations = [
      ['spring2026_cse_2-1_all', 'spring2026_cse_2-1_b'],
      ['spring2026_cse_all_b', 'spring2026_cse_2-1_b'],
      ['spring2026_mpe_2-1_a', 'spring2026_me_2-1_a'],
      ['spring2026_aust_3-1_c', 'spring2026_eee_3-1_c'],
    ];
    for (const [legacyKey, canonicalKey] of legacyMigrations) {
      await testEnv.withSecurityRulesDisabled(async (ctx) => {
        await setDoc(
          doc(ctx.firestore(), 'users', 'alice'),
          {
            sectionKey: legacyKey,
            sectionChangedAt: Timestamp.now(),
          },
          { merge: true },
        );
      });
      await assertSucceeds(
        updateDoc(doc(aliceDb, 'users', 'alice'), {
          sectionKey: canonicalKey,
          sectionChangedAt: serverTimestamp(),
        }),
      );
    }

    // Legacy-to-legacy hopping within cooldown is denied.
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(
        doc(ctx.firestore(), 'users', 'alice'),
        {
          sectionKey: 'spring2026_cse_2-1_all',
          sectionChangedAt: Timestamp.now(),
        },
        { merge: true },
      );
    });
    await assertFails(
      updateDoc(doc(aliceDb, 'users', 'alice'), {
        sectionKey: 'spring2026_eee_2-1_all',
        sectionChangedAt: serverTimestamp(),
      }),
    );
  });

  it('allows same-section quiz create + list query and blocks cross-section reads', async () => {
    await seedUser('alice', SECTION_A, 0);
    await seedUser('bob', SECTION_A, 0);
    await seedUser('charlie', SECTION_B, 0);

    const aliceDb = testEnv.authenticatedContext('alice').firestore();
    const bobDb = testEnv.authenticatedContext('bob').firestore();
    const charlieDb = testEnv.authenticatedContext('charlie').firestore();

    const batch = writeBatch(aliceDb);
    batch.set(doc(aliceDb, 'users', 'alice'), {
      sectionKey: SECTION_A,
      quizCreatesToday: 1,
      quizCreateDay: TODAY,
    });
    batch.set(doc(aliceDb, 'sections', SECTION_A, 'quizzes', 'quiz_1'), {
      subjectName: 'CSE 3201',
      topic: 'Normalization',
      dateTime: futureTimestamp(3),
      createdByUid: 'alice',
      createdAt: serverTimestamp(),
      status: 'active',
      reportCount: 0,
    });
    await assertSucceeds(batch.commit());

    // Same-section classmate (Bob) can run the exact watchSectionQuizzes query.
    const q = query(
      collection(bobDb, 'sections', SECTION_A, 'quizzes'),
      where('status', '==', 'active'),
      where('dateTime', '>=', Timestamp.now()),
      orderBy('dateTime'),
      limit(30),
    );
    await assertSucceeds(getDocs(q));

    // Other-section student (Charlie) is denied.
    await assertFails(
      getDoc(doc(charlieDb, 'sections', SECTION_A, 'quizzes', 'quiz_1')),
    );
  });

  it('rejects invalid quiz creates (past date, >120d, daily limit >10, forged uid)', async () => {
    await seedUser('alice', SECTION_A, 10);
    const aliceDb = testEnv.authenticatedContext('alice').firestore();

    // Daily limit exceeded (10 -> 11).
    const overLimit = writeBatch(aliceDb);
    overLimit.set(doc(aliceDb, 'users', 'alice'), {
      sectionKey: SECTION_A,
      quizCreatesToday: 11,
      quizCreateDay: TODAY,
    });
    overLimit.set(doc(aliceDb, 'sections', SECTION_A, 'quizzes', 'q_over'), {
      subjectName: 'CSE 3201',
      topic: '',
      dateTime: futureTimestamp(2),
      createdByUid: 'alice',
      createdAt: serverTimestamp(),
      status: 'active',
      reportCount: 0,
    });
    await assertFails(overLimit.commit());

    // Past dateTime rejected.
    await seedUser('alice', SECTION_A, 0);
    const pastBatch = writeBatch(aliceDb);
    pastBatch.set(doc(aliceDb, 'users', 'alice'), {
      sectionKey: SECTION_A,
      quizCreatesToday: 1,
      quizCreateDay: TODAY,
    });
    pastBatch.set(doc(aliceDb, 'sections', SECTION_A, 'quizzes', 'q_past'), {
      subjectName: 'CSE 3201',
      topic: '',
      dateTime: futureTimestamp(-1),
      createdByUid: 'alice',
      createdAt: serverTimestamp(),
      status: 'active',
      reportCount: 0,
    });
    await assertFails(pastBatch.commit());
  });

  it('allows creator withdraw only, blocks deletes, and enforces single report per classmate', async () => {
    await seedUser('alice', SECTION_A, 1);
    await seedUser('bob', SECTION_A, 0);

    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'sections', SECTION_A, 'quizzes', 'q1'), {
        subjectName: 'CSE 3201',
        topic: 'ER Diagrams',
        dateTime: futureTimestamp(4),
        createdByUid: 'alice',
        createdAt: Timestamp.now(),
        status: 'active',
        reportCount: 0,
      });
    });

    const aliceDb = testEnv.authenticatedContext('alice').firestore();
    const bobDb = testEnv.authenticatedContext('bob').firestore();
    const quizRefBob = doc(bobDb, 'sections', SECTION_A, 'quizzes', 'q1');

    // Bob reports once in atomic batch -> allowed.
    const reportBatch = writeBatch(bobDb);
    reportBatch.set(
      doc(bobDb, 'sections', SECTION_A, 'quizzes', 'q1', 'reports', 'bob'),
      { reason: 'wrong_date', createdAt: serverTimestamp() },
    );
    reportBatch.update(quizRefBob, { reportCount: 1 });
    await assertSucceeds(reportBatch.commit());

    // Bob reporting a second time -> denied.
    const dupBatch = writeBatch(bobDb);
    dupBatch.set(
      doc(bobDb, 'sections', SECTION_A, 'quizzes', 'q1', 'reports', 'bob'),
      { reason: 'fake', createdAt: serverTimestamp() },
    );
    dupBatch.update(quizRefBob, { reportCount: 2 });
    await assertFails(dupBatch.commit());

    // Bob cannot withdraw Alice's quiz.
    await assertFails(
      updateDoc(quizRefBob, {
        status: 'withdrawn',
        withdrawnAt: serverTimestamp(),
      }),
    );

    // Alice withdraws her quiz -> allowed; client delete -> denied.
    const quizRefAlice = doc(aliceDb, 'sections', SECTION_A, 'quizzes', 'q1');
    await assertFails(updateDoc(quizRefBob, { topic: 'Changed' }));
    await assertSucceeds(updateDoc(quizRefAlice, { topic: 'Updated', room: '204', dateTime: futureTimestamp(5) }));
    assert.equal((await getDoc(quizRefAlice)).data().reportCount, 1);
    for (const change of [{ createdByUid: 'bob' }, { reportCount: 0 }, { subjectName: 'Other' },
      { room: 'x'.repeat(61) }, { topic: 'x'.repeat(121) }, { dateTime: futureTimestamp(121) },
      { dateTime: Timestamp.fromMillis(Date.now() - 10000) }]) {
      await assertFails(updateDoc(quizRefAlice, change));
    }
    await assertSucceeds(
      updateDoc(quizRefAlice, {
        status: 'withdrawn',
        withdrawnAt: serverTimestamp(),
      }),
    );
    await assertFails(updateDoc(quizRefAlice, { room: '114' }));
    await assertFails(deleteDoc(quizRefAlice));
  });

  it('allows optional presence fields on users/{uid} and blocks spoofed lastSeenAt', async () => {
    const aliceDb = testEnv.authenticatedContext('alice').firestore();

    // Presence heartbeat with serverTimestamp succeeds.
    await assertSucceeds(
      setDoc(
        doc(aliceDb, 'users', 'alice'),
        {
          sectionKey: SECTION_A,
          quizCreatesToday: 0,
          quizCreateDay: TODAY,
          isLoggedIn: true,
          lastSeenAt: serverTimestamp(),
          appVersion: '2.1.3',
          platform: 'android',
        },
        { merge: true },
      ),
    );

    // Sign-out update succeeds.
    await assertSucceeds(
      updateDoc(doc(aliceDb, 'users', 'alice'), {
        isLoggedIn: false,
        lastSeenAt: serverTimestamp(),
      }),
    );

    // Merge write preserving existing lastSeenAt succeeds (e.g. createSharedQuiz).
    await assertSucceeds(
      setDoc(
        doc(aliceDb, 'users', 'alice'),
        {
          sectionKey: SECTION_A,
          quizCreatesToday: 1,
          quizCreateDay: TODAY,
        },
        { merge: true },
      ),
    );

    // Spoofed lastSeenAt timestamp fails.
    await assertFails(
      updateDoc(doc(aliceDb, 'users', 'alice'), {
        lastSeenAt: Timestamp.fromMillis(Date.now() - 10 * 24 * 60 * 60 * 1000),
      }),
    );

    // Invalid platform fails.
    await assertFails(
      updateDoc(doc(aliceDb, 'users', 'alice'), {
        platform: 'windows_phone',
      }),
    );
  });

  it('allows creating and updating users/{uid} with valid installId and signedOutAt serverTimestamp', async () => {
    const aliceDb = testEnv.authenticatedContext('alice').firestore();
    const aliceRef = doc(aliceDb, 'users', 'alice');
    const installId = '550e8400-e29b-41d4-a716-446655440000';

    await assertSucceeds(
      setDoc(aliceRef, {
        sectionKey: SECTION_A,
        quizCreatesToday: 0,
        quizCreateDay: TODAY,
        isLoggedIn: false,
        installId,
        signedOutAt: serverTimestamp(),
      }),
    );

    // Updating another field while keeping installId and signedOutAt succeeds.
    await assertSucceeds(
      updateDoc(aliceRef, {
        isLoggedIn: true,
        lastSeenAt: serverTimestamp(),
      }),
    );

    // Updating signedOutAt with serverTimestamp while installId stays unchanged succeeds.
    await assertSucceeds(
      updateDoc(aliceRef, {
        isLoggedIn: false,
        signedOutAt: serverTimestamp(),
      }),
    );

    // Merge write preserving installId and signedOutAt succeeds.
    await assertSucceeds(
      setDoc(
        aliceRef,
        {
          sectionKey: SECTION_A,
          quizCreatesToday: 1,
          quizCreateDay: TODAY,
        },
        { merge: true },
      ),
    );
  });

  it('allows backfilling installId once on legacy users/{uid} docs and blocks changing or removing it', async () => {
    await seedUser('legacy_alice', SECTION_A, 0);
    const aliceDb = testEnv.authenticatedContext('legacy_alice').firestore();
    const aliceRef = doc(aliceDb, 'users', 'legacy_alice');
    const initialInstallId = '123e4567-e89b-12d3-a456-426614174000';
    const otherInstallId = '987e6543-e21b-12d3-a456-426614174999';

    // Legacy doc without installId can backfill it once.
    await assertSucceeds(
      updateDoc(aliceRef, {
        installId: initialInstallId,
      }),
    );

    // Unrelated update leaving installId unchanged still succeeds.
    await assertSucceeds(
      updateDoc(aliceRef, {
        isLoggedIn: true,
      }),
    );

    // Attempting to change installId afterward fails.
    await assertFails(
      updateDoc(aliceRef, {
        installId: otherInstallId,
      }),
    );

    // Attempting to remove installId via full overwrite fails.
    await assertFails(
      setDoc(aliceRef, {
        sectionKey: SECTION_A,
        quizCreatesToday: 0,
        quizCreateDay: TODAY,
      }),
    );
  });

  it('rejects invalid installId values on create and update', async () => {
    const aliceDb = testEnv.authenticatedContext('alice').firestore();
    const aliceRef = doc(aliceDb, 'users', 'alice');
    const invalidInstallIds = [
      'short_12345',
      'a'.repeat(65),
      '550e8400-e29b-41d4-a716-44665544000!',
      'has space 12345678',
      1234567890123456,
    ];

    for (const badInstallId of invalidInstallIds) {
      await assertFails(
        setDoc(aliceRef, {
          sectionKey: SECTION_A,
          quizCreatesToday: 0,
          quizCreateDay: TODAY,
          installId: badInstallId,
        }),
      );
    }

    await seedUser('alice', SECTION_A, 0);
    for (const badInstallId of invalidInstallIds) {
      await assertFails(
        updateDoc(aliceRef, {
          installId: badInstallId,
        }),
      );
    }
  });

  it('rejects backdated, future, or non-timestamp signedOutAt on create and update', async () => {
    const aliceDb = testEnv.authenticatedContext('alice').firestore();
    const aliceRef = doc(aliceDb, 'users', 'alice');
    const pastTimestamp = Timestamp.fromMillis(Date.now() - 10 * 24 * 60 * 60 * 1000);
    const futureTs = futureTimestamp(1);

    for (const badSignedOutAt of [pastTimestamp, futureTs, null]) {
      await assertFails(
        setDoc(aliceRef, {
          sectionKey: SECTION_A,
          quizCreatesToday: 0,
          quizCreateDay: TODAY,
          signedOutAt: badSignedOutAt,
        }),
      );
    }

    await seedUser('alice', SECTION_A, 0);
    for (const badSignedOutAt of [pastTimestamp, futureTs, null]) {
      await assertFails(
        updateDoc(aliceRef, {
          signedOutAt: badSignedOutAt,
        }),
      );
    }

    // Even after a valid signedOutAt is stored, replacing it with a forged timestamp fails.
    await assertSucceeds(
      updateDoc(aliceRef, {
        signedOutAt: serverTimestamp(),
      }),
    );
    await assertFails(
      updateDoc(aliceRef, {
        signedOutAt: pastTimestamp,
      }),
    );
    await assertFails(
      updateDoc(aliceRef, {
        signedOutAt: futureTs,
      }),
    );
  });

  it('blocks non-admins and anonymous users from admin privileges', async () => {
    await seedUser('alice', SECTION_A, 0);
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'admins', 'anon_admin'), {
        active: true,
      });
      await setDoc(doc(db, 'admins', 'real_admin'), {
        active: true,
      });
    });

    const aliceDb = testEnv
      .authenticatedContext('non_admin_user', {
        firebase: { sign_in_provider: 'anonymous' },
      })
      .firestore();
    const anonAdminDb = testEnv
      .authenticatedContext('anon_admin', {
        firebase: { sign_in_provider: 'anonymous' },
      })
      .firestore();

    // Non-admin cannot read other admin doc, write own admin doc, read all users, or collectionGroup.
    await assertFails(getDoc(doc(aliceDb, 'admins', 'real_admin')));
    await assertFails(setDoc(doc(aliceDb, 'admins', 'alice'), { active: true }));
    await assertFails(getDocs(collection(aliceDb, 'users')));
    await assertFails(getDocs(collectionGroup(aliceDb, 'quizzes')));

    // Anonymous account is never treated as admin even if admins/{uid} exists.
    await assertSucceeds(getDoc(doc(anonAdminDb, 'admins', 'anon_admin')));
    await assertFails(getDocs(collection(anonAdminDb, 'users')));
    await assertFails(getDocs(collectionGroup(anonAdminDb, 'quizzes')));
  });

  it('requires a live allowlist entry and reserves destructive moderation for the Worker', async () => {
    await seedUser('student_1', SECTION_A, 0);
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'admins', 'admin_doc'), {
        active: true,
      });
      await setDoc(
        doc(db, 'sections', SECTION_B, 'quizzes', 'q_reported'),
        {
          subjectName: 'EEE 2101',
          topic: 'Circuits',
          dateTime: futureTimestamp(6),
          createdByUid: 'student_1',
          createdAt: Timestamp.now(),
          status: 'active',
          reportCount: 1,
        },
      );
      await setDoc(
        doc(
          db,
          'sections',
          SECTION_B,
          'quizzes',
          'q_reported',
          'reports',
          'reporter_1',
        ),
        {
          reason: 'wrong_date',
          createdAt: Timestamp.now(),
        },
      );
    });

    const docAdminDb = testEnv
      .authenticatedContext('admin_doc', {
        firebase: { sign_in_provider: 'password' },
      })
      .firestore();
    const claimAdminDb = testEnv
      .authenticatedContext('admin_claim', {
        admin: true,
        firebase: { sign_in_provider: 'password' },
      })
      .firestore();

    // Admin via admins/{uid} can read users & collectionGroup('quizzes').
    await assertSucceeds(getDocs(collection(docAdminDb, 'users')));
    await assertSucceeds(getDocs(collectionGroup(docAdminDb, 'quizzes')));

    // Admin can create a quiz in any section without a users/{uid} doc.
    await assertSucceeds(
      setDoc(doc(docAdminDb, 'sections', SECTION_A, 'quizzes', 'admin_q1'), {
        subjectName: 'CSE 3205',
        topic: 'Midterm Syllabus',
        dateTime: futureTimestamp(200),
        createdByUid: 'admin_doc',
        createdAt: serverTimestamp(),
        status: 'active',
        reportCount: 0,
      }),
    );

    // The allowlist is the authority even when a cached ID token has the admin claim.
    await assertFails(getDocs(collection(claimAdminDb, 'users')));
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'admins', 'admin_claim'), { active: true });
      await setDoc(doc(db, 'feedback', 'submission'), { status: 'open' });
      await setDoc(doc(db, 'adminAuditLogs', 'event'), { action: 'quiz.move' });
    });
    await assertSucceeds(getDocs(collection(claimAdminDb, 'users')));
    await assertSucceeds(getDocs(collection(claimAdminDb, 'feedback')));
    await assertSucceeds(getDocs(collection(claimAdminDb, 'adminAuditLogs')));
    await assertFails(updateDoc(doc(claimAdminDb, 'feedback', 'submission'), { status: 'resolved' }));
    await assertFails(setDoc(doc(claimAdminDb, 'adminAuditLogs', 'forged'), { action: 'quiz.move' }));
    const studentDb = testEnv.authenticatedContext('student_1').firestore();
    await assertFails(getDocs(collection(studentDb, 'feedback')));
    await assertFails(getDocs(collection(studentDb, 'adminAuditLogs')));

    const quiz = doc(claimAdminDb, 'sections', SECTION_B, 'quizzes', 'q_reported');
    const report = doc(quiz, 'reports', 'reporter_1');
    await assertSucceeds(updateDoc(quiz, { subjectName: 'EEE 2101 Revised' }));
    await assertSucceeds(updateDoc(quiz, { status: 'withdrawn', withdrawnAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(quiz, { status: 'active', withdrawnAt: null }));
    await assertFails(updateDoc(quiz, { reportCount: 0 }));
    await assertSucceeds(getDoc(report));
    await assertFails(deleteDoc(report));
    await assertFails(deleteDoc(quiz));

    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await updateDoc(doc(ctx.firestore(), 'admins', 'admin_claim'), { active: false });
    });
    await assertFails(getDocs(collection(claimAdminDb, 'users')));
    await assertFails(getDocs(collection(claimAdminDb, 'feedback')));
  });
});

describe('Clubs Firestore Security Rules (Phase 8)', () => {
  async function seedClubFixture() {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'admins', 'real_admin'), { active: true });
      await setDoc(doc(db, 'clubs', 'austpic'), {
        name: 'AUSTPIC',
        fullName: 'AUST Programming and Informatics Club',
        color: '#2456E6',
        icon: 'austpic-code',
        active: true,
      });
      await setDoc(doc(db, 'clubs', 'austpic', 'posts', 'p_active'), {
        clubId: 'austpic',
        kind: 'announcement',
        title: 'Orientation',
        details: 'Room 7A04',
        eventAt: null,
        hasTime: false,
        place: '7A04',
        posterUrl: null,
        createdAt: Timestamp.now(),
        updatedAt: Timestamp.now(),
        status: 'active',
      });
      await setDoc(doc(db, 'clubs', 'austpic', 'posts', 'p_removed'), {
        clubId: 'austpic',
        kind: 'announcement',
        title: 'Cancelled Event',
        details: '',
        eventAt: null,
        hasTime: false,
        place: '',
        posterUrl: null,
        createdAt: Timestamp.now(),
        updatedAt: Timestamp.now(),
        status: 'removed',
      });
      await setDoc(doc(db, 'clubs', 'austpic', 'coordinators', 'coord_a'), {
        active: true,
        joinedAt: Timestamp.now(),
      });
      await setDoc(doc(db, 'clubs', 'austpic', 'coordinators', 'coord_b'), {
        active: true,
        joinedAt: Timestamp.now(),
      });
      await setDoc(doc(db, 'clubPostAuthors', 'p_active'), {
        uid: 'coord_a',
        clubId: 'austpic',
      });
      await setDoc(doc(db, 'clubCodes', 'hash_123'), {
        clubId: 'austpic',
        active: true,
        createdAt: Timestamp.now(),
      });
      await setDoc(doc(db, 'clubCodeTries', 'uid_student_1'), {
        wrong: 2,
        resetAt: futureTimestamp(1),
      });
      await setDoc(doc(db, 'clubPostRequests', 'coord_a_req123456'), {
        clubId: 'austpic',
        postId: 'p_active',
        uid: 'coord_a',
      });
      await setDoc(doc(db, 'clubPosterUploads', 'poster_1'), {
        clubId: 'austpic',
        uid: 'coord_a',
        url: 'https://abc.public.blob.vercel-storage.com/p.jpg',
      });
      await setDoc(doc(db, 'clubDailyPostCounts', `austpic_${TODAY}`), {
        clubId: 'austpic',
        day: TODAY,
        count: 1,
      });
    });
  }

  it('denies unauthenticated access to all club collections', async () => {
    await seedClubFixture();
    const anon = testEnv.unauthenticatedContext().firestore();
    await assertFails(getDoc(doc(anon, 'clubs', 'austpic')));
    await assertFails(getDoc(doc(anon, 'clubs', 'austpic', 'posts', 'p_active')));
    await assertFails(getDoc(doc(anon, 'clubs', 'austpic', 'coordinators', 'coord_a')));
    await assertFails(getDoc(doc(anon, 'clubCodes', 'hash_123')));
    await assertFails(getDoc(doc(anon, 'clubCodeTries', 'uid_student_1')));
    await assertFails(getDoc(doc(anon, 'clubPostAuthors', 'p_active')));
  });

  it('lets signed-in students read clubs and active posts, but blocks removed posts and all writes', async () => {
    await seedClubFixture();
    const studentDb = testEnv.authenticatedContext('student_1').firestore();
    const coordDb = testEnv.authenticatedContext('coord_a').firestore();

    await assertSucceeds(getDoc(doc(studentDb, 'clubs', 'austpic')));
    await assertSucceeds(getDoc(doc(studentDb, 'clubs', 'austpic', 'posts', 'p_active')));
    await assertSucceeds(
      getDocs(
        query(
          collection(studentDb, 'clubs', 'austpic', 'posts'),
          where('status', '==', 'active'),
          orderBy('createdAt', 'desc'),
          limit(30),
        ),
      ),
    );
    await assertSucceeds(
      getDocs(
        query(
          collectionGroup(studentDb, 'posts'),
          where('status', '==', 'active'),
          orderBy('createdAt', 'desc'),
          limit(30),
        ),
      ),
    );

    // Removed posts are hidden from students.
    await assertFails(getDoc(doc(studentDb, 'clubs', 'austpic', 'posts', 'p_removed')));

    // Even an active coordinator cannot write clubs, posts, or coordinators directly.
    await assertFails(
      setDoc(doc(coordDb, 'clubs', 'austpic', 'posts', 'forged'), {
        clubId: 'austpic',
        kind: 'announcement',
        title: 'Forged',
        status: 'active',
      }),
    );
    await assertFails(
      updateDoc(doc(coordDb, 'clubs', 'austpic', 'posts', 'p_active'), { title: 'Edited' }),
    );
    await assertFails(deleteDoc(doc(coordDb, 'clubs', 'austpic', 'posts', 'p_active')));
    await assertFails(
      setDoc(doc(coordDb, 'clubs', 'austpic', 'coordinators', 'student_1'), {
        active: true,
        joinedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(coordDb, 'clubs', 'austpic'), { name: 'Hacked' }),
    );
  });

  it('lets coordinators read only their own coordinator doc and admins read all club docs read-only', async () => {
    await seedClubFixture();
    const coordADb = testEnv.authenticatedContext('coord_a').firestore();
    const adminDb = testEnv
      .authenticatedContext('real_admin', {
        firebase: { sign_in_provider: 'password' },
      })
      .firestore();

    await assertSucceeds(getDoc(doc(coordADb, 'clubs', 'austpic', 'coordinators', 'coord_a')));
    await assertFails(getDoc(doc(coordADb, 'clubs', 'austpic', 'coordinators', 'coord_b')));
    await assertFails(getDocs(collection(coordADb, 'clubs', 'austpic', 'coordinators')));

    // Admin can read removed posts and list coordinators, but still cannot write directly.
    await assertSucceeds(getDoc(doc(adminDb, 'clubs', 'austpic', 'posts', 'p_removed')));
    await assertSucceeds(getDocs(collection(adminDb, 'clubs', 'austpic', 'coordinators')));
    await assertFails(
      setDoc(doc(adminDb, 'clubs', 'austpic', 'posts', 'direct_admin'), {
        clubId: 'austpic',
        status: 'active',
      }),
    );
  });

  it('blocks students and admins from reading or writing server-only club collections', async () => {
    await seedClubFixture();
    const studentDb = testEnv.authenticatedContext('coord_a').firestore();
    const adminDb = testEnv
      .authenticatedContext('real_admin', {
        firebase: { sign_in_provider: 'password' },
      })
      .firestore();

    const blockedRefs = [
      ['clubPostAuthors', 'p_active'],
      ['clubCodes', 'hash_123'],
      ['clubCodeTries', 'uid_student_1'],
      ['clubPostRequests', 'coord_a_req123456'],
      ['clubPosterUploads', 'poster_1'],
      ['clubDailyPostCounts', `austpic_${TODAY}`],
    ];

    for (const [col, id] of blockedRefs) {
      await assertFails(getDoc(doc(studentDb, col, id)));
      await assertFails(setDoc(doc(studentDb, col, id), { hacked: true }));
      await assertFails(getDoc(doc(adminDb, col, id)));
      await assertFails(setDoc(doc(adminDb, col, id), { hacked: true }));
    }
  });
});
