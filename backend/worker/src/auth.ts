import type { Env, ServiceAccount } from './types';

const GOOGLE_TOKEN_URL = 'https://oauth2.googleapis.com/token';
const GOOGLE_JWKS_URL =
  'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com';
const OAUTH_SCOPES = [
  'https://www.googleapis.com/auth/firebase.messaging',
  'https://www.googleapis.com/auth/datastore',
].join(' ');

const KV_OAUTH_TOKEN = 'google_oauth_token_v1';
const KV_GOOGLE_JWKS = 'google_securetoken_jwks_v1';

export function parseServiceAccount(env: Env): ServiceAccount {
  const parsed = JSON.parse(env.FCM_SERVICE_ACCOUNT_JSON) as Partial<ServiceAccount>;
  if (!parsed.client_email || !parsed.private_key) {
    throw new Error('Invalid FCM_SERVICE_ACCOUNT_JSON secret');
  }
  return {
    project_id: parsed.project_id || env.FIREBASE_PROJECT_ID,
    client_email: parsed.client_email,
    private_key: parsed.private_key,
  };
}

function base64UrlEncode(input: Uint8Array | string): string {
  const bytes = typeof input === 'string' ? new TextEncoder().encode(input) : input;
  let binary = '';
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function base64UrlDecode(input: string): Uint8Array {
  const padded = input.replace(/-/g, '+').replace(/_/g, '/') +
    '='.repeat((4 - (input.length % 4)) % 4);
  const binary = atob(padded);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const body = pem
    .replace(/-----BEGIN PRIVATE KEY-----/g, '')
    .replace(/-----END PRIVATE KEY-----/g, '')
    .replace(/\s+/g, '');
  const binary = atob(body);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes.buffer;
}

/**
 * Mints an RS256 JWT from the Firebase service account (WebCrypto), exchanges
 * it for a Google OAuth2 access token, and caches it in KV for 50 minutes.
 */
export async function getGoogleAccessToken(env: Env): Promise<string> {
  const cached = await env.STATE.get(KV_OAUTH_TOKEN);
  if (cached) return cached;

  const sa = parseServiceAccount(env);
  const now = Math.floor(Date.now() / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claimSet = base64UrlEncode(
    JSON.stringify({
      iss: sa.client_email,
      scope: OAUTH_SCOPES,
      aud: GOOGLE_TOKEN_URL,
      iat: now,
      exp: now + 3600,
    }),
  );

  const signingInput = `${header}.${claimSet}`;
  const key = await crypto.subtle.importKey(
    'pkcs8',
    pemToArrayBuffer(sa.private_key),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );

  const signature = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    key,
    new TextEncoder().encode(signingInput),
  );
  const assertion = `${signingInput}.${base64UrlEncode(new Uint8Array(signature))}`;

  const tokenRes = await fetch(GOOGLE_TOKEN_URL, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion,
    }),
  });

  if (!tokenRes.ok) {
    throw new Error(`OAuth token exchange failed: HTTP ${tokenRes.status}`);
  }

  const body = (await tokenRes.json()) as { access_token?: string };
  if (!body.access_token) {
    throw new Error('OAuth token response missing access_token');
  }

  // Cache for 50 minutes (tokens live 60 minutes).
  await env.STATE.put(KV_OAUTH_TOKEN, body.access_token, { expirationTtl: 3000 });
  return body.access_token;
}

interface JwkKey extends JsonWebKey {
  kid: string;
}

function parseMaxAgeSeconds(cacheControl: string | null): number {
  if (!cacheControl) return 3600;
  const match = cacheControl.match(/max-age=(\d+)/i);
  if (!match) return 3600;
  const parsed = Number.parseInt(match[1], 10);
  if (!Number.isFinite(parsed)) return 3600;
  return Math.max(60, Math.min(3600, parsed));
}

