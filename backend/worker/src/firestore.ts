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

export interface QuizOwnerDoc {
  sectionKey: string;
  ownerHash: string;
  createdByUid: string;
}

function documentsRoot(env: Env): string {
  return (
    `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(env.FIREBASE_PROJECT_ID)}` +
    `/databases/(default)/documents`
  );
}

/**
 * Stores a server-only HMAC-hashed ownership record at `quizOwners/{quizId}`
 * so the same student can recover quiz ownership across logout/reinstall
 * without storing any raw student ID in Firestore.
 */
export async function writeQuizOwnerHash(
  env: Env,
  params: {
    quizId: string;
    sectionKey: string;
    ownerHash: string;
    createdByUid: string;
  },
): Promise<void> {
  const token = await getGoogleAccessToken(env);
  const url = `${documentsRoot(env)}/quizOwners/${encodeURIComponent(params.quizId)}`;
  const res = await fetch(url, {
    method: 'PATCH',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      fields: {
        sectionKey: { stringValue: params.sectionKey },
        ownerHash: { stringValue: params.ownerHash },
        createdByUid: { stringValue: params.createdByUid },
        createdAt: { timestampValue: new Date().toISOString() },
      },
    }),
  });
  if (!res.ok) {
    throw new Error(`Firestore quizOwners write failed: HTTP ${res.status}`);
  }
}

export async function readQuizOwnerDoc(
  env: Env,
  quizId: string,
): Promise<QuizOwnerDoc | null> {
  const token = await getGoogleAccessToken(env);
  const url = `${documentsRoot(env)}/quizOwners/${encodeURIComponent(quizId)}`;
  const res = await fetch(url, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (res.status === 404) return null;
  if (!res.ok) {
    throw new Error(`Firestore quizOwners read failed: HTTP ${res.status}`);
  }
  const doc = (await res.json()) as FirestoreDocResponse;
  const f = doc.fields;
  if (!f) return null;
  return {
    sectionKey: f.sectionKey?.stringValue ?? '',
    ownerHash: f.ownerHash?.stringValue ?? '',
    createdByUid: f.createdByUid?.stringValue ?? '',
  };
}

export async function listActiveSectionQuizIds(
  env: Env,
  sectionKey: string,
): Promise<Array<{ id: string; createdByUid: string }>> {
  const token = await getGoogleAccessToken(env);
  const url = `${documentsRoot(env)}/sections/${encodeURIComponent(sectionKey)}:runQuery`;
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      structuredQuery: {
        from: [{ collectionId: 'quizzes' }],
        where: {
          fieldFilter: {
            field: { fieldPath: 'status' },
            op: 'EQUAL',
            value: { stringValue: 'active' },
          },
        },
        limit: 30,
      },
    }),
  });
  if (!res.ok) {
    throw new Error(`Firestore section quizzes query failed: HTTP ${res.status}`);
  }
  const rows = (await res.json()) as Array<{ document?: FirestoreDocResponse }>;
  const out: Array<{ id: string; createdByUid: string }> = [];
  for (const row of rows) {
    const doc = row.document;
    if (!doc?.name) continue;
    const idx = doc.name.lastIndexOf('/');
    const id = idx >= 0 ? doc.name.slice(idx + 1) : doc.name;
    out.push({
      id,
      createdByUid: doc.fields?.createdByUid?.stringValue ?? '',
    });
  }
  return out;
}

export async function batchReadQuizOwnerHashes(
  env: Env,
  quizIds: string[],
): Promise<Map<string, string>> {
  const map = new Map<string, string>();
  if (quizIds.length === 0) return map;
  const token = await getGoogleAccessToken(env);
  const prefix = `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents/quizOwners/`;
  const url = `${documentsRoot(env)}:batchGet`;
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      documents: quizIds.map((id) => `${prefix}${id}`),
    }),
  });
  if (!res.ok) {
    throw new Error(`Firestore quizOwners batchGet failed: HTTP ${res.status}`);
  }
  const rows = (await res.json()) as Array<{ found?: FirestoreDocResponse }>;
  for (const row of rows) {
    const found = row.found;
    if (!found?.name) continue;
    const idx = found.name.lastIndexOf('/');
    const id = idx >= 0 ? found.name.slice(idx + 1) : found.name;
    const ownerHash = found.fields?.ownerHash?.stringValue ?? '';
    if (ownerHash) {
      map.set(id, ownerHash);
    }
  }
  return map;
}

export async function markQuizWithdrawn(
  env: Env,
  sectionKey: string,
  quizId: string,
): Promise<void> {
  const token = await getGoogleAccessToken(env);
  const url =
    `${documentsRoot(env)}/sections/${encodeURIComponent(sectionKey)}` +
    `/quizzes/${encodeURIComponent(quizId)}` +
    `?updateMask.fieldPaths=status&updateMask.fieldPaths=withdrawnAt`;
  const res = await fetch(url, {
    method: 'PATCH',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      fields: {
        status: { stringValue: 'withdrawn' },
        withdrawnAt: { timestampValue: new Date().toISOString() },
      },
    }),
  });
  if (!res.ok) {
    throw new Error(`Firestore quiz withdraw failed: HTTP ${res.status}`);
  }
}
