/**
 * Truecaller 1-tap login. The app gets an authorization code from the Truecaller app; only the server
 * turns it into a verified phone number, so a client can never name its own number.
 * Flow: our signed single-use state -> app asks Truecaller -> server exchanges the code (PKCE) at
 * Truecaller, reads the profile, and requires its "phone number verified" flag.
 */
import crypto from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { getEnv } from '../config/env.js';
import { isFeatureEnabled } from './feature-flag.service.js';

export const TRUECALLER_FLAG = 'login_truecaller_enabled';
export type TruecallerApp = 'CUSTOMER' | 'WORKER';
export const STATE_TTL_SECONDS = 300;

export interface TruecallerUserInfo {
  sub?: string;
  phone_number?: string;
  phone_number_country_code?: string;
  phone_number_verified?: boolean;
}

/** Truecaller's side, replaceable in tests. Errors never carry the code, verifier or tokens. */
export interface TruecallerClient {
  exchangeCode(input: { clientId: string; code: string; codeVerifier: string }): Promise<{ accessToken: string }>;
  fetchUserInfo(accessToken: string): Promise<TruecallerUserInfo>;
}

/** REJECTED: Truecaller refused the code or token. UNAVAILABLE: it could not be reached or failed. */
export class TruecallerError extends Error {
  constructor(public readonly kind: 'REJECTED' | 'UNAVAILABLE') {
    super(`Truecaller ${kind.toLowerCase()}`);
  }
}

const DEFAULT_API_BASE = 'https://oauth-account-noneu.truecaller.com';
// A different server is for tests; in production only an https one is accepted, so tokens are never sent in clear
const apiBase = () => {
  const override = getEnv().TRUECALLER_API_BASE;
  const usable = override && (process.env.NODE_ENV !== 'production' || override.startsWith('https://'));
  return (usable ? override : DEFAULT_API_BASE).replace(/\/$/, '');
};
const RETRY_PAUSE_MS = 200;
const pause = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

export class HttpTruecallerClient implements TruecallerClient {
  private async call(url: string, init: RequestInit): Promise<unknown> {
    let res: Response;
    try {
      res = await fetch(url, { ...init, signal: AbortSignal.timeout(getEnv().TRUECALLER_TIMEOUT_MS) });
    } catch {
      throw new TruecallerError('UNAVAILABLE');
    }
    if (res.status >= 500) throw new TruecallerError('UNAVAILABLE');
    if (!res.ok) throw new TruecallerError('REJECTED');
    try {
      return await res.json();
    } catch {
      throw new TruecallerError('UNAVAILABLE');
    }
  }

  async exchangeCode({ clientId, code, codeVerifier }: { clientId: string; code: string; codeVerifier: string }) {
    const body = new URLSearchParams({ grant_type: 'authorization_code', client_id: clientId, code, code_verifier: codeVerifier });
    // One try only: an authorization code is single use, and a timeout may mean Truecaller already took it
    const json = (await this.call(`${apiBase()}/v1/token`, {
      method: 'POST',
      headers: { 'content-type': 'application/x-www-form-urlencoded' },
      body
    })) as { access_token?: string };
    if (!json?.access_token) throw new TruecallerError('REJECTED');
    return { accessToken: json.access_token };
  }

  async fetchUserInfo(accessToken: string) {
    // A read, safe to repeat: one more try if Truecaller was unreachable or slow, never more
    const request = () => this.call(`${apiBase()}/v1/userinfo`, { headers: { authorization: `Bearer ${accessToken}` } });
    try {
      return (await request()) as TruecallerUserInfo;
    } catch (error) {
      if (!(error instanceof TruecallerError) || error.kind !== 'UNAVAILABLE') throw error;
      await pause(RETRY_PAUSE_MS);
      return (await request()) as TruecallerUserInfo;
    }
  }
}

let client: TruecallerClient = new HttpTruecallerClient();

/** Tests only: replaces Truecaller's side. Pass null to restore the real one. */
export function setTruecallerClientForTesting(next: TruecallerClient | null): void {
  client = next ?? new HttpTruecallerClient();
}

export const getTruecallerClient = () => client;

/** The client ID registered for this app, or null when it has not been set up. */
export function clientIdFor(app: TruecallerApp): string | null {
  const env = getEnv();
  const id = app === 'CUSTOMER' ? env.TRUECALLER_CLIENT_ID_CUSTOMER : env.TRUECALLER_CLIENT_ID_WORKER;
  return id?.trim() || null;
}

/** Off unless an admin switched it on and this app has a client ID. */
export async function truecallerAvailable(prisma: PrismaClient, app: TruecallerApp): Promise<boolean> {
  return (await isFeatureEnabled(prisma, TRUECALLER_FLAG)) && clientIdFor(app) !== null;
}

const sign = (payload: string) => crypto.createHmac('sha256', getEnv().JWT_SECRET).update(`truecaller-state:${payload}`).digest('base64url');

/** A state that only this server could have made, for one app, valid for a few minutes. */
export function issueState(app: string, now = Date.now()): string {
  const payload = `${app}.${now + STATE_TTL_SECONDS * 1000}.${crypto.randomBytes(16).toString('base64url')}`;
  return `v1.${payload}.${sign(payload)}`;
}

export type StateCheck = { ok: true; key: string; expiresAt: Date } | { ok: false; reason: 'MALFORMED' | 'BAD_SIGNATURE' | 'WRONG_APP' | 'EXPIRED' };

export function checkState(state: string, app: string, now = Date.now()): StateCheck {
  const parts = state.split('.');
  if (parts.length !== 5 || parts[0] !== 'v1') return { ok: false, reason: 'MALFORMED' };
  const [, stateApp, expiry, nonce, signature] = parts;
  const payload = `${stateApp}.${expiry}.${nonce}`;
  const expected = Buffer.from(sign(payload));
  const given = Buffer.from(signature);
  if (expected.length !== given.length || !crypto.timingSafeEqual(expected, given)) return { ok: false, reason: 'BAD_SIGNATURE' };
  if (stateApp !== app) return { ok: false, reason: 'WRONG_APP' };
  const expiresAt = Number(expiry);
  if (!Number.isFinite(expiresAt) || expiresAt < now) return { ok: false, reason: 'EXPIRED' };
  return { ok: true, key: `tc:state:${crypto.createHash('sha256').update(nonce).digest('hex')}`, expiresAt: new Date(expiresAt + 60_000) };
}

/** Uses a state up. The unique key makes this atomic: the second use of the same state always loses. */
export async function consumeState(prisma: PrismaClient, check: Extract<StateCheck, { ok: true }>): Promise<boolean> {
  try {
    await prisma.rateLimitRecord.create({ data: { key: check.key, points: 1, expireAt: check.expiresAt } });
    // Used states are only needed until they expire; clear old ones now and then so the table stays small
    if (Math.random() < 0.05) {
      await prisma.rateLimitRecord.deleteMany({ where: { key: { startsWith: 'tc:state:' }, expireAt: { lt: new Date() } } }).catch(() => undefined);
    }
    return true;
  } catch (error) {
    if ((error as { code?: string }).code === 'P2002') return false;
    throw error;
  }
}
