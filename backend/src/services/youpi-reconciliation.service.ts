/**
 * Checks YouPI payments against the bank's own statement, which is the only proof the money arrived.
 * A credit matches a payment when the UTR and the amount are the same and the dates are close.
 */
import { PaymentStatus, PrismaClient } from '@prisma/client';
import { normaliseUtr, YOUPI_ORDER_PREFIX } from './youpi.service.js';

/** Banks post a UPI credit on the day or shortly after. */
const DATE_SLACK_DAYS = 2;

export interface StatementRow { utr: string; amountPaise: bigint; txnDate: string; description: string }
export interface ParsedStatement { rows: StatementRow[]; skipped: { line: number; reason: string }[] }

const COLUMNS = {
  date: ['date', 'txndate', 'transactiondate', 'valuedate', 'postingdate'],
  amount: ['amount', 'credit', 'deposit', 'creditamount', 'depositamt', 'depositamount', 'cr'],
  utr: ['utr', 'utrnumber', 'utrno', 'rrn', 'referencenumber', 'reference', 'refno', 'refnochequeno', 'chqrefno', 'upirefno', 'transactionid'],
  direction: ['drcr', 'crdr', 'type'],
  description: ['description', 'narration', 'particulars', 'remarks', 'transactionremarks', 'details']
};
const MONTHS = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];

function splitCsv(text: string): string[][] {
  const rows: string[][] = [];
  let row: string[] = [];
  let cell = '';
  let quoted = false;
  // Drop the byte-order mark, and the control characters a damaged or binary file is full of: the
  // database cannot store them
  const source = text.replace(/^\uFEFF/, '').replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F]/g, '');
  for (let i = 0; i < source.length; i++) {
    const c = source[i];
    if (quoted) {
      if (c === '"' && source[i + 1] === '"') { cell += '"'; i++; }
      else if (c === '"') quoted = false;
      else cell += c;
    } else if (c === '"') quoted = true;
    else if (c === ',') { row.push(cell); cell = ''; }
    else if (c === '\n' || c === '\r') {
      if (c === '\r' && source[i + 1] === '\n') i++;
      row.push(cell); rows.push(row); row = []; cell = '';
    } else cell += c;
  }
  if (cell || row.length) { row.push(cell); rows.push(row); }
  return rows.map((r) => r.map((v) => v.trim()));
}

/** YYYY-MM-DD from the date styles Indian banks print (day first). */
export function statementDate(value: string): string | null {
  const text = value.trim().toLowerCase();
  let parts: [number, number, number] | null = null;
  let m = /^(\d{4})-(\d{1,2})-(\d{1,2})/.exec(text);
  if (m) parts = [Number(m[1]), Number(m[2]), Number(m[3])];
  if (!parts && (m = /^(\d{1,2})[-/ ](\d{1,2}|[a-z]{3})[a-z]*[-/ ](\d{2}|\d{4})\b/.exec(text))) {
    const month = /^\d+$/.test(m[2]) ? Number(m[2]) : MONTHS.indexOf(m[2]) + 1;
    parts = [Number(m[3]) + (m[3].length === 2 ? 2000 : 0), month, Number(m[1])];
  }
  if (!parts) return null;
  const [year, month, day] = parts;
  const date = new Date(Date.UTC(year, month - 1, day));
  if (date.getUTCMonth() !== month - 1 || date.getUTCDate() !== day) return null;
  return date.toISOString().slice(0, 10);
}

/** Rupees as printed ("1,234.50", "₹ 50 Cr") to paise, or null when it is not a credit. */
export function statementAmountPaise(value: string): bigint | null {
  const text = value.replace(/[₹,\s]|inr|rs\.?|cr$/gi, '');
  // Twelve digits of rupees is far past any real credit, and keeps the value inside the database's range
  const m = /^(\d{1,12})(?:\.(\d{1,2}))?$/.exec(text);
  if (!m) return null;
  const paise = BigInt(m[1]) * 100n + BigInt((m[2] ?? '').padEnd(2, '0'));
  return paise > 0n ? paise : null;
}

export function parseStatement(csv: string): ParsedStatement {
  const rows = splitCsv(csv);
  // "Deposit Amount (INR )" and "Credit (Rs.)" are the deposit and credit columns
  const key = (name: string) => name.toLowerCase().replace(/\binr\b|\brs\b/g, '').replace(/[^a-z]/g, '');
  // Banks print account details above the table, so the header is wherever these columns appear
  const headerAt = rows.findIndex((r) => {
    const names = r.map(key);
    return names.some((n) => COLUMNS.date.includes(n)) && names.some((n) => COLUMNS.amount.includes(n));
  });
  if (headerAt < 0) throw new Error('NO_HEADER');
  const names = rows[headerAt].map(key);
  const at = (aliases: string[]) => names.findIndex((n) => aliases.includes(n));
  const [dateAt, amountAt, utrAt, textAt] = [at(COLUMNS.date), at(COLUMNS.amount), at(COLUMNS.utr), at(COLUMNS.description)];

  const directionAt = at(COLUMNS.direction);
  const parsed: ParsedStatement = { rows: [], skipped: [] };
  rows.slice(headerAt + 1).forEach((r, i) => {
    const line = headerAt + i + 2;
    if (r.every((v) => !v)) return;
    const amountPaise = statementAmountPaise(r[amountAt] ?? '');
    // A debit, or a total line
    if (amountPaise === null || /^d/i.test(directionAt >= 0 ? r[directionAt] ?? '' : '')) return;
    const txnDate = statementDate(r[dateAt] ?? '');
    const description = textAt >= 0 ? r[textAt] ?? '' : '';
    // Many banks only put the 12-digit reference inside the narration
    const utr = normaliseUtr(utrAt >= 0 ? r[utrAt] : '') ?? /(?<!\d)\d{12}(?!\d)/.exec(description)?.[0] ?? '';
    if (!txnDate) parsed.skipped.push({ line, reason: 'Unreadable date' });
    else if (!utr) parsed.skipped.push({ line, reason: 'No UTR' });
    else parsed.rows.push({ utr, amountPaise, txnDate, description: description.slice(0, 500) });
  });
  return parsed;
}

