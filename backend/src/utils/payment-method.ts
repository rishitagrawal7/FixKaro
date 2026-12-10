export type CanonicalPaymentMethod = 'COD' | 'UPI' | 'CARD' | 'NETBANKING';

/**
 * Maps client payment-method codes and display labels
 * (e.g. "Pay on Completion (Cash / UPI at Doorstep)") to a canonical code.
 * Unknown values return null so they are never treated as pay-after-service.
 */
export function normalizePaymentMethod(input?: string | null): CanonicalPaymentMethod | null {
  const value = (input ?? '').trim().toUpperCase().replace(/[\s_-]+/g, ' ');
  // Pay-after-service first: its display label also mentions UPI
  if (/^(COD|CASH ON DELIVERY|PAY AFTER SERVICE|PAY ON COMPLETION)\b/.test(value)) return 'COD';
  if (/^UPI\b/.test(value)) return 'UPI';
  if (/^(CARD|CREDIT|DEBIT)\b/.test(value)) return 'CARD';
  if (/^NET ?BANKING\b/.test(value)) return 'NETBANKING';
  return null;
}
