import crypto from 'node:crypto';
import type { PrismaClient } from '@prisma/client';

/**
 * Values that must be unique in the database (a phone, a referral code) without relying on the clock.
 * A few digits of the clock repeat within minutes, so a row left behind by an earlier run could collide.
 * These start at a random point once per process and then count up: no repeats in a run, and a repeat
 * across runs needs the same value out of billions.
 */
let nextPhone = 6_000_000_000 + crypto.randomInt(0, 3_900_000_000);
let nextCode = crypto.randomInt(0, 36 ** 5);
const createdPhones = new Set<string>();

/** A valid-looking Indian mobile number (+91 and 10 digits starting 6 to 9). */
export function uniquePhone(): string {
  nextPhone = nextPhone >= 9_999_999_999 ? 6_000_000_000 : nextPhone + 1;
  const phone = `+91${nextPhone}`;
  createdPhones.add(phone);
  return phone;
}

/** A referral-style code: the prefix, then 5 base-36 characters that count up (20 characters at most). */
export function uniqueCode(prefix: string): string {
  nextCode = (nextCode + 1) % 36 ** 5;
  return `${prefix}${nextCode.toString(36).toUpperCase().padStart(5, '0')}`.slice(0, 20);
}

/** Removes the users this file made through uniquePhone() (best effort, like the files' own cleanup). */
export async function cleanupCreatedPhones(prisma: PrismaClient): Promise<void> {
  if (createdPhones.size === 0) return;
  await prisma.user.deleteMany({ where: { phone: { in: [...createdPhones] } } }).catch(() => undefined);
  createdPhones.clear();
}
