import crypto from 'node:crypto';

export interface FileValidationResult {
  isValid: boolean;
  mimeType?: string;
  extension?: string;
  error?: string;
}

const MAGIC_BYTES: Record<string, { signature: number[]; ext: string }> = {
  'image/jpeg': { signature: [0xFF, 0xD8, 0xFF], ext: 'jpg' },
  'image/png': { signature: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A], ext: 'png' },
  'application/pdf': { signature: [0x25, 0x50, 0x44, 0x46], ext: 'pdf' },
  'image/webp': { signature: [0x52, 0x49, 0x46, 0x46], ext: 'webp' }
};

export function validateMagicBytes(buffer: Buffer): FileValidationResult {
  if (!buffer || buffer.length < 4) {
    return { isValid: false, error: 'FILE_EMPTY_OR_TOO_SMALL' };
  }

  for (const [mime, meta] of Object.entries(MAGIC_BYTES)) {
    const sig = meta.signature;
    let match = true;
    for (let i = 0; i < sig.length; i++) {
      if (buffer[i] !== sig[i]) {
        match = false;
        break;
      }
    }
    if (match) {
      return { isValid: true, mimeType: mime, extension: meta.ext };
    }
  }

  return { isValid: false, error: 'INVALID_FILE_TYPE' };
}

export function validateFileSize(sizeBytes: number, maxBytes = 5 * 1024 * 1024): boolean {
  return sizeBytes > 0 && sizeBytes <= maxBytes;
}

export function generateSecureUploadFilename(originalFilename: string): string {
  const ext = originalFilename.split('.').pop()?.toLowerCase().replace(/[^a-z0-9]/g, '') || 'bin';
  const randomUuid = crypto.randomUUID();
  return `${randomUuid}.${ext}`;
}

export function generateSignedDocumentUrl(
  documentKey: string,
  secretKey: string,
  expiresInSeconds = 900
): { signedUrl: string; expiresAt: number } {
  const expiresAt = Math.floor(Date.now() / 1000) + expiresInSeconds;
  const payload = `${documentKey}:${expiresAt}`;
  const signature = crypto.createHmac('sha256', secretKey).update(payload).digest('hex');
  const signedUrl = `/api/v1/secure-docs/${documentKey}?expires=${expiresAt}&signature=${signature}`;
  return { signedUrl, expiresAt };
}

export function verifySignedDocumentUrl(
  documentKey: string,
  expiresAt: number,
  signature: string,
  secretKey: string
): boolean {
  if (Math.floor(Date.now() / 1000) > expiresAt) {
    return false;
  }
  const payload = `${documentKey}:${expiresAt}`;
  const expectedSig = crypto.createHmac('sha256', secretKey).update(payload).digest('hex');
  if (expectedSig.length !== signature.length) return false;
  return crypto.timingSafeEqual(Buffer.from(expectedSig), Buffer.from(signature));
}
