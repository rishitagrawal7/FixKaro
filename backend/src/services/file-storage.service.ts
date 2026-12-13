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
 * Stores a file in Firebase Storage and returns its download URL. The URL carries a random
 * token, like the client SDK's getDownloadURL(), so it cannot be guessed.
 * In local development (`NODE_ENV === 'development'`) when Firebase Storage is not configured,
 * writes to an OS temp directory and returns a local dev URL; production/staging/test refuse.
 */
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

  const downloadToken = crypto.randomUUID();
  const boundary = `fixkaro-${crypto.randomUUID()}`;
  const metadata = JSON.stringify({
    name: objectPath,
    contentType,
    metadata: { firebaseStorageDownloadTokens: downloadToken }
  });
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
    `https://storage.googleapis.com/upload/storage/v1/b/${encodeURIComponent(bucket)}/o?uploadType=multipart`,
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

  return `https://firebasestorage.googleapis.com/v0/b/${bucket}/o/${encodeURIComponent(objectPath)}?alt=media&token=${downloadToken}`;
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
  const remote = url.match(/^https:\/\/firebasestorage\.googleapis\.com\/v0\/b\/([^/]+)\/o\/([^?]+)/);
  if (!remote || remote[1] !== env.FIREBASE_STORAGE_BUCKET) return;
  const account = getServiceAccount();
  if (!account) throw new StorageNotConfiguredError('Firebase Storage is not configured');
  const response = await fetch(`https://storage.googleapis.com/storage/v1/b/${encodeURIComponent(remote[1])}/o/${remote[2]}`, {
    method: 'DELETE',
    headers: { Authorization: `Bearer ${await getGoogleAccessToken(account)}` },
    signal: AbortSignal.timeout(30_000)
  });
  if (!response.ok && response.status !== 404) throw new Error(`Storage delete failed (${response.status})`);
}