const istDate = (at: Date) => new Date(at.getTime() + 5.5 * 60 * 60 * 1000).toISOString().slice(0, 10);

/** Captured YouPI payments with the day each was confirmed. */
async function capturedPayments(prisma: PrismaClient) {
  const payments = await prisma.payment.findMany({
    where: { gatewayOrderId: { startsWith: YOUPI_ORDER_PREFIX }, status: { in: [PaymentStatus.CAPTURED, PaymentStatus.REFUNDED] } },
    include: { booking: { select: { bookingReference: true } }, paymentEvents: { where: { eventType: 'YOUPI_CAPTURED' } } }
  });
  return payments.map((p) => ({ ...p, capturedOn: istDate(p.paymentEvents[0]?.processedAt ?? p.updatedAt) }));
}

const daysApart = (a: string, b: string) => Math.abs(Date.parse(a) - Date.parse(b)) / 86400000;

/** Saves new statement lines and pairs every still-unmatched credit with its payment. */
export async function importStatement(prisma: PrismaClient, csv: string, adminId: string) {
  const parsed = parseStatement(csv);
  const added = await prisma.youpiStatementLine.createMany({
    data: parsed.rows.map((r) => ({ utr: r.utr, amountPaise: r.amountPaise, txnDate: new Date(r.txnDate), description: r.description, uploadedById: adminId })),
    skipDuplicates: true // the same statement uploaded again
  });

  const byUtr = new Map((await capturedPayments(prisma)).map((p) => [p.gatewayPaymentId, p]));
  let matched = 0;
  for (const line of await prisma.youpiStatementLine.findMany({ where: { paymentId: null } })) {
    const payment = byUtr.get(line.utr);
    if (!payment || payment.amountPaise !== line.amountPaise) continue;
    if (daysApart(payment.capturedOn, line.txnDate.toISOString().slice(0, 10)) > DATE_SLACK_DAYS) continue;
    // Only while still unused: a refund may have claimed the line since it was read
    const claimed = await prisma.youpiStatementLine.updateMany({ where: { id: line.id, paymentId: null }, data: { paymentId: payment.id } });
    matched += claimed.count;
  }
  return { added: added.count, alreadyUploaded: parsed.rows.length - added.count, matched, skipped: parsed.skipped };
}

/** The day's figures, plus everything still unmatched on either side. */
export async function dailyReport(prisma: PrismaClient, date: string) {
  const payments = await capturedPayments(prisma);
  const lines = await prisma.youpiStatementLine.findMany({ orderBy: { txnDate: 'asc' } });
  const lineFor = new Map(lines.filter((l) => l.paymentId).map((l) => [l.paymentId, l]));
  const total = (items: { amountPaise: bigint }[]) => ({ count: items.length, amountPaise: Number(items.reduce((s, p) => s + p.amountPaise, 0n)) });

  const today = payments.filter((p) => p.capturedOn === date);
  const unmatchedPayments = payments
    .filter((p) => p.capturedOn <= date && !lineFor.has(p.id))
    .map((p) => ({ bookingReference: p.booking.bookingReference, utr: p.gatewayPaymentId, amountPaise: Number(p.amountPaise), confirmedOn: p.capturedOn }));
  const byUtr = new Map(payments.map((p) => [p.gatewayPaymentId, p]));
  const unmatchedCredits = lines
    .filter((l) => !l.paymentId && l.txnDate.toISOString().slice(0, 10) <= date)
    .map((l) => {
      const payment = byUtr.get(l.utr);
      const reason = !payment ? 'NO_PAYMENT' : payment.amountPaise !== l.amountPaise ? 'AMOUNT_DIFFERS' : 'DATE_DIFFERS';
      return { utr: l.utr, amountPaise: Number(l.amountPaise), date: l.txnDate.toISOString().slice(0, 10), reason, description: l.description };
    });

  const start = new Date(`${date}T00:00:00+05:30`);
  const onDay = { gte: start, lt: new Date(start.getTime() + 86400000) };
  const review = await prisma.auditLog.count({ where: { action: { in: ['YOUPI_LATE_PAYMENT_REVIEW', 'YOUPI_AMOUNT_MISMATCH', 'YOUPI_REPLAYED_UTR_REJECTED', 'YOUPI_DUPLICATE_PAYMENT'] }, createdAt: onDay } });
  const refunds = await prisma.cashRefund.findMany({
    where: { status: 'OWED', bookingId: { in: payments.map((p) => p.bookingId) } }, select: { amountPaise: true }
  });
  return {
    date,
    confirmed: total(today),
    matched: total(today.filter((p) => lineFor.has(p.id))),
    unmatchedPayments,
    unmatchedCredits,
    needsReview: review,
    refundsOwed: total(refunds)
  };
}
