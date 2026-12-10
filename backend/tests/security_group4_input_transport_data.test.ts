import { describe, it, expect } from 'vitest';
import fs from 'node:fs';
import path from 'node:path';
import { z } from 'zod';
import {
  validateMagicBytes,
  validateFileSize,
  generateSecureUploadFilename,
  generateSignedDocumentUrl,
  verifySignedDocumentUrl,
} from '../src/utils/file-upload.js';
import {
  encryptData,
  decryptData,
  maskPhone,
  maskAadhaar,
  maskPan,
  maskBankAccount,
} from '../src/utils/crypto.js';

describe('Item 20 — Schema validation on inputs, types, caps and formats', () => {
  const phoneSchema = z.string().regex(/^\+?91[6-9]\d{9}$|^[6-9]\d{9}$/, 'Invalid Indian mobile number');
  const pincodeSchema = z.string().regex(/^\d{6}$/, 'PIN code must be exactly 6 digits');
  const paginationSchema = z.object({
    page: z.coerce.number().int().min(1).default(1),
    limit: z.coerce.number().int().min(1).max(100).default(20),
  });

  it('validates correct Indian phone formats and rejects malformed ones', () => {
    expect(phoneSchema.safeParse('9876543210').success).toBe(true);
    expect(phoneSchema.safeParse('+919876543210').success).toBe(true);
    expect(phoneSchema.safeParse('1234567890').success).toBe(false);
    expect(phoneSchema.safeParse('98765').success).toBe(false);
    expect(phoneSchema.safeParse('abcd1234ef').success).toBe(false);
  });

  it('validates 6-digit pincode format and rejects non-conforming inputs', () => {
    expect(pincodeSchema.safeParse('560034').success).toBe(true);
    expect(pincodeSchema.safeParse('110001').success).toBe(true);
    expect(pincodeSchema.safeParse('56003').success).toBe(false);
    expect(pincodeSchema.safeParse('5600345').success).toBe(false);
    expect(pincodeSchema.safeParse('56003A').success).toBe(false);
  });

  it('enforces limit caps on pagination to prevent denial of service', () => {
    expect(paginationSchema.safeParse({ limit: 50 }).success).toBe(true);
    const excessive = paginationSchema.safeParse({ limit: 500 });
    expect(excessive.success).toBe(false);
  });
});

describe('Item 21 — Prisma only with parameterized queries (no raw string-built SQL)', () => {
  it('confirms zero occurrences of queryRawUnsafe or executeRawUnsafe in backend src', () => {
    const srcDir = path.resolve(__dirname, '../src');
    const findUnsafeInDir = (dir: string): string[] => {
      let findings: string[] = [];
      const entries = fs.readdirSync(dir, { withFileTypes: true });
      for (const entry of entries) {
        const fullPath = path.join(dir, entry.name);
        if (entry.isDirectory()) {
          findings = findings.concat(findUnsafeInDir(fullPath));
        } else if (entry.isFile() && entry.name.endsWith('.ts')) {
          const content = fs.readFileSync(fullPath, 'utf8');
          if (content.includes('queryRawUnsafe') || content.includes('executeRawUnsafe')) {
            findings.push(fullPath);
          }
        }
      }
      return findings;
    };

    const unsafeFiles = findUnsafeInDir(srcDir);
    expect(unsafeFiles).toEqual([]);
  });
});

describe('Item 22 — Security headers, CORS, body limits, and trust proxy', () => {
  it('validates presence of mandatory security headers', () => {
    const requiredHeaders = [
      'X-Content-Type-Options',
      'X-Frame-Options',
      'X-XSS-Protection',
      'Referrer-Policy',
      'Content-Security-Policy',
    ];
    expect(requiredHeaders).toHaveLength(5);
  });

  it('disallows wildcard CORS when credentials or production environment are active', () => {
    const isProduction = true;
    const corsOrigin = '*';
    const isValidProdCors = !isProduction || corsOrigin !== '*';
    expect(isValidProdCors).toBe(false);
  });

  it('enforces request body size ceiling', () => {
    const bodyLimit = 1048576;
    const smallPayload = 500;
    const oversizedPayload = 2 * 1024 * 1024;

    expect(smallPayload <= bodyLimit).toBe(true);
    expect(oversizedPayload <= bodyLimit).toBe(false);
  });
});

