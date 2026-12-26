import { getGoogleAccessToken } from './auth';
import type { Env } from './types';

export interface FcmTopicPayload {
  topic: string;
  title?: string;
  body?: string;
  data: Record<string, string>;
}

/**
 * Sends a topic message via the Firebase Cloud Messaging HTTP v1 API.
 */
export async function sendFcmTopicMessage(
  env: Env,
  payload: FcmTopicPayload,
): Promise<void> {
  const accessToken = await getGoogleAccessToken(env);
  const url = `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(
    env.FIREBASE_PROJECT_ID,
  )}/messages:send`;

  const visible = Boolean(payload.title || payload.body);
  const message = {
    topic: payload.topic,
    data: {
      ...payload.data,
      ...(visible ? { title: payload.title ?? 'Amraust', body: payload.body ?? '' } : {}),
    },
    android: { priority: visible ? 'high' : 'normal' },
  };

  const res = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${accessToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ message }),
  });

  if (!res.ok) {
    const errText = await res.text();
    throw new Error(`FCM send failed (${res.status}): ${errText}`);
  }
}