async function getGoogleJwks(
  env: Env,
  forceRefresh = false,
): Promise<JwkKey[]> {
  if (!forceRefresh) {
    const cached = await env.STATE.get(KV_GOOGLE_JWKS);
    if (cached) {
      try {
        return (JSON.parse(cached) as { keys: JwkKey[] }).keys ?? [];
      } catch {
        // Fall through and refetch.
      }
    }
  }

  const res = await fetch(GOOGLE_JWKS_URL);
  if (!res.ok) {
    throw new Error(`Failed to fetch Google JWKs: HTTP ${res.status}`);
  }
  const text = await res.text();
  const ttl = parseMaxAgeSeconds(res.headers.get('cache-control'));
  await env.STATE.put(KV_GOOGLE_JWKS, text, { expirationTtl: ttl });
  return (JSON.parse(text) as { keys: JwkKey[] }).keys ?? [];
}

export interface VerifiedFirebaseToken {
  uid: string;
  adminClaim: boolean;
  signInProvider: string;
}

/**
 * Verifies a Firebase Auth ID token against Google's public JWKs using WebCrypto.
 */
export async function verifyFirebaseIdToken(
  env: Env,
  idToken: string,
): Promise<VerifiedFirebaseToken | null> {
  const parts = idToken.split('.');
  if (parts.length !== 3) return null;

  try {
    const header = JSON.parse(new TextDecoder().decode(base64UrlDecode(parts[0]))) as {
      alg?: string;
      kid?: string;
    };
    const payload = JSON.parse(new TextDecoder().decode(base64UrlDecode(parts[1]))) as {
      aud?: string;
      iss?: string;
      sub?: string;
      exp?: number;
      iat?: number;
      auth_time?: number;
      admin?: boolean;
      firebase?: {
        sign_in_provider?: string;
      };
    };

    const projectId = env.FIREBASE_PROJECT_ID;
    const now = Math.floor(Date.now() / 1000);
    if (
      header.alg !== 'RS256' ||
      !header.kid ||
      payload.aud !== projectId ||
      payload.iss !== `https://securetoken.google.com/${projectId}` ||
      typeof payload.sub !== 'string' ||
      payload.sub.length === 0 ||
      payload.sub.length > 128 ||
      typeof payload.exp !== 'number' ||
      payload.exp <= now ||
      typeof payload.iat !== 'number' ||
      payload.iat > now + 300 ||
      (payload.auth_time !== undefined &&
        (typeof payload.auth_time !== 'number' ||
          payload.auth_time > now + 300))
    ) {
      return null;
    }

    let keys = await getGoogleJwks(env);
    let jwk = keys.find((k) => k.kid === header.kid);
    if (!jwk) {
      keys = await getGoogleJwks(env, true);
      jwk = keys.find((k) => k.kid === header.kid);
    }
    if (!jwk) return null;

    const cryptoKey = await crypto.subtle.importKey(
      'jwk',
      jwk,
      { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
      false,
      ['verify'],
    );

    const valid = await crypto.subtle.verify(
      'RSASSA-PKCS1-v1_5',
      cryptoKey,
      base64UrlDecode(parts[2]),
      new TextEncoder().encode(`${parts[0]}.${parts[1]}`),
    );
    if (!valid) return null;
    return {
      uid: payload.sub,
      adminClaim: payload.admin === true,
      signInProvider: payload.firebase?.sign_in_provider ?? '',
    };
  } catch {
    return null;
  }
}

export async function verifyBearerSecret(
  authHeader: string | null,
  expectedSecret: string,
): Promise<boolean> {
  if (!authHeader || !expectedSecret) return false;
  const prefix = 'Bearer ';
  if (!authHeader.startsWith(prefix)) return false;
  const provided = authHeader.slice(prefix.length).trim();
  if (!provided) return false;

  const encoder = new TextEncoder();
  const [providedHash, expectedHash] = await Promise.all([
    crypto.subtle.digest('SHA-256', encoder.encode(provided)),
    crypto.subtle.digest('SHA-256', encoder.encode(expectedSecret)),
  ]);

  const subtle = crypto.subtle as SubtleCrypto & {
    timingSafeEqual?: (a: BufferSource, b: BufferSource) => boolean;
  };
  if (typeof subtle.timingSafeEqual === 'function') {
    return subtle.timingSafeEqual(providedHash, expectedHash);
  }

  const a = new Uint8Array(providedHash);
  const b = new Uint8Array(expectedHash);
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff === 0;
}
