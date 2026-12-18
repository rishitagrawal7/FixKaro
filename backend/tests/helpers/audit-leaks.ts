/**
 * Finds a secret value in audit rows by looking at what was written, not at digits in the raw text.
 * A random 3-digit number is "found" by plain substring search in any id or timestamp, so the check
 * looks only at the values stored in oldState / newState (and their keys' values): a value that IS the
 * secret, or that contains it as a separate word or number.
 */
export interface AuditRowLike { oldState?: unknown; newState?: unknown }

const leaves = (value: unknown, out: string[] = []): string[] => {
  if (value === null || value === undefined) return out;
  if (Array.isArray(value)) value.forEach((v) => leaves(v, out));
  else if (typeof value === 'object') Object.values(value as Record<string, unknown>).forEach((v) => leaves(v, out));
  else out.push(String(value));
  return out;
};

const escape = (text: string) => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/** The rows (by index) whose stored values contain the secret as a whole value or a separate token. */
export function rowsLeaking(rows: AuditRowLike[], secret: string): number[] {
  const standalone = new RegExp(`(^|[^A-Za-z0-9])${escape(secret)}($|[^A-Za-z0-9])`);
  return rows.flatMap((row, index) =>
    [...leaves(row.oldState), ...leaves(row.newState)].some((v) => v === secret || standalone.test(v)) ? [index] : []
  );
}
