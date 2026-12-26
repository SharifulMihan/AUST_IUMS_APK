#!/usr/bin/env node
// Idempotent seed script for the 3 official Amraust clubs (`austpic`, `austidc`, `austrc`).
//
// Usage (local Firestore Emulator):
//   FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 node backend/scripts/seed-clubs.mjs
//
// Usage (live Firebase project via service account JSON — never commit the key!):
//   GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json node backend/scripts/seed-clubs.mjs
//
// Optional:
//   FIREBASE_PROJECT_ID=aust-iums-companion

import { createSign } from 'node:crypto';
import { readFileSync } from 'node:fs';

export const CLUBS = [
  {
    id: 'austpic',
    name: 'AUSTPIC',
    fullName: 'AUST Programming and Informatics Club',
    color: '#2456E6',
    icon: 'austpic-code',
    active: true,
  },
  {
    id: 'austidc',
    name: 'AUSTIDC',
    fullName: 'AUST Innovation and Design Club',
    color: '#6B2149',
    icon: 'austidc-bulb',
    active: true,
  },
  {
    id: 'austrc',
    name: 'AUSTRC',
    fullName: 'AUST Robotics Club',
    color: '#0B6B74',
    icon: 'austrc-robot',
    active: true,
  },
];

function base64Url(input) {
  return Buffer.from(input)
    .toString('base64')
    .replace(/\+/g, '-')
    .replace(/\//g, '_')
    .replace(/=+$/, '');
}

async function fetchServiceAccountToken(saPath) {
  const sa = JSON.parse(readFileSync(saPath, 'utf8'));
  if (!sa.client_email || !sa.private_key) {
    throw new Error('Invalid service account JSON at GOOGLE_APPLICATION_CREDENTIALS');
  }
  const now = Math.floor(Date.now() / 1000);
  const header = base64Url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const payload = base64Url(
    JSON.stringify({
      iss: sa.client_email,
      scope: 'https://www.googleapis.com/auth/datastore',
      aud: 'https://oauth2.googleapis.com/token',
      iat: now,
      exp: now + 3600,
    }),
  );
  const signingInput = `${header}.${payload}`;
  const signer = createSign('RSA-SHA256');
  signer.update(signingInput);
  signer.end();
  const signature = base64Url(signer.sign(sa.private_key));

  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${signingInput}.${signature}`,
    }),
  });
  if (!res.ok) {
    throw new Error(`OAuth token exchange failed: HTTP ${res.status}`);
  }
  const body = await res.json();
  return { token: body.access_token, projectId: sa.project_id };
}

async function main() {
  const emulatorHost = (process.env.FIRESTORE_EMULATOR_HOST ?? '').trim();
  let projectId = (process.env.FIREBASE_PROJECT_ID ?? '').trim() || 'aust-iums-companion';
  let baseUrl = 'https://firestore.googleapis.com/v1';
  let token = '';

  if (emulatorHost) {
    baseUrl = `http://${emulatorHost}/v1`;
    token = 'owner';
    console.log(`Seeding clubs into Firestore emulator at ${baseUrl} (project: ${projectId})`);
  } else {
    const saPath = (process.env.GOOGLE_APPLICATION_CREDENTIALS ?? '').trim();
    if (!saPath) {
      throw new Error(
        'Set FIRESTORE_EMULATOR_HOST for emulator seeding or GOOGLE_APPLICATION_CREDENTIALS for live seeding.',
      );
    }
    const auth = await fetchServiceAccountToken(saPath);
    token = auth.token;
    if (!process.env.FIREBASE_PROJECT_ID && auth.projectId) {
      projectId = auth.projectId;
    }
    console.log(`Seeding clubs into Firestore project ${projectId}`);
  }

  for (const club of CLUBS) {
    const url =
      `${baseUrl}/projects/${encodeURIComponent(projectId)}` +
      `/databases/(default)/documents/clubs/${encodeURIComponent(club.id)}`;
    const res = await fetch(url, {
      method: 'PATCH',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        fields: {
          name: { stringValue: club.name },
          fullName: { stringValue: club.fullName },
          color: { stringValue: club.color },
          icon: { stringValue: club.icon },
          active: { booleanValue: club.active },
        },
      }),
    });
    if (!res.ok) {
      throw new Error(`Failed to seed ${club.id}: HTTP ${res.status} ${await res.text()}`);
    }
    console.log(`  ok: clubs/${club.id} (${club.name})`);
  }
}

const isDirectRun =
  process.argv[1] && new URL(`file://${process.argv[1].replace(/\\/g, '/')}`).href === import.meta.url;
if (isDirectRun) {
  main().catch((err) => {
    console.error(err);
    process.exit(1);
  });
}
