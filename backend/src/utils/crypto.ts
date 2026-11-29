import crypto from 'node:crypto';

export function constantTimeCompare(a: string, b: string): boolean {
  const bufA = Buffer.from(a);
  const bufB = Buffer.from(b);
  if (bufA.length !== bufB.length) return false;
  return crypto.timingSafeEqual(bufA, bufB);
}

export function hashValue(value: string): string {

  return crypto.createHash('sha256').update(value).digest('hex');
}

export function deterministicUuid(namespace: string, id: string): string {
  const hash = crypto.createHash('sha256').update(`${namespace}:${id}`).digest('hex');
  const p1 = hash.substring(0, 8);
  const p2 = hash.substring(8, 12);
  const p3 = '5' + hash.substring(13, 16);
  const variantByte = (parseInt(hash.substring(16, 18), 16) & 0x3f) | 0x80;
  const p4 = variantByte.toString(16).padStart(2, '0') + hash.substring(18, 20);
  const p5 = hash.substring(20, 32);
  return `${p1}-${p2}-${p3}-${p4}-${p5}`;
}

export function generateOtp(): string {
  // 6-digit secure random integer
  return crypto.randomInt(100000, 999999).toString();
}

export function generateRandomToken(): string {
  return crypto.randomBytes(32).toString('hex');
}

export interface JwtPayload {
  sub: string; // userId
  role: string;
  iat: number;
  exp: number;
  [key: string]: any;
}

function base64UrlEncode(str: string): string {
  return Buffer.from(str)
    .toString('base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');
}

function base64UrlDecode(str: string): string {
  let base64 = str.replace(/-/g, '+').replace(/_/g, '/');
  while (base64.length % 4) {
    base64 += '=';
  }
  return Buffer.from(base64, 'base64').toString('utf8');
}

export function signJwt(payload: { userId: string; role: string; [key: string]: any }, secret: string, expiresInSeconds = 900): string {
  const header = { alg: 'HS256', typ: 'JWT' };
  const now = Math.floor(Date.now() / 1000);
  const fullPayload: JwtPayload = {
    iss: 'fixkaro-auth',
    aud: 'fixkaro-api',
    ...payload,
    sub: payload.userId,
    role: payload.role,
    iat: now,
    exp: now + expiresInSeconds
  };

  const encodedHeader = base64UrlEncode(JSON.stringify(header));
  const encodedPayload = base64UrlEncode(JSON.stringify(fullPayload));

  const signatureInput = `${encodedHeader}.${encodedPayload}`;
  const signature = crypto
    .createHmac('sha256', secret)
    .update(signatureInput)
    .digest('base64url');

  return `${signatureInput}.${signature}`;
}

export function verifyJwt(token: string, secret: string): JwtPayload {
  const parts = token.split('.');
  if (parts.length !== 3) {
    throw new Error('Invalid JWT format');
  }

  const [encodedHeader, encodedPayload, signature] = parts;

  let header: { alg?: string; typ?: string };
  try {
    header = JSON.parse(base64UrlDecode(encodedHeader));
  } catch {
    throw new Error('Invalid JWT header');
  }

  if (!header || header.alg !== 'HS256' || header.typ !== 'JWT') {
    throw new Error('Invalid or unpinned JWT algorithm');
  }

  const signatureInput = `${encodedHeader}.${encodedPayload}`;
  const expectedSignature = crypto
    .createHmac('sha256', secret)
    .update(signatureInput)
    .digest('base64url');

  if (!constantTimeCompare(signature, expectedSignature)) {
    throw new Error('Invalid JWT signature');
  }

  const payload: JwtPayload = JSON.parse(base64UrlDecode(encodedPayload));
  const now = Math.floor(Date.now() / 1000);

  if (payload.exp && payload.exp < now) {
    throw new Error('JWT token expired');
  }

  if (payload.iss && payload.iss !== 'fixkaro-auth') {
    throw new Error('Invalid JWT issuer');
  }

  if (payload.aud && payload.aud !== 'fixkaro-api') {
    throw new Error('Invalid JWT audience');
  }

  return payload;
}

export function hashPassword(password: string): string {
  const salt = crypto.randomBytes(16).toString('hex');
  const derivedKey = crypto.scryptSync(password, salt, 64);
  return `${salt}:${derivedKey.toString('hex')}`;
}

export function verifyPassword(password: string, storedHash: string): boolean {
  try {
    const [salt, key] = storedHash.split(':');
    if (!salt || !key) return false;
    const keyBuffer = Buffer.from(key, 'hex');
    const derivedKey = crypto.scryptSync(password, salt, 64);
    return crypto.timingSafeEqual(keyBuffer, derivedKey);
  } catch {
    return false;
  }
}

/**
 * Authenticated AES-256-GCM Encryption with random 12-byte IV and 16-byte auth tag.
 * Key derived via SHA-256 from environment secret.
 */
export function encryptData(plaintext: string, secretKey: string): string {
  const iv = crypto.randomBytes(12);
  const key = crypto.createHash('sha256').update(secretKey).digest();
  const cipher = crypto.createCipheriv('aes-256-gcm', key, iv);
  let encrypted = cipher.update(plaintext, 'utf8', 'hex');
  encrypted += cipher.final('hex');
  const authTag = cipher.getAuthTag().toString('hex');
  return `${iv.toString('hex')}:${authTag}:${encrypted}`;
}

/**
 * Authenticated AES-256-GCM Decryption.
 * Verifies auth tag and returns null if ciphertext was tampered with or invalid.
 */
export function decryptData(ciphertext: string, secretKey: string): string | null {
  try {
    const parts = ciphertext.split(':');
    if (parts.length !== 3) return null;
    const [ivHex, authTagHex, encryptedHex] = parts;
    const iv = Buffer.from(ivHex, 'hex');
    const authTag = Buffer.from(authTagHex, 'hex');
    if (authTag.length !== 16) return null;
    const key = crypto.createHash('sha256').update(secretKey).digest();
    const decipher = crypto.createDecipheriv('aes-256-gcm', key, iv, { authTagLength: 16 });
    decipher.setAuthTag(authTag);
    let decrypted = decipher.update(encryptedHex, 'hex', 'utf8');
    decrypted += decipher.final('utf8');
    return decrypted;
  } catch {
    return null;
  }
}

export function maskPhone(phone: string): string {
  if (!phone || phone.length < 4) return '***';
  const clean = phone.trim();
  const visible = clean.slice(-4);
  const prefix = clean.startsWith('+91') ? '+91' : clean.startsWith('+') ? clean.slice(0, 3) : '';
  const digitsToMask = clean.slice(prefix.length, clean.length - 4);
  return `${prefix}${'X'.repeat(digitsToMask.length)}${visible}`;
}

export function maskAadhaar(aadhaar: string): string {
  const digits = aadhaar.replace(/\D/g, '');
  if (digits.length !== 12) return 'XXXX-XXXX-XXXX';
  return `XXXX-XXXX-${digits.slice(-4)}`;
}

export function maskPan(pan: string): string {
  const clean = pan.trim().toUpperCase();
  if (clean.length !== 10) return 'XXXXXXXXXX';
  return `${clean.slice(0, 2)}XXXXX${clean.slice(-3)}`;
}

export function maskBankAccount(account: string): string {
  const clean = account.trim();
  if (clean.length < 4) return '****';
  return `${'X'.repeat(Math.max(0, clean.length - 4))}${clean.slice(-4)}`;
}
