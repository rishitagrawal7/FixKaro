import crypto from 'node:crypto';
import { getEnv } from '../config/env.js';

/** Firebase/Google service-account auth using only Node's crypto (no SDK). */
interface ServiceAccount {
  projectId: string;
  clientEmail: string;
  privateKey: string;
}

export function getServiceAccount(): ServiceAccount | null {
  const { FIREBASE_PROJECT_ID, FIREBASE_CLIENT_EMAIL, FIREBASE_PRIVATE_KEY } = getEnv();
  if (!FIREBASE_PROJECT_ID || !FIREBASE_CLIENT_EMAIL || !FIREBASE_PRIVATE_KEY) return null;
  return {
    projectId: FIREBASE_PROJECT_ID,
    clientEmail: FIREBASE_CLIENT_EMAIL,
    // Env files usually carry the PEM with literal "\n"
    privateKey: FIREBASE_PRIVATE_KEY.replace(/\\n/g, '\n')
  };
}

const SCOPES = [
  'https://www.googleapis.com/auth/firebase.messaging',
  'https://www.googleapis.com/auth/devstorage.read_write'
].join(' ');

let cached: { key: string; token: string; expiresAt: number } | null = null;

export function clearGoogleTokenCache(): void {
  cached = null;
}

/** Returns a cached OAuth access token. Throws if Google refuses or cannot be reached. */
export async function getGoogleAccessToken(account: ServiceAccount, timeoutMs = 5000): Promise<string> {
  if (cached && cached.key === account.clientEmail && cached.expiresAt > Date.now() + 60_000) return cached.token;

  const now = Math.floor(Date.now() / 1000);
  const encode = (value: object) => Buffer.from(JSON.stringify(value)).toString('base64url');
  const unsigned = `${encode({ alg: 'RS256', typ: 'JWT' })}.${encode({
    iss: account.clientEmail,
    scope: SCOPES,
    aud: 'https://oauth2.googleapis.com/token',
    iat: now,
    exp: now + 3600
  })}`;
  const signature = crypto.createSign('RSA-SHA256').update(unsigned).sign(account.privateKey, 'base64url');

  const response = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${unsigned}.${signature}`
    }).toString(),
    signal: AbortSignal.timeout(timeoutMs)
  });
  if (!response.ok) throw new Error(`Google auth failed (${response.status})`);
  const data = (await response.json()) as { access_token: string; expires_in: number };
  cached = { key: account.clientEmail, token: data.access_token, expiresAt: Date.now() + data.expires_in * 1000 };
  return data.access_token;
}
