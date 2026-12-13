import crypto from 'node:crypto';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { getEnv } from '../config/env.js';

/** Where local development keeps uploads when Firebase Storage is not configured. */
export const DEV_UPLOADS_DIR = path.resolve(os.tmpdir(), 'fixkaro-dev-uploads');
import { getGoogleAccessToken, getServiceAccount } from './google-auth.service.js';

export class StorageNotConfiguredError extends Error {}

/**
 * The bucket is private. storeFile() returns a reference URL that opens nothing by itself; the API turns
 * it into a signed URL that expires (utils/storage-urls.ts) when an authorised response carries it.
 * STORAGE_API_BASE points tests at a local stand-in for the Cloud Storage API; production refuses it.
 */
export const storageBase = (): string => (getEnv().STORAGE_API_BASE || 'https://storage.googleapis.com').replace(/\/$/, '');
const encodePath = (objectPath: string) => objectPath.split('/').map(encodeURIComponent).join('/');

export const SIGNED_URL_SECONDS = 900;

/** A time-limited GET URL for one object (Cloud Storage V4 signature). */
export function signObjectUrl(bucket: string, objectPath: string, seconds = SIGNED_URL_SECONDS, now = new Date()): string {
  const account = getServiceAccount();
  if (!account) throw new StorageNotConfiguredError('Firebase Storage is not configured');
  const base = new URL(storageBase());
  const stamp = now.toISOString().replace(/[-:]/g, '').replace(/\.\d{3}/, '');
  const scope = `${stamp.slice(0, 8)}/auto/storage/goog4_request`;
  const path = `/${bucket}/${encodePath(objectPath)}`;
  const query = [
    ['X-Goog-Algorithm', 'GOOG4-RSA-SHA256'],
    ['X-Goog-Credential', `${account.clientEmail}/${scope}`],
    ['X-Goog-Date', stamp],
    ['X-Goog-Expires', String(seconds)],
    ['X-Goog-SignedHeaders', 'host'],
  ].map(([k, v]) => `${k}=${encodeURIComponent(v)}`).join('&');
  const canonical = ['GET', path, query, `host:${base.host}`, '', 'host', 'UNSIGNED-PAYLOAD'].join('\n');
  const toSign = ['GOOG4-RSA-SHA256', stamp, scope, crypto.createHash('sha256').update(canonical).digest('hex')].join('\n');
  const signature = crypto.createSign('RSA-SHA256').update(toSign).sign(account.privateKey, 'hex');
  return `${base.origin}${path}?${query}&X-Goog-Signature=${signature}`;
}

export async function storeFile(objectPath: string, bytes: Buffer, contentType: string): Promise<string> {
  const account = getServiceAccount();
  const env = getEnv();
  const bucket = env.FIREBASE_STORAGE_BUCKET;
  if (!account || !bucket) {
    if (env.NODE_ENV !== 'development') {
      throw new StorageNotConfiguredError('Firebase Storage is not configured');
    }
    const safeRel = objectPath.replace(/^\/+/, '');
    const target = path.resolve(DEV_UPLOADS_DIR, safeRel);
    await fs.mkdir(path.dirname(target), { recursive: true });
    await fs.writeFile(target, bytes);
    return `http://127.0.0.1:${env.PORT}/dev/uploads/${safeRel}`;
  }

  const boundary = `fixkaro-${crypto.randomUUID()}`;
  // No download token and no ACL: the object can only be read through a signed URL
  const metadata = JSON.stringify({ name: objectPath, contentType });
  const body = Buffer.concat([
    Buffer.from(
      `--${boundary}\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n${metadata}\r\n` +
      `--${boundary}\r\nContent-Type: ${contentType}\r\n\r\n`
    ),
    bytes,
    Buffer.from(`\r\n--${boundary}--`)
  ]);

  const accessToken = await getGoogleAccessToken(account);
  const response = await fetch(
    `${storageBase()}/upload/storage/v1/b/${encodeURIComponent(bucket)}/o?uploadType=multipart`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${accessToken}`,
        'Content-Type': `multipart/related; boundary=${boundary}`
      },
      body,
      signal: AbortSignal.timeout(30_000)
    }
  );
  if (!response.ok) throw new Error(`Storage upload failed (${response.status})`);

  return `${storageBase()}/${bucket}/${encodePath(objectPath)}`;
}

/**
 * Deletes a file storeFile() wrote, given the URL it returned. URLs that are not ours are ignored.
 * Throws when storage cannot delete it, so a caller never reports a file as removed when it is not.
 */
export async function deleteStoredFile(url: string): Promise<void> {
  const env = getEnv();
  const local = url.match(/^https?:\/\/(?:127\.0\.0\.1|localhost):\d+\/dev\/uploads\/(.+)$/);
  if (local) {
    const target = path.resolve(DEV_UPLOADS_DIR, local[1]);
    if (target.startsWith(DEV_UPLOADS_DIR + path.sep)) await fs.rm(target, { force: true });
    return;
  }
  const bucket = env.FIREBASE_STORAGE_BUCKET;
  if (!bucket) return;
  // Our reference (or signed) URL, or an older Firebase download URL
  const current = url.startsWith(`${storageBase()}/${bucket}/`) ? url.slice(`${storageBase()}/${bucket}/`.length).split('?')[0] : null;
  const legacy = url.match(/^https:\/\/firebasestorage\.googleapis\.com\/v0\/b\/([^/]+)\/o\/([^?]+)/);
  const objectName = current ? decodeURIComponent(current) : legacy && legacy[1] === bucket ? decodeURIComponent(legacy[2]) : null;
  if (!objectName) return;
  const account = getServiceAccount();
  if (!account) throw new StorageNotConfiguredError('Firebase Storage is not configured');
  const response = await fetch(`${storageBase()}/storage/v1/b/${encodeURIComponent(bucket)}/o/${encodeURIComponent(objectName)}`, {
    method: 'DELETE',
    headers: { Authorization: `Bearer ${await getGoogleAccessToken(account)}` },
    signal: AbortSignal.timeout(30_000)
  });
  if (!response.ok && response.status !== 404) throw new Error(`Storage delete failed (${response.status})`);
}
