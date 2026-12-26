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
export async function isAdminUser(
  env: Env,
  uid: string,
  baseUrl = 'https://firestore.googleapis.com/v1',
  getToken = getGoogleAccessToken,
): Promise<boolean> {
  const token = await getToken(env);
  const url =
    `${baseUrl}/projects/${encodeURIComponent(env.FIREBASE_PROJECT_ID)}` +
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

export async function createAdminRecord(
  env: Env,
  collection: 'feedback' | 'adminAuditLogs',
  fields: Record<string, FirestoreField>,
  accessToken?: string,
  root = documentsRoot(env),
): Promise<void> {
  const token = accessToken ?? await getGoogleAccessToken(env);
  const response = await fetch(`${root}/${collection}`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ fields }),
  });
  if (!response.ok) {
    throw new Error(`Firestore ${collection} write failed: ${response.status}`);
  }
}

export async function readFeedbackDevice(
  env: Env, uid: string, token: string, root = documentsRoot(env),
) {
  const response = await fetch(`${root}/users/${encodeURIComponent(uid)}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (!response.ok) return {};
  return ((await response.json()) as FirestoreDocResponse).fields ?? {};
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
