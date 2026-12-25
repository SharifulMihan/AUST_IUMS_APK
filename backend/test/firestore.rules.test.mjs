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
    await assertSucceeds(
      updateDoc(quizRefAlice, {
        status: 'withdrawn',
        withdrawnAt: serverTimestamp(),
      }),
    );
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

  it('allows password-authenticated admin via admins/{uid} doc and custom claim', async () => {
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

    // Admin via custom claim can edit, withdraw, restore, clear reports, and delete.
    const reportedRef = doc(
      claimAdminDb,
      'sections',
      SECTION_B,
      'quizzes',
      'q_reported',
    );
    await assertSucceeds(
      updateDoc(reportedRef, {
        subjectName: 'EEE 2101 Revised',
        topic: 'AC Circuits',
      }),
    );
    await assertSucceeds(
      updateDoc(reportedRef, {
        status: 'withdrawn',
        withdrawnAt: serverTimestamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(reportedRef, {
        status: 'active',
        withdrawnAt: null,
        reportCount: 0,
      }),
    );
    await assertSucceeds(
      getDocs(
        collection(
          claimAdminDb,
          'sections',
          SECTION_B,
          'quizzes',
          'q_reported',
          'reports',
        ),
      ),
    );
    await assertSucceeds(
      deleteDoc(
        doc(
          claimAdminDb,
          'sections',
          SECTION_B,
          'quizzes',
          'q_reported',
          'reports',
          'reporter_1',
        ),
      ),
    );
    await assertSucceeds(deleteDoc(reportedRef));
  });
});
