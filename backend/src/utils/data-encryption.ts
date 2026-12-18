/**
 * Encryption for stored bank account numbers (AES-256-GCM).
 *
 * Stored form: enc:v1:<keyId>:<iv>:<tag>:<ciphertext> (base64url). keyId names the key that wrote it, so
 * a key can be rotated: set DATA_ENCRYPTION_KEY to the new key and DATA_ENCRYPTION_KEY_PREVIOUS to the
 * old one, then run scripts/encrypt_bank_accounts.ts --apply. See docs/DATA_ENCRYPTION.md.
 * Keys and plaintext are never logged.
 */
import crypto from 'node:crypto';

const PREFIX = 'enc:v1:';

/** A 32-byte key written as base64 (44 characters) or hex (64 characters); null when it is neither. */
export function parseDataKey(value: string | undefined | null): Buffer | null {
  const text = (value ?? '').trim();
  if (/^[0-9a-fA-F]{64}$/.test(text)) return Buffer.from(text, 'hex');
  if (!/^[A-Za-z0-9+/_-]{43}=?$/.test(text)) return null;
  const key = Buffer.from(text, 'base64');
  return key.length === 32 ? key : null;
}

function currentKey(): Buffer {
  const key = parseDataKey(process.env.DATA_ENCRYPTION_KEY);
  if (key) return key;
  // Production refuses to start without a real key (utils/production-guard.ts). Local and test runs
  // derive one from their own JWT secret, so no key is written in the code.
  if ((process.env.NODE_ENV !== 'development' && process.env.NODE_ENV !== 'test') || process.env.DATA_ENCRYPTION_KEY) {
    throw new Error('DATA_ENCRYPTION_KEY must be 32 bytes (base64 or 64 hex characters)');
  }
  return crypto.createHash('sha256').update(`fixkaro-local-data-key:${process.env.JWT_SECRET ?? ''}`).digest();
}

const keyId = (key: Buffer) => crypto.createHash('sha256').update(key).digest('hex').slice(0, 8);

export const isEncrypted = (value: string | null | undefined): boolean => !!value && value.startsWith(PREFIX);

export function encryptField(plain: string): string {
  const key = currentKey();
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv('aes-256-gcm', key, iv);
  const data = Buffer.concat([cipher.update(plain, 'utf8'), cipher.final()]);
  return PREFIX + [keyId(key), iv.toString('base64url'), cipher.getAuthTag().toString('base64url'), data.toString('base64url')].join(':');
}

/** The plain value. A value that was never encrypted (a row from before the backfill) is returned as is. */
export function decryptField(value: string): string {
  if (!isEncrypted(value)) return value;
  const [id, iv, tag, data] = value.slice(PREFIX.length).split(':');
  const previous = parseDataKey(process.env.DATA_ENCRYPTION_KEY_PREVIOUS);
  const key = [currentKey(), previous].find((k): k is Buffer => !!k && keyId(k) === id);
  if (!key) throw new Error('No key for this encrypted value: check DATA_ENCRYPTION_KEY / DATA_ENCRYPTION_KEY_PREVIOUS');
  const decipher = crypto.createDecipheriv('aes-256-gcm', key, Buffer.from(iv, 'base64url'), { authTagLength: 16 });
  decipher.setAuthTag(Buffer.from(tag, 'base64url'));
  return Buffer.concat([decipher.update(Buffer.from(data, 'base64url')), decipher.final()]).toString('utf8');
}

/** True when a value is encrypted with a key other than the current one (to be re-encrypted). */
export const needsRotation = (value: string): boolean => isEncrypted(value) && value.slice(PREFIX.length).split(':')[0] !== keyId(currentKey());

export const last4 = (account: string): string => account.slice(-4);
export const maskAccount = (lastFour: string | null | undefined): string => `XXXXXX${lastFour ?? ''}`;
/** A UPI id has an @; anything else stored as a payout destination is a bank account number. */
export const isUpi = (value: string): boolean => value.includes('@');

/** A payout batch item as the API may show it: never the encrypted account. */
export function publicBatchItem<T extends Record<string, any>>(item: T) {
  const { bankAccountEnc: _enc, ...rest } = item;
  const account: string | null = rest.bankAccount ?? null;
  return { ...rest, bankAccount: account && !isUpi(account) && !account.startsWith('XXXXXX') ? maskAccount(last4(account)) : account };
}

/** The stored fields for a batch item's account: UPI as is, a bank number encrypted plus its mask. */
export function batchAccountFields(account: string | null | undefined) {
  if (!account) return { bankAccount: null, bankAccountEnc: null, bankLast4: null };
  if (isUpi(account)) return { bankAccount: account, bankAccountEnc: null, bankLast4: null };
  return { bankAccount: maskAccount(last4(account)), bankAccountEnc: encryptField(account), bankLast4: last4(account) };
}
