// Encrypts bank account numbers that are still stored in plain text, and re-encrypts values written with the
// previous key. Safe to run again: rows already in the current form are left alone.
//   npx tsx scripts/encrypt_bank_accounts.ts            (dry run: counts only, writes nothing)
//   npx tsx scripts/encrypt_bank_accounts.ts --apply
//   npx tsx scripts/encrypt_bank_accounts.ts --revert   (rollback only: puts plain account numbers back so
//                                                        the previous release can read them)
// Take a database backup first. On production, run it only after that backup and with approval.
import dotenv from 'dotenv';
import { PrismaClient } from '@prisma/client';
import { batchAccountFields, decryptField, encryptField, isEncrypted, isUpi, last4, needsRotation } from '../src/utils/data-encryption.js';

export interface BackfillResult {
  methodsToEncrypt: number;
  methodsToRotate: number;
  batchItemsToEncrypt: number;
  batchItemsToRotate: number;
}

export async function backfillBankAccounts(prisma: PrismaClient, apply: boolean): Promise<BackfillResult> {
  const result: BackfillResult = { methodsToEncrypt: 0, methodsToRotate: 0, batchItemsToEncrypt: 0, batchItemsToRotate: 0 };

  for (const method of await prisma.workerPaymentMethod.findMany({ where: { type: 'BANK_ACCOUNT' } })) {
    const plain = !isEncrypted(method.details);
    if (!plain && !needsRotation(method.details) && method.accountLast4) continue;
    if (plain) result.methodsToEncrypt++;
    else result.methodsToRotate++;
    if (!apply) continue;
    const account = decryptField(method.details);
    await prisma.workerPaymentMethod.update({
      where: { id: method.id },
      data: { details: encryptField(account), accountLast4: last4(account) },
    });
  }

  for (const item of await prisma.payoutBatchItem.findMany({ where: { bankAccount: { not: null } } })) {
    if (item.bankAccountEnc) {
      if (!needsRotation(item.bankAccountEnc)) continue;
      result.batchItemsToRotate++;
      if (apply) {
        await prisma.payoutBatchItem.update({ where: { id: item.id }, data: { bankAccountEnc: encryptField(decryptField(item.bankAccountEnc)) } });
      }
      continue;
    }
    // UPI ids stay as they are; an already masked value has nothing left to encrypt
    const account = item.bankAccount!;
    if (isUpi(account) || !/^\d{5,}$/.test(account)) continue;
    result.batchItemsToEncrypt++;
    if (apply) await prisma.payoutBatchItem.update({ where: { id: item.id }, data: batchAccountFields(account) });
  }
  return result;
}

/** Rollback: the previous release does not decrypt, so it needs the numbers back in plain text. */
export async function revertBankAccounts(prisma: PrismaClient): Promise<{ methods: number; batchItems: number }> {
  const result = { methods: 0, batchItems: 0 };
  for (const method of await prisma.workerPaymentMethod.findMany({ where: { type: 'BANK_ACCOUNT' } })) {
    if (!isEncrypted(method.details)) continue;
    await prisma.workerPaymentMethod.update({ where: { id: method.id }, data: { details: decryptField(method.details) } });
    result.methods++;
  }
  for (const item of await prisma.payoutBatchItem.findMany({ where: { bankAccountEnc: { not: null } } })) {
    await prisma.payoutBatchItem.update({ where: { id: item.id }, data: { bankAccount: decryptField(item.bankAccountEnc!), bankAccountEnc: null, bankLast4: null } });
    result.batchItems++;
  }
  return result;
}

async function main(): Promise<void> {
  dotenv.config();
  const apply = process.argv.includes('--apply');
  if (process.env.NODE_ENV === 'production' && !process.env.DATA_ENCRYPTION_KEY) {
    throw new Error('DATA_ENCRYPTION_KEY is required');
  }
  const prisma = new PrismaClient();
  try {
    if (process.argv.includes('--revert')) {
      console.log('Reverted to plain text:', JSON.stringify(await revertBankAccounts(prisma)));
      return;
    }
    const result = await backfillBankAccounts(prisma, apply);
    console.log(apply ? 'Applied:' : 'Dry run (nothing written):', JSON.stringify(result));
  } finally {
    await prisma.$disconnect();
  }
}

if (process.argv[1] && process.argv[1].endsWith('encrypt_bank_accounts.ts')) {
  main().catch((err) => {
    console.error('Backfill failed:', String(err.message).split('\n').pop());
    process.exit(1);
  });
}
