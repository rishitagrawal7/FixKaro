import { istDate } from '../utils/ist.js';

/**
 * Booking references are short and random (FXK-2026-123456), so two bookings can draw the same one.
 * The column is unique, so the database refuses the second; the creator then simply draws again.
 */
let generator: ((prefix: string) => string) | null = null;

/** Tests only: replaces the random draw, e.g. with one that collides on purpose. Pass null to restore. */
export function setBookingReferenceGeneratorForTesting(next: ((prefix: string) => string) | null): void {
  generator = next;
}

export function newBookingReference(prefix = 'FXK'): string {
  if (generator) return generator(prefix);
  const year = istDate().slice(0, 4);
  const suffix = Math.floor(100000 + Math.random() * 900000);
  return `${prefix}-${year}-${suffix}`;
}

/** True when the database refused a write because that booking reference already exists. */
export function isReferenceCollision(error: unknown): boolean {
  const e = error as { code?: string; meta?: { target?: unknown }; message?: string };
  if (e?.code !== 'P2002') return false;
  const target = Array.isArray(e.meta?.target) ? e.meta!.target.join(',') : String(e.meta?.target ?? e.message ?? '');
  return target.includes('booking_reference') || target.includes('bookingReference');
}

/**
 * Runs `create` with a fresh reference, drawing another and trying again if that reference is taken.
 * `create` must do all of its writes inside one transaction, so a refused attempt leaves nothing behind.
 */
export async function createWithUniqueReference<T>(
  create: (bookingReference: string) => Promise<T>,
  prefix = 'FXK',
  attempts = 10
): Promise<T> {
  for (let attempt = 1; ; attempt++) {
    try {
      return await create(newBookingReference(prefix));
    } catch (error) {
      if (!isReferenceCollision(error) || attempt >= attempts) throw error;
    }
  }
}
