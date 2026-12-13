/**
 * Stored files are private. The database keeps a plain reference URL; every JSON response that carries one
 * gets a short-lived signed URL instead, and a signed URL sent back by a client is stored as the reference.
 * The route's own authorisation decides who sees the response, so who can open a file is decided there.
 */
import type { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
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

/** The user who uploaded a stored file (<folder>/<userId>/...), or null when the URL is not one of ours. */
export function uploaderOf(url: string): string | null {
  const bucket = getEnv().FIREBASE_STORAGE_BUCKET;
  if (!bucket) return null;
  const prefix = `${storageBase()}/${bucket}/`;
  const legacy = url.match(/^https:\/\/firebasestorage\.googleapis\.com\/v0\/b\/([^/]+)\/o\/([^?]+)/);
  const path = url.startsWith(prefix) ? url.slice(prefix.length).split('?')[0] : legacy && legacy[1] === bucket ? legacy[2] : null;
  return path ? decodeURIComponent(path).split('/')[1] ?? '' : null;
}

/** Our bucket's URLs found anywhere in a text, including ones glued to other characters. */
function ownUrlsIn(text: string): string[] {
  const own = ownUrls();
  return own ? text.match(own.pattern) ?? [] : [];
}

/** True when a request body names a stored file that someone else uploaded. */
function namesAnothersFile(node: unknown, userId: string): boolean {
  if (typeof node === 'string') {
    // Every URL anywhere in the string, exactly as the response signer would find it
    return (node.match(/https:\/\/firebasestorage\.googleapis\.com\/[^\s"\\]+|https?:\/\/[^\s"\\]+/g) ?? []).some((url) => {
      const owner = uploaderOf(url);
      return owner !== null && owner !== userId;
    }) || ownUrlsIn(node).some((url) => uploaderOf(url) !== userId);
  }
  if (node && typeof node === 'object' && !Buffer.isBuffer(node)) return Object.values(node).some((v) => namesAnothersFile(v, userId));
  return false;
}

/**
 * Attaching a file to your own record would get you signed URLs for it, so a customer or worker may only
 * attach what they uploaded. Staff may refer to any file.
 */
async function refuseOthersFiles(request: FastifyRequest, reply: FastifyReply) {
  const user = request.user;
  if (!user || user.role === 'ADMIN' || user.role === 'STAFF') return;
  if (request.body && namesAnothersFile(request.body, user.userId)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FILE_NOT_YOURS', message: 'That file was not uploaded by you.', requestId: request.id },
    });
  }
}

export function registerStorageUrls(app: FastifyInstance): void {
  // Added to each route after its own preHandlers, so the signed-in user is known
  app.addHook('onRoute', (route) => {
    if (!['POST', 'PUT', 'PATCH'].some((m) => [route.method].flat().includes(m as any))) return;
    route.preHandler = [...[route.preHandler ?? []].flat(), refuseOthersFiles];
  });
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
