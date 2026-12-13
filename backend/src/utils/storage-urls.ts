/**
 * Stored files are private. The database keeps a plain reference URL; every JSON response that carries one
 * gets a short-lived signed URL instead, and a signed URL sent back by a client is stored as the reference.
 * The route's own authorisation decides who sees the response, so who can open a file is decided there.
 */
import type { FastifyInstance } from 'fastify';
import { getEnv } from '../config/env.js';
import { signObjectUrl, storageBase } from '../services/file-storage.service.js';
import { getServiceAccount } from '../services/google-auth.service.js';

const escape = (text: string) => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/** Our bucket's URLs, with or without a query; null when storage is not configured. */
function ownUrls(): { pattern: RegExp; bucket: string; prefix: string } | null {
  const bucket = getEnv().FIREBASE_STORAGE_BUCKET;
  if (!bucket || !getServiceAccount()) return null;
  const prefix = `${storageBase()}/${bucket}/`;
  return { pattern: new RegExp(`${escape(prefix)}([^"\\\\?\\s]+)(\\?[^"\\\\\\s]*)?`, 'g'), bucket, prefix };
}

export function signStoredUrls(text: string): string {
  const own = ownUrls();
  if (!own || !text.includes(own.prefix)) return text;
  return text.replace(own.pattern, (_url, path: string) => signObjectUrl(own.bucket, decodeURIComponent(path)));
}

/** Replaces signed URLs anywhere in a request body with the reference they were made from. */
export function toReferenceUrls<T>(value: T): T {
  const own = ownUrls();
  if (!own) return value;
  const walk = (node: unknown): unknown => {
    if (typeof node === 'string') return node.startsWith(own.prefix) ? node.split('?')[0] : node;
    if (Array.isArray(node)) return node.map(walk);
    if (node && typeof node === 'object' && !Buffer.isBuffer(node)) {
      return Object.fromEntries(Object.entries(node).map(([k, v]) => [k, walk(v)]));
    }
    return node;
  };
  return walk(value) as T;
}

export function registerStorageUrls(app: FastifyInstance): void {
  app.addHook('preValidation', async (request) => {
    if (request.body && typeof request.body === 'object' && !Buffer.isBuffer(request.body)) {
      request.body = toReferenceUrls(request.body);
    }
  });
  app.addHook('onSend', async (_request, reply, payload) => {
    const type = String(reply.getHeader('content-type') ?? '');
    return typeof payload === 'string' && type.includes('application/json') ? signStoredUrls(payload) : payload;
  });
}