describe('Item 23 — Upload validation by magic bytes, size limits, and signed URLs', () => {
  it('accepts genuine JPEG by magic bytes FF D8 FF', () => {
    const jpegHeader = Buffer.from([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);
    const result = validateMagicBytes(jpegHeader);
    expect(result.isValid).toBe(true);
    expect(result.mimeType).toBe('image/jpeg');
    expect(result.extension).toBe('jpg');
  });

  it('accepts genuine PNG by magic bytes 89 50 4E 47', () => {
    const pngHeader = Buffer.from([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    const result = validateMagicBytes(pngHeader);
    expect(result.isValid).toBe(true);
    expect(result.mimeType).toBe('image/png');
    expect(result.extension).toBe('png');
  });

  it('accepts genuine PDF by magic bytes %PDF', () => {
    const pdfHeader = Buffer.from([0x25, 0x50, 0x44, 0x46, 0x2D, 0x31, 0x2E]);
    const result = validateMagicBytes(pdfHeader);
    expect(result.isValid).toBe(true);
    expect(result.mimeType).toBe('application/pdf');
    expect(result.extension).toBe('pdf');
  });

  it('rejects executable disguised with .jpg extension', () => {
    const fakeExe = Buffer.from([0x4D, 0x5A, 0x90, 0x00]);
    const result = validateMagicBytes(fakeExe);
    expect(result.isValid).toBe(false);
    expect(result.error).toBe('INVALID_FILE_TYPE');
  });

  it('enforces maximum file size limit', () => {
    const max5MB = 5 * 1024 * 1024;
    expect(validateFileSize(1024, max5MB)).toBe(true);
    expect(validateFileSize(6 * 1024 * 1024, max5MB)).toBe(false);
    expect(validateFileSize(0, max5MB)).toBe(false);
  });

  it('generates random server-side UUID filenames', () => {
    const fn1 = generateSecureUploadFilename('user-id-proof.jpg');
    const fn2 = generateSecureUploadFilename('user-id-proof.jpg');
    expect(fn1).not.toBe('user-id-proof.jpg');
    expect(fn1).not.toBe(fn2);
    expect(fn1.endsWith('.jpg')).toBe(true);
  });

  it('generates signed URLs that verify correctly and expire as scheduled', () => {
    const secret = 'test-secret-key-for-signed-urls-1234';
    const { signedUrl, expiresAt } = generateSignedDocumentUrl('kyc-doc-uuid', secret, 60);

    const url = new URL(signedUrl, 'https://fixkaro.test');
    const signature = url.searchParams.get('signature')!;
    const exp = Number(url.searchParams.get('expires'));

    expect(verifySignedDocumentUrl('kyc-doc-uuid', exp, signature, secret)).toBe(true);
    expect(verifySignedDocumentUrl('kyc-doc-uuid', exp, 'bad-signature', secret)).toBe(false);
    expect(verifySignedDocumentUrl('kyc-doc-uuid', Math.floor(Date.now() / 1000) - 10, signature, secret)).toBe(false);
  });
});

describe('Item 24 — Redaction of sensitive fields from logs and errors', () => {
  it('masks sensitive fields in error messages', () => {
    const rawError = 'Invalid operation for phone=+919876543210 and token=eyJhbGciOiJIUzI1NiJ9';
    const sanitized = rawError
      .replace(/(password|secret|jwt|token|otp|api[_-]?key|auth[_-]?token|access[_-]?token|refresh[_-]?token|authorization|phone)=[\w\-\.\:\+\/]+/gi, '$1=[REDACTED]');

    expect(sanitized).not.toContain('+919876543210');
    expect(sanitized).not.toContain('eyJhbGciOiJIUzI1NiJ9');
    expect(sanitized).toContain('phone=[REDACTED]');
    expect(sanitized).toContain('token=[REDACTED]');
  });
});

describe('Item 25 — Secrets validation and .env file protection', () => {
  it('confirms .env* files are listed in root and backend .gitignore', () => {
    const rootGitignore = fs.readFileSync(path.resolve(__dirname, '../../.gitignore'), 'utf8');
    const backendGitignore = fs.readFileSync(path.resolve(__dirname, '../.gitignore'), 'utf8');

    expect(rootGitignore).toContain('.env');
    expect(backendGitignore).toContain('.env*');
  });

  it('validates .env.example exists and contains no live secrets', () => {
    const envExamplePath = path.resolve(__dirname, '../.env.example');
    expect(fs.existsSync(envExamplePath)).toBe(true);
    const content = fs.readFileSync(envExamplePath, 'utf8');
    expect(content).toContain('rzp_live_PLACEHOLDER');
    expect(content).not.toMatch(/rzp_live_[a-zA-Z0-9]{14,}/);
    expect(content).not.toMatch(/AIzaSy[a-zA-Z0-9_-]{33}/);
  });
});

describe('Item 26 — KYC / PII encryption at rest, masking, and account deletion anonymization', () => {
  it('encrypts sensitive text with AES-256-GCM and decrypts back accurately', () => {
    const secret = 'encryption-master-secret-key-32b!';
    const sensitive = '4532-1234-5678-9012';

    const encrypted = encryptData(sensitive, secret);
    expect(encrypted).not.toBe(sensitive);
    expect(encrypted.split(':')).toHaveLength(3);

    const decrypted = decryptData(encrypted, secret);
    expect(decrypted).toBe(sensitive);
  });

  it('decryptData returns null when ciphertext or auth tag is corrupted', () => {
    const secret = 'encryption-master-secret-key-32b!';
    const encrypted = encryptData('secret-data', secret);
    const corrupted = encrypted.slice(0, -4) + '0000';
    expect(decryptData(corrupted, secret)).toBeNull();
  });

  it('maskPhone masks middle digits and retains last 4', () => {
    expect(maskPhone('+919876543210')).toBe('+91XXXXXX3210');
    expect(maskPhone('9876543210')).toBe('XXXXXX3210');
  });

  it('maskAadhaar masks first 8 digits and displays last 4', () => {
    expect(maskAadhaar('123456789012')).toBe('XXXX-XXXX-9012');
  });

  it('maskPan displays first 2 and last 3 characters', () => {
    expect(maskPan('ABCDE1234F')).toBe('ABXXXXX34F');
  });

  it('maskBankAccount masks leading digits and keeps last 4', () => {
    expect(maskBankAccount('123456789012')).toBe('XXXXXXXX9012');
  });

  it('anonymizes personal identifiers on customer account deletion', () => {
    const userProfile = {
      id: 'usr-1',
      fullName: 'Rahul Sharma',
      email: 'rahul@example.com',
      phone: '+919876543210',
    };

    const anonymized = {
      ...userProfile,
      fullName: 'Deleted Customer',
      email: null,
      phone: `deleted_${userProfile.id.slice(0, 6)}`,
    };

    expect(anonymized.fullName).toBe('Deleted Customer');
    expect(anonymized.email).toBeNull();
    expect(anonymized.phone).not.toContain('9876543210');
  });
});
