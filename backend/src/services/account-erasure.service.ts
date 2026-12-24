/**
 * Account deletion for customers and workers.
 *
 * Refused while anything is still owed either way (open jobs, refunds, cash, payouts, unpaid earnings).
 * Otherwise, in one transaction: sessions and device tokens go; name, phone, email, addresses, photos,
 * documents, bank details and chat are removed; a professional's date of birth, gender, city, PIN code,
 * last location and profile text are cleared too. Bookings, payments, ledger and payout rows stay as
 * anonymous records for the accounts. Uploaded files are deleted from storage only after that has committed;
 * one that storage cannot delete is remembered and retried (retryPendingFileDeletions).
 */
import { uploaderOf } from '../utils/storage-urls.js';
import { Prisma, PrismaClient, BookingStatus } from '@prisma/client';
import { getAmountDuePaise, getCashInHandPaise, getPendingCashPaise } from './worker-balance.service.js';
import { getWorkerBalance } from './worker-balance.service.js';
import { deleteStoredFile } from './file-storage.service.js';

export const DELETED_TEXT = '[deleted]';
const DELETED_PROFESSIONAL = 'Deleted Professional';
const URL_IN_TEXT = /https?:\/\/[^\s"'<>)\]]+/g;

export interface Blocker { code: string; message: string }

const OPEN_BOOKING: BookingStatus[] = ['CREATED', 'CONFIRMED', 'ASSIGNING_WORKER', 'ASSIGNED', 'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS'] as BookingStatus[];

interface Subject {
  userId: string;
  phone: string;
  email: string | null;
  customerId: string | null;
  workerProfileId: string | null;
}

async function findSubject(db: any, userId: string): Promise<Subject | null> {
  const user = await db.user.findUnique({ where: { id: userId }, include: { customerProfile: true, workerProfile: true } });
  if (!user) return null;
  return {
    userId: user.id,
    phone: user.phone,
    email: user.email,
    customerId: user.customerProfile?.id ?? null,
    workerProfileId: user.workerProfile?.id ?? null,
  };
}

/** Why this account cannot be deleted yet, or null. */
export async function deletionBlocker(db: any, userId: string): Promise<Blocker | null> {
  const subject = await findSubject(db, userId);
  if (!subject) return { code: 'ACCOUNT_NOT_FOUND', message: 'Account not found.' };

  // A complaint still being looked at needs both sides' records
  const parties = [subject.userId, subject.customerId, subject.workerProfileId].filter(Boolean) as string[];
  const involved = { OR: [{ customerId: { in: parties } }, { workerId: { in: parties } }] };
  if (
    (await db.supportDispute.count({ where: { AND: [involved, { status: { in: ['OPEN', 'UNDER_REVIEW'] } }] } })) ||
    (await db.warrantyClaim.count({ where: { AND: [involved, { status: { in: ['SUBMITTED', 'IN_REVIEW', 'APPROVED', 'ASSIGNED', 'REWORK_IN_PROGRESS'] } }] } })) ||
    // A customer's complaint is stored as a ticket on the professional
    (await db.workerSupportTicket.count({
      where: {
        status: { notIn: ['RESOLVED', 'CLOSED'] },
        messages: { some: { senderRole: 'CUSTOMER' } },
        OR: [{ workerId: { in: parties } }, { messages: { some: { senderId: subject.userId } } }],
      },
    })) ||
    // A complaint the office logged by phone or in person is still open
    (await db.customerSupportTicket.count({
      where: { customerId: subject.userId, loggedById: { not: null }, status: { notIn: ['RESOLVED', 'CLOSED'] } },
    })) ||
    (await db.customerSosIncident.count({ where: { AND: [involved, { status: { in: ['ACTIVE', 'ACKNOWLEDGED', 'DISPATCHED_RESPONDER'] } }] } }))
  ) {
    return { code: 'OPEN_COMPLAINT', message: 'A complaint, warranty claim or safety alert involving you is still open. Delete your account after it is closed.' };
  }

  if (subject.customerId) {
    if (await db.booking.count({ where: { customerId: subject.customerId, status: { in: OPEN_BOOKING } } })) {
      return { code: 'ACTIVE_BOOKINGS_EXIST', message: 'You have an active booking. Wait until it is finished or cancel it, then delete your account.' };
    }
    const bookings = await db.booking.findMany({ where: { customerId: subject.customerId }, select: { id: true, totalPaise: true, status: true } });
    const ids = bookings.map((b: any) => b.id);
    if (await db.paymentRefund.count({ where: { payment: { bookingId: { in: ids } }, status: 'PENDING' } })) {
      return { code: 'REFUND_PENDING', message: 'A refund to you is still being processed. Delete your account after it arrives.' };
    }
    if (db.cashRefund && await db.cashRefund.count({ where: { bookingId: { in: ids }, status: 'OWED' } })) {
      return { code: 'REFUND_PENDING', message: 'A cash refund is still owed to you. Delete your account after you receive it.' };
    }
    for (const booking of bookings.filter((b: any) => b.status === 'COMPLETED')) {
      const cash = await db.cashCollection.findMany({ where: { bookingId: booking.id, status: { in: ['CONFIRMED', 'PENDING_CONFIRMATION'] } } });
      if (cash.some((c: any) => c.status === 'PENDING_CONFIRMATION')) {
        return { code: 'CASH_DUE', message: 'A cash payment for one of your bookings is not confirmed yet. Please settle it first.' };
      }
      const paidCash = cash.reduce((sum: number, c: any) => sum + Number(c.amountPaise), 0);
      // A booking with no cash record at all predates cash tracking; only a part payment is still owed
      if (cash.length && (await getAmountDuePaise(db, booking)) > paidCash) {
        return { code: 'CASH_DUE', message: 'An amount is still due on one of your bookings. Please pay it first.' };
      }
    }
  }

  if (subject.workerProfileId) {
    const workerIds = [subject.userId, subject.workerProfileId];
    if (await db.booking.count({ where: { workerId: subject.workerProfileId, status: { in: OPEN_BOOKING } } })) {
      return { code: 'ACTIVE_JOBS_EXIST', message: 'You have an active job. Finish it, then delete your account.' };
    }
    if (await db.workerPayout.count({ where: { workerId: { in: workerIds }, status: { in: ['REQUESTED', 'PROCESSING'] } } })) {
      return { code: 'PENDING_PAYOUT_EXISTS', message: 'A payout to you is still pending. Delete your account after it is paid.' };
    }
    const worker = { id: subject.workerProfileId, userId: subject.userId };
    if ((await getCashInHandPaise(db, worker)) + (await getPendingCashPaise(db, worker)) > 0) {
      return { code: 'CASH_DUE', message: 'You are holding cash that must be handed to FixKaro. Settle it, then delete your account.' };
    }
    if ((await getWorkerBalance(db, subject.userId)).availableBalancePaise > 0) {
      return { code: 'UNPAID_EARNINGS', message: 'You have earnings you have not withdrawn. Request a payout, then delete your account.' };
    }
  }
  return null;
}

async function uploadedFiles(db: any, subject: Subject, bookingIds: string[]): Promise<string[]> {
  const ids = [subject.userId, subject.workerProfileId].filter(Boolean) as string[];
  const urls: (string | null)[] = [];
  const chat = await db.bookingChatMessage.findMany({ where: { OR: [{ senderId: subject.userId }, { bookingId: { in: bookingIds } }] }, select: { attachmentUrl: true } });
  urls.push(...chat.map((m: any) => m.attachmentUrl));
  if (subject.workerProfileId) {
    const profile = await db.workerProfile.findUnique({ where: { id: subject.workerProfileId }, select: { avatarUrl: true } });
    urls.push(profile?.avatarUrl ?? null);
    for (const [model, field] of [['workerKycDocument', 'documentUrl'], ['workerCertificate', 'documentUrl'], ['workerJobProof', 'fileUrl']]) {
      const rows = await db[model].findMany({ where: { workerId: { in: ids } }, select: { [field]: true } });
      urls.push(...rows.map((r: any) => r[field]));
    }
  }
  const ratings = await db.workerRating.findMany({ where: { customerId: subject.userId }, select: { photoUrls: true } });
  for (const r of ratings) urls.push(...((r.photoUrls as string[] | null) ?? []));
  // Support-ticket photos are only links inside the text the person wrote
  if (subject.workerProfileId) {
    const tickets = await db.workerSupportTicket.findMany({ where: { workerId: { in: ids } }, select: { description: true, messages: { select: { senderId: true, messageText: true } } } });
    for (const t of tickets) {
      const texts = [t.description, ...t.messages.filter((m: any) => m.senderId === subject.userId).map((m: any) => m.messageText)];
      urls.push(...texts.flatMap((text: string) => text.match(URL_IN_TEXT) ?? []).filter((u: string) => u.includes('support-tickets')));
    }
  }
  // Only what this person uploaded: a URL in their chat or review may point at someone else's file
  const own = urls.filter((u): u is string => !!u).filter((u) => {
    const owner = uploaderOf(u);
    return owner === null || owner === subject.userId;
  });
  // Photos taken at the customer's home for their bookings go with them, whoever took them
  const homePhotos = await db.workerJobProof.findMany({ where: { bookingId: { in: bookingIds } }, select: { fileUrl: true } });
  return [...new Set([...own, ...homePhotos.map((p: any) => p.fileUrl as string)])];
}

const FILES_PENDING = 'ACCOUNT_ERASURE_FILES_PENDING';

/** Deletes what it can; the URLs that are left stay on the record for the next attempt. */
async function deleteRecordedFiles(prisma: PrismaClient, record: { id: string; newState: unknown }): Promise<number> {
  const left: string[] = [];
  for (const url of ((record.newState as { urls?: string[] } | null)?.urls ?? [])) {
    try {
      await deleteStoredFile(url);
    } catch {
      left.push(url);
    }
  }
  await prisma.auditLog.update({
    where: { id: record.id },
    data: left.length ? { newState: { urls: left } } : { action: 'ACCOUNT_ERASURE_FILES_DELETED', newState: Prisma.DbNull },
  });
  return left.length;
}

/** Scheduled: files of already-deleted accounts that storage could not remove at the time. Safe to repeat. */
export async function retryPendingFileDeletions(prisma: PrismaClient): Promise<{ accounts: number; filesLeft: number }> {
  const records = await prisma.auditLog.findMany({ where: { action: FILES_PENDING }, orderBy: { createdAt: 'asc' }, take: 50 });
  let filesLeft = 0;
  for (const record of records) filesLeft += await deleteRecordedFiles(prisma, record);
  return { accounts: records.length, filesLeft };
}

/** Removes the phone number and email from every text column, wherever a record copied them. */
async function sweepContactDetails(tx: any, subject: Subject): Promise<void> {
  const local = subject.phone.replace(/^\+91/, '');
  const needles = [local, subject.email].filter((n): n is string => !!n);
  // A phone number only as a whole number (never digits inside a longer reference); email in any case
  const literal = (text: string) => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const rules: [string, string][] = [[`(^|[^0-9])(\\+?91)?${literal(local)}(?![0-9])`, `\\1${DELETED_TEXT}`]];
  if (subject.email) rules.push([literal(subject.email), DELETED_TEXT]);
  const columns: { table_name: string; column_name: string; data_type: string }[] = await tx.$queryRaw(
    Prisma.sql`SELECT c.table_name, c.column_name, c.data_type FROM information_schema.columns c
     JOIN information_schema.tables t ON t.table_schema = c.table_schema AND t.table_name = c.table_name AND t.table_type = 'BASE TABLE'
     WHERE c.table_schema = 'public' AND c.data_type IN ('text', 'character varying', 'json', 'jsonb') AND c.table_name <> '_prisma_migrations'`,
  );
  const byTable = new Map<string, typeof columns>();
  for (const column of columns) byTable.set(column.table_name, [...(byTable.get(column.table_name) ?? []), column]);

  // Table and column names come from the database's own catalogue; the values are bound parameters
  const id = (name: string) => Prisma.raw(`"${name.replace(/"/g, '""')}"`);
  const like = needles.map((n) => `%${n.replace(/[\\%_]/g, '\\$&')}%`);
  const holds = (column: string) => Prisma.join(like.map((pattern) => Prisma.sql`${id(column)}::text ILIKE ${pattern}`), ' OR ');
  for (const [table, cols] of byTable) {
    // One probe per table: most tables never held this person's details
    const [probe] = await tx.$queryRaw(
      Prisma.sql`SELECT EXISTS (SELECT 1 FROM ${id(table)} WHERE ${Prisma.join(cols.map((c) => holds(c.column_name)), ' OR ')}) AS found`,
    );
    if (!probe.found) continue;
    for (const { column_name: column, data_type: type } of cols) {
      let expression = Prisma.sql`${id(column)}::text`;
      for (const [pattern, replacement] of rules) expression = Prisma.sql`regexp_replace(${expression}, ${pattern}, ${replacement}, 'gi')`;
      const cast = Prisma.raw(type === 'jsonb' ? '::jsonb' : type === 'json' ? '::json' : '');
      await tx.$executeRaw(Prisma.sql`UPDATE ${id(table)} SET ${id(column)} = (${expression})${cast} WHERE ${holds(column)}`);
    }
  }
}

async function anonymise(tx: any, subject: Subject, bookingIds: string[]): Promise<void> {
  const { userId, customerId, workerProfileId } = subject;
  const who = [userId, customerId, workerProfileId].filter(Boolean) as string[];
  const workerIds = [userId, workerProfileId].filter(Boolean) as string[];
  const customerIds = [userId, customerId].filter(Boolean) as string[];
  const by = (field: string, ids: string[]) => ({ [field]: { in: ids } });

  // Sign-ins, devices, payment destinations, documents and photos: deleted outright
  await tx.refreshToken.deleteMany({ where: { userId } });
  await tx.deviceFcmToken.deleteMany({ where: { userId } });
  await tx.idempotencyRecord.deleteMany({ where: { userId } });
  await tx.otpVerification.deleteMany({ where: { phone: subject.phone } });
  // Rate-limit keys hold the number and are unique, so blanking them would collide with another deleted account
  await tx.rateLimitRecord.deleteMany({ where: { key: { contains: subject.phone.replace(/^\+91/, '') } } });
  await tx.workerJobProof.deleteMany({ where: { bookingId: { in: bookingIds } } });
  // Computer sign-in requests this person approved: browser, approximate place and time
  await tx.webLoginPairing.deleteMany({ where: { approvedByUserId: userId } });
  await tx.customerPaymentMethod.deleteMany({ where: by('customerId', customerIds) });
  // Bookings asked for from a browser and never confirmed hold the address: they go with the account
  await tx.webBookingHold.deleteMany({ where: { userId } });
  if (workerProfileId) {
    for (const model of ['workerDevice', 'workerPaymentMethod', 'workerKycDocument', 'workerCertificate', 'workerJobProof']) {
      await tx[model].deleteMany({ where: by('workerId', workerIds) });
    }
  }

  // Free text and locations: blanked, the row stays for history
  const blank: [string, object, object][] = [
    ['address', by('customerId', customerIds), { houseFlat: DELETED_TEXT, streetArea: DELETED_TEXT, landmark: null, latitude: null, longitude: null }],
    ['booking', { id: { in: bookingIds } }, { cancellationReason: null }],
    ['workerRating', by('customerId', customerIds), { reviewText: null, tags: Prisma.DbNull, photoUrls: Prisma.DbNull }],
    ['bookingChatMessage', { OR: [{ senderId: userId }, { bookingId: { in: bookingIds } }] }, { messageText: DELETED_TEXT, attachmentUrl: null }],
    // A customer's complaint on a professional is the customer's text: it goes only when the customer does
    ['workerSupportTicket', { OR: [
      { AND: [by('workerId', workerIds), { messages: { none: { senderRole: 'CUSTOMER' } } }] },
      { messages: { some: { senderId: userId, senderRole: 'CUSTOMER' } } },
    ] }, { subject: DELETED_TEXT, description: DELETED_TEXT }],
    ['workerSupportMessage', { senderId: userId }, { messageText: DELETED_TEXT }],
    ['customerSupportTicket', by('customerId', customerIds), { subject: DELETED_TEXT, description: DELETED_TEXT, agentNotes: null }],
    ['supportDispute', by('customerId', customerIds), { reason: DELETED_TEXT, resolutionNotes: null }],
    ['customerSosIncident', { OR: [by('customerId', customerIds), { customerId: 'WORKER', workerId: { in: workerIds } }] }, { latitude: null, longitude: null, timelineNotes: null }],
    ['customerSosIncident', { OR: [by('customerId', customerIds), { customerId: 'WORKER', workerId: { in: workerIds } }] }, { customerName: DELETED_TEXT }],
    ['warrantyClaim', by('customerId', customerIds), { description: DELETED_TEXT, evidenceUrls: null, resolutionNotes: null }],
    ['bookingTimeline', { bookingId: { in: bookingIds } }, { notes: null }],
    ['bookingInternalNote', { bookingId: { in: bookingIds } }, { note: DELETED_TEXT }],
    ['customerInternalNote', by('customerId', customerIds), { note: DELETED_TEXT }],
    ['workerAttendance', by('workerId', workerIds), { notes: null }],
    ['workerBlockedDate', by('workerId', workerIds), { reason: null }],
    ['invoiceTaxDocument', by('customerId', customerIds), { documentUrl: null }],
    ['payoutBatchItem', by('workerId', workerIds), { workerName: 'Deleted Professional', bankAccount: null, bankAccountEnc: null, bankLast4: null, ifscCode: null }],
    ['workerDeletionRequest', { workerId: userId }, { reason: null }],
    // Admin pay adjustments copied the professional's name when they were written
    ['workerAdjustment', by('workerId', workerIds), { workerName: DELETED_PROFESSIONAL }],
    ['auditLog', { OR: [{ actorId: userId }, { entityId: { in: [...who, ...bookingIds] } }] }, { oldState: Prisma.DbNull, newState: Prisma.DbNull, ipAddress: null }],
  ];
  for (const [model, where, data] of blank) await tx[model].updateMany({ where, data });

  // The audit rows written for those adjustments hold the same name
  const adjustmentIds: string[] = (await tx.workerAdjustment.findMany({ where: by('workerId', workerIds), select: { id: true } })).map((a: any) => a.id);
  if (adjustmentIds.length) {
    await tx.auditLog.updateMany({ where: { entityId: { in: adjustmentIds } }, data: { oldState: Prisma.DbNull, newState: Prisma.DbNull } });
  }
  // The sign-up consent record keeps the time, but not the person's IP address or number
  const localNumber = subject.phone.replace(/^\+91/, '');
  await tx.$executeRaw`UPDATE audit_logs SET new_state = new_state - 'ipAddress' - 'phone', ip_address = NULL
    WHERE action = 'TERMS_CONSENT' AND (actor_id = ${userId}::uuid OR new_state->>'phone' IN (${subject.phone}, ${localNumber}, ${'+91' + localNumber}))`;

  // Where a customer wrote about this professional, their text stays but the professional's name goes
  if (workerProfileId) {
    const name: string = (await tx.workerProfile.findUnique({ where: { id: workerProfileId }, select: { fullName: true } }))?.fullName ?? '';
    for (const [model, field] of [['workerRating', 'reviewText'], ['supportDispute', 'reason'], ['warrantyClaim', 'description']]) {
      const rows = name.length < 3 ? [] : await tx[model].findMany({ where: { AND: [by('workerId', workerIds), { [field]: { contains: name, mode: 'insensitive' } }] }, select: { id: true, [field]: true } });
      for (const row of rows) {
        const cleaned = String(row[field]).replace(new RegExp(name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'gi'), DELETED_TEXT);
        await tx[model].update({ where: { id: row.id }, data: { [field]: cleaned } });
      }
    }
  }

  if (customerId) {
    await tx.customerProfile.update({ where: { id: customerId }, data: { fullName: 'Deleted Customer', defaultAddressId: null, blockReason: null } });
  }
  if (workerProfileId) {
    await tx.workerProfile.update({
      where: { id: workerProfileId },
      data: {
        fullName: 'Deleted Professional', avatarUrl: null, address: null, serviceDescription: null, statusReason: null, payoutHoldReason: null, isOnline: false, accountStatus: 'DEACTIVATED',
        // Personal and profile details. Kept on the row: ids, status, rating, job count, tier, cash and payout
        // amounts, dispatch limits and selected services, which the accounts and dispute history refer to.
        dateOfBirth: null, gender: null, city: null, pincode: null, currentLat: null, currentLng: null,
        headline: null, bio: null, yearsExperience: null, languages: [], skillTags: [],
      },
    });
  }
  // 15 characters, unique, and not a phone number: the number is free for a new sign-up
  await tx.user.update({ where: { id: userId }, data: { phone: `x${userId.replace(/-/g, '').slice(0, 14)}`, email: null, isActive: false } });
}

export type ErasureResult = { ok: true } | { ok: false; blocker: Blocker };

export async function eraseAccount(prisma: PrismaClient, userId: string): Promise<ErasureResult> {
  const blocker = await deletionBlocker(prisma, userId);
  if (blocker) return { ok: false, blocker };
  const subject = (await findSubject(prisma, userId))!;
  const bookings = await prisma.booking.findMany({
    where: { OR: [
      ...(subject.customerId ? [{ customerId: subject.customerId }] : []),
      ...(subject.workerProfileId ? [{ workerId: subject.workerProfileId }] : []),
      { id: '00000000-0000-0000-0000-000000000000' },
    ] },
    select: { id: true, customerId: true },
  });
  // Chat, notes and history are removed for the customer's own bookings, and for the worker's own words
  const ownBookingIds = bookings.filter((b) => b.customerId === subject.customerId).map((b) => b.id);

  // Rows first, in one transaction; files only after it commits, so a failure leaves the account whole
  let late: Blocker | null = null;
  let filesRecord: { id: string; newState: unknown } | null = null;
  await prisma.$transaction(async (tx) => {
    // One deletion at a time: a second, simultaneous request waits here and then finds nothing to do
    const [row] = await tx.$queryRaw<{ is_active: boolean }[]>`SELECT is_active FROM users WHERE id = ${userId}::uuid FOR UPDATE`;
    if (!row?.is_active) {
      late = { code: 'ALREADY_DELETED', message: 'This account has already been deleted.' };
      return;
    }
    // Again, inside: a payout or booking may have been made a moment ago
    late = await deletionBlocker(tx, userId);
    if (late) return;
    // Listed before the rows that point at them are blanked
    const urls = await uploadedFiles(tx, subject, ownBookingIds);
    await anonymise(tx, subject, ownBookingIds);
    await sweepContactDetails(tx, subject);
    await tx.auditLog.create({
      data: { actorId: subject.userId, action: 'ACCOUNT_ERASED', entityType: 'User', entityId: subject.userId },
    });
    if (urls.length) {
      filesRecord = await tx.auditLog.create({ data: { action: FILES_PENDING, entityType: 'User', entityId: subject.userId, newState: { urls } } });
    }
  }, { maxWait: 15000, timeout: 120000 });
  if (late) return { ok: false, blocker: late };
  // The account is gone at this point: a storage fault must not be reported as a failed deletion
  if (filesRecord) await deleteRecordedFiles(prisma, filesRecord).catch(() => {});
  return { ok: true };
}
