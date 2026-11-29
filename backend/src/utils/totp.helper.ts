/**
 * RFC 6238 TOTP implementation using Node.js built-in crypto only.
 * SHA-1, 30-second period, 6-digit code, ±1 step window, replay prevention.
 */
import crypto from 'crypto';

// ---------------------------------------------------------------------------
// Base32 (RFC 4648) decoder — handles secrets from authenticator apps
// ---------------------------------------------------------------------------
const BASE32_ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

function base32Decode(input: string): Buffer {
  const sanitised = input.toUpperCase().replace(/=+$/, '').replace(/\s/g, '');
  let bits = 0;
  let value = 0;
  const output: number[] = [];
  for (const char of sanitised) {
    const idx = BASE32_ALPHABET.indexOf(char);
    if (idx < 0) continue; // skip non-base32 chars
    value = (value << 5) | idx;
    bits += 5;
    if (bits >= 8) {
      output.push((value >>> (bits - 8)) & 0xff);
      bits -= 8;
    }
  }
  return Buffer.from(output);
}

function base32Encode(buf: Buffer): string {
  let bits = 0;
  let value = 0;
  let output = '';
  for (const byte of buf) {
    value = (value << 8) | byte;
    bits += 8;
    while (bits >= 5) {
      output += BASE32_ALPHABET[(value >>> (bits - 5)) & 0x1f];
      bits -= 5;
    }
  }
  if (bits > 0) {
    output += BASE32_ALPHABET[(value << (5 - bits)) & 0x1f];
  }
  return output;
}

// ---------------------------------------------------------------------------
// Core TOTP: RFC 6238 (HOTP over time-step counter)
// ---------------------------------------------------------------------------
function computeHotp(secret: Buffer, counter: number): string {
  const counterBuf = Buffer.alloc(8);
  // Write counter as 8-byte big-endian integer
  const high = Math.floor(counter / 0x100000000);
  const low = counter >>> 0;
  counterBuf.writeUInt32BE(high, 0);
  counterBuf.writeUInt32BE(low, 4);

  const hmac = crypto.createHmac('sha1', secret).update(counterBuf).digest();
  const offset = hmac[hmac.length - 1] & 0x0f;
  const code = hmac.readUInt32BE(offset) & 0x7fffffff;
  return (code % 1_000_000).toString().padStart(6, '0');
}

function timeCounter(periodSec = 30): number {
  return Math.floor(Date.now() / 1000 / periodSec);
}

// ---------------------------------------------------------------------------
// Public API
// ---------------------------------------------------------------------------

/** Generate a 20-byte random secret and return it as a Base32 string. */
export function generateTotpSecret(): string {
  return base32Encode(crypto.randomBytes(20));
}

/** Build the otpauth:// URI for QR scanning. */
export function generateTotpUri(secret: string, issuer: string, account: string): string {
  return (
    `otpauth://totp/${encodeURIComponent(issuer)}:${encodeURIComponent(account)}` +
    `?secret=${secret}&issuer=${encodeURIComponent(issuer)}&algorithm=SHA1&digits=6&period=30`
  );
}

/**
 * Verify a 6-digit TOTP token against a base32 secret.
 * @param token       6-digit string from the user
 * @param secret      Base32 secret stored for this admin user
 * @param lastUsedCounter The counter value of the last accepted code (replay guard)
 * @param window      How many steps ±1 to accept (default 1 = ±30 s drift)
 * @returns { valid, counter } — counter is the step that matched (store as lastUsedCounter)
 */
export function verifyTotp(
  token: string,
  secret: string,
  lastUsedCounter?: number | null,
  window = 1,
): { valid: boolean; counter: number } {
  if (!/^\d{6}$/.test(token)) return { valid: false, counter: -1 };

  const secretBuf = base32Decode(secret);
  const now = timeCounter(30);

  for (let delta = -window; delta <= window; delta++) {
    const counter = now + delta;
    if (computeHotp(secretBuf, counter) === token) {
      // Replay guard: reject if this exact counter was already used
      if (lastUsedCounter !== undefined && lastUsedCounter !== null && counter <= lastUsedCounter) {
        return { valid: false, counter: -1 };
      }
      return { valid: true, counter };
    }
  }
  return { valid: false, counter: -1 };
}

// ---------------------------------------------------------------------------
// Recovery codes — 8 random 8-hex-char codes, SHA-256 hashed for storage
// ---------------------------------------------------------------------------

export function generateRecoveryCodes(): { plaintext: string[]; hashes: string[] } {
  const plaintext: string[] = [];
  const hashes: string[] = [];
  for (let i = 0; i < 8; i++) {
    const code = crypto.randomBytes(4).toString('hex').toUpperCase(); // e.g. A3F2B1C9
    plaintext.push(code);
    hashes.push(crypto.createHash('sha256').update(code).digest('hex'));
  }
  return { plaintext, hashes };
}

export function verifyRecoveryCode(input: string, hashes: string[]): { valid: boolean; usedIndex: number } {
  const hash = crypto.createHash('sha256').update(input.toUpperCase().trim()).digest('hex');
  const usedIndex = hashes.indexOf(hash);
  return { valid: usedIndex >= 0, usedIndex };
}

// ---------------------------------------------------------------------------
// Encrypt / decrypt secret for storage using AES-256-GCM + JWT_SECRET
// ---------------------------------------------------------------------------

function deriveKey(jwtSecret: string): Buffer {
  return crypto.createHash('sha256').update(jwtSecret).digest(); // 32 bytes
}

export function encryptTotpSecret(secret: string, jwtSecret: string): string {
  const key = deriveKey(jwtSecret);
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv('aes-256-gcm', key, iv);
  const enc = Buffer.concat([cipher.update(secret, 'utf8'), cipher.final()]);
  const tag = cipher.getAuthTag();
  // Format: iv(12):tag(16):ciphertext — all hex
  return `${iv.toString('hex')}:${tag.toString('hex')}:${enc.toString('hex')}`;
}

export function decryptTotpSecret(encrypted: string, jwtSecret: string): string {
  const parts = encrypted.split(':');
  if (parts.length < 3) {
    // Legacy plain base32 secret (not encrypted) — return as-is
    return encrypted;
  }
  const key = deriveKey(jwtSecret);
  const iv = Buffer.from(parts[0], 'hex');
  const tag = Buffer.from(parts[1], 'hex');
  if (tag.length !== 16) {
    throw new Error('Invalid TOTP GCM auth tag length');
  }
  const data = Buffer.from(parts.slice(2).join(':'), 'hex');
  const decipher = crypto.createDecipheriv('aes-256-gcm', key, iv, { authTagLength: 16 });
  decipher.setAuthTag(tag);
  return decipher.update(data).toString('utf8') + decipher.final('utf8');
}
