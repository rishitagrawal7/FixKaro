/** Customers book by India's calendar, whatever time zone the server runs in. */
const IST_OFFSET_MS = 5.5 * 60 * 60 * 1000;

/** The calendar date (YYYY-MM-DD) in India at `at`, plus `plusDays`. */
export function istDate(at: Date = new Date(), plusDays = 0): string {
  return new Date(at.getTime() + IST_OFFSET_MS + plusDays * 86_400_000).toISOString().slice(0, 10);
}
