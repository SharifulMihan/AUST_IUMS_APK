import { getGoogleAccessToken } from './auth';
import type { Env } from './types';

export interface QuizDocument {
  subjectName: string;
  topic: string;
  dateTimeIso: string;
  createdByUid: string;
  createdAtMs: number;
  status: string;
}

interface FirestoreField {
  stringValue?: string;
  timestampValue?: string;
  integerValue?: string;
  booleanValue?: boolean;
}

interface FirestoreDocResponse {
  name?: string;
  fields?: Record<string, FirestoreField>;
}

/**
 * Reads `sections/{sectionKey}/quizzes/{quizId}` via the Firestore REST API
 * using the service account OAuth token.
 */
export async function readQuizDocument(
  env: Env,
  sectionKey: string,
  quizId: string,
): Promise<QuizDocument | null> {
  const token = await getGoogleAccessToken(env);
  const url =
    `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(env.FIREBASE_PROJECT_ID)}` +
    `/databases/(default)/documents/sections/${encodeURIComponent(sectionKey)}` +
    `/quizzes/${encodeURIComponent(quizId)}`;

  const res = await fetch(url, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (res.status === 404) return null;
  if (!res.ok) {
    throw new Error(`Firestore read failed: HTTP ${res.status}`);
  }

  const doc = (await res.json()) as FirestoreDocResponse;
  const f = doc.fields;
  if (!f) return null;

  const createdAtStr = f.createdAt?.timestampValue ?? '';
  const createdAtMs = Date.parse(createdAtStr);
  return {
    subjectName: f.subjectName?.stringValue ?? '',
    topic: f.topic?.stringValue ?? '',
    dateTimeIso: f.dateTime?.timestampValue ?? '',
    createdByUid: f.createdByUid?.stringValue ?? '',
    createdAtMs: Number.isFinite(createdAtMs) ? createdAtMs : 0,
    status: f.status?.stringValue ?? '',
  };
}

/**
 * Checks whether `admins/{uid}` exists and has `active == true`.
 */
export async function isAdminUser(env: Env, uid: string): Promise<boolean> {
  const token = await getGoogleAccessToken(env);
  const url =
    `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(env.FIREBASE_PROJECT_ID)}` +
    `/databases/(default)/documents/admins/${encodeURIComponent(uid)}`;

  const res = await fetch(url, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (res.status === 404) return false;
  if (!res.ok) {
    throw new Error(`Firestore admin check failed: HTTP ${res.status}`);
  }

  const doc = (await res.json()) as FirestoreDocResponse;
  return doc.fields?.active?.booleanValue === true;
}

/**
 * Deletes documents inside a quiz's `reports` subcollection so expired quiz
 * removal does not leave orphaned report docs behind.
 */
async function deleteQuizReportsSubcollection(
  docName: string,
  token: string,
): Promise<void> {
  const listUrl = `https://firestore.googleapis.com/v1/${docName}/reports?pageSize=300`;
  const listRes = await fetch(listUrl, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (!listRes.ok) return;
  const body = (await listRes.json()) as {
    documents?: Array<{ name?: string }>;
  };
  const docs = body.documents ?? [];
  for (const reportDoc of docs) {
    if (!reportDoc.name) continue;
    await fetch(`https://firestore.googleapis.com/v1/${reportDoc.name}`, {
      method: 'DELETE',
      headers: { Authorization: `Bearer ${token}` },
    });
  }
}

/**
 * Daily cron (`0 3 * * *`): deletes quiz documents whose `dateTime` is more
 * than 2 days in the past, including any attached `reports` subcollection docs.
 */
export async function cleanupExpiredQuizzes(env: Env): Promise<number> {
  const token = await getGoogleAccessToken(env);
  const cutoffIso = new Date(Date.now() - 2 * 24 * 60 * 60 * 1000).toISOString();
  const queryUrl =
    `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(env.FIREBASE_PROJECT_ID)}` +
    `/databases/(default)/documents:runQuery`;

  const res = await fetch(queryUrl, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      structuredQuery: {
        from: [{ collectionId: 'quizzes', allDescendants: true }],
        where: {
          fieldFilter: {
            field: { fieldPath: 'dateTime' },
            op: 'LESS_THAN',
            value: { timestampValue: cutoffIso },
          },
        },
        limit: 100,
      },
    }),
  });

  if (!res.ok) {
    throw new Error(`Firestore cleanup query failed: HTTP ${res.status}`);
  }

  const rows = (await res.json()) as Array<{ document?: { name?: string } }>;
  let deleted = 0;

  for (const row of rows) {
    const docName = row.document?.name;
    if (!docName) continue;
    await deleteQuizReportsSubcollection(docName, token);
    const delRes = await fetch(`https://firestore.googleapis.com/v1/${docName}`, {
      method: 'DELETE',
      headers: { Authorization: `Bearer ${token}` },
    });
    if (delRes.ok) deleted++;
  }

  return deleted;
}
