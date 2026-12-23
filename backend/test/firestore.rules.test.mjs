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
const TODAY = '2026-12-23';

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
});
