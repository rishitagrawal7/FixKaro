/**
 * Identity document numbers. A full Aadhaar number is never stored, returned or logged: only its last
 * four digits are kept (XXXXXXXX1234). Other numbers (PAN, licence, passport, voter ID) are kept as given.
 * The document image is what the reviewer checks; the number is only a reference.
 */
const digitsOnly = (value: string) => value.replace(/\D/g, '');

/** True for an Aadhaar document, or any value with exactly 12 digits whatever separates them (an Aadhaar typed under another type). */
export function isAadhaarNumber(documentType: string | null | undefined, number: string): boolean {
  if (String(documentType ?? '').toUpperCase() === 'AADHAAR') return true;
  return digitsOnly(number).length === 12;
}

export const MASKED_AADHAAR_PREFIX = 'XXXXXXXX';

/** The value to store or show for a document number. Already-masked values and short ones are returned as is. */
export function storableDocumentNumber(documentType: string | null | undefined, number: string): string {
  const text = String(number ?? '').trim();
  if (!isAadhaarNumber(documentType, text)) return text;
  const digits = digitsOnly(text);
  if (digits.length <= 4) return text.startsWith(MASKED_AADHAAR_PREFIX) ? text : `${MASKED_AADHAAR_PREFIX}${digits}`;
  return `${MASKED_AADHAAR_PREFIX}${digits.slice(-4)}`;
}

/** A KYC document row as an API may show it, even if the row was written before the number was masked. */
export function publicKycDocument<T extends { documentType?: unknown; documentNumber?: unknown }>(doc: T): T {
  if (!doc || typeof doc.documentNumber !== 'string') return doc;
  return { ...doc, documentNumber: storableDocumentNumber(String(doc.documentType ?? ''), doc.documentNumber) };
}
