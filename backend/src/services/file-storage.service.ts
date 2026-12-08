import crypto from 'node:crypto';
import { getEnv } from '../config/env.js';
import { getGoogleAccessToken, getServiceAccount } from './google-auth.service.js';

export class StorageNotConfiguredError extends Error {}

/**
 * Stores a file in Firebase Storage and returns its download URL. The URL carries a random
 * token, like the client SDK's getDownloadURL(), so it cannot be guessed.
 */
export async function storeFile(objectPath: string, bytes: Buffer, contentType: string): Promise<string> {
  const account = getServiceAccount();
  const bucket = getEnv().FIREBASE_STORAGE_BUCKET;
  if (!account || !bucket) throw new StorageNotConfiguredError('Firebase Storage is not configured');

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
