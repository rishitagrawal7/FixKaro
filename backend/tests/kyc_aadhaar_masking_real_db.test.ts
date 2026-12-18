import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import fs from 'node:fs';
import path from 'node:path';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { isAadhaarNumber, publicKycDocument, storableDocumentNumber } from '../src/utils/kyc-number.js';

/** A full Aadhaar number must not be stored or returned: only the last four digits. */
describe('Aadhaar numbers are kept as last four digits only', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  const FULL = `4321${tag}`.padEnd(12, '8').slice(0, 12);
  const LAST4 = FULL.slice(-4);
  let app: FastifyInstance;
  let workId = '';
  let token = '';

  const submit = (payload: object, url = '/api/v1/worker/kyc/submit') =>
    app.inject({ method: 'POST', url, headers: { authorization: `Bearer ${token}` }, payload });
  const stored = async (type: string) =>
    (await prisma.workerKycDocument.findFirstOrThrow({ where: { workerId: workId, documentType: type as any }, orderBy: { createdAt: 'desc' } })).documentNumber;

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    workId = (await prisma.user.create({ data: { phone: `+9162${tag}1`.slice(0, 13), role: 'WORKER' } })).id;
    await prisma.workerProfile.create({ data: { userId: workId, fullName: `Kyc${tag}` } });
    token = signJwt({ userId: workId, role: 'WORKER' }, getEnv().JWT_SECRET, 3600);
  }, 60000);

  afterAll(async () => {
    await prisma.workerKycDocument.deleteMany({ where: { workerId: workId } });
    await prisma.workerProfile.deleteMany({ where: { userId: workId } });
    await prisma.user.deleteMany({ where: { id: workId } });
    await app.close();
    await prisma.$disconnect();
  });

  it('helper: masks Aadhaar in any spelling, leaves other documents alone', () => {
    expect(storableDocumentNumber('AADHAAR', '1234 5678 9012')).toBe('XXXXXXXX9012');
    expect(storableDocumentNumber('aadhaar', '1234-5678-9012')).toBe('XXXXXXXX9012');
    expect(storableDocumentNumber('ADDRESS_PROOF', '123456789012')).toBe('XXXXXXXX9012');
    expect(storableDocumentNumber('AADHAAR', 'XXXXXXXX9012')).toBe('XXXXXXXX9012');
    expect(storableDocumentNumber('VOTER_ID', '1234.5678.9012')).toBe('XXXXXXXX9012');
    expect(storableDocumentNumber('ADDRESS_PROOF', 'Aadhaar 1234/5678/9012')).toBe('XXXXXXXX9012');
    expect(storableDocumentNumber('PAN', 'ABCDE1234F')).toBe('ABCDE1234F');
    expect(storableDocumentNumber('DRIVING_LICENSE', 'MP07 20110012345')).toBe('MP07 20110012345');
    expect(isAadhaarNumber('VOTER_ID', 'ABC1234567')).toBe(false);
    expect(publicKycDocument({ documentType: 'AADHAAR', documentNumber: '123456789012', id: 'x' })).toEqual({ documentType: 'AADHAAR', documentNumber: 'XXXXXXXX9012', id: 'x' });
  });

  it('stores and returns only the last four digits, on both submit routes', async () => {
    const first = await submit({ documentType: 'AADHAAR', documentNumber: FULL, documentUrl: null });
    expect(first.statusCode, first.body).toBe(200);
    expect(first.body).not.toContain(FULL);
    expect(first.json().data.documentNumber).toBe(`XXXXXXXX${LAST4}`);
    expect(await stored('AADHAAR')).toBe(`XXXXXXXX${LAST4}`);

    const second = await submit({ documentType: 'ADDRESS_PROOF', documentNumber: FULL.split('').reverse().join('') }, '/api/v1/worker/kyc/documents');
    expect([200, 201], second.body).toContain(second.statusCode);
    expect(second.body).not.toContain(FULL.split('').reverse().join(''));
    expect(await stored('ADDRESS_PROOF')).toMatch(/^XXXXXXXX\d{4}$/);

    const status = await app.inject({ method: 'GET', url: '/api/v1/worker/kyc/status', headers: { authorization: `Bearer ${token}` } });
    expect(status.body).not.toContain(FULL);
  });

  it('keeps a PAN as given', async () => {
    const response = await submit({ documentType: 'PAN', documentNumber: 'ABCDE1234F' });
    expect(response.statusCode, response.body).toBe(200);
    expect(await stored('PAN')).toBe('ABCDE1234F');
  });

  it('the migration masks old full numbers, leaves others, and is safe to run twice', async () => {
    const aadhaar = await prisma.workerKycDocument.create({ data: { workerId: workId, documentType: 'PASSPORT', documentNumber: 'P1234567' } });
    const oldFull = await prisma.workerKycDocument.create({ data: { workerId: workId, documentType: 'AADHAAR', documentNumber: `${FULL.slice(0, 4)}-${FULL.slice(4, 8)}-${FULL.slice(8)}` } });
    const oldLoose = await prisma.workerKycDocument.create({ data: { workerId: workId, documentType: 'VOTER_ID', documentNumber: `${FULL.slice(0, 4)}.${FULL.slice(4, 8)}.${FULL.slice(8)}` } });
    const dir = path.resolve(__dirname, '../prisma/migrations');
    const name = fs.readdirSync(dir).find((d) => d.endsWith('_mask_aadhaar_numbers'))!;
    const sql = fs.readFileSync(path.join(dir, name, 'migration.sql'), 'utf8');
    for (let i = 0; i < 2; i++) await prisma.$executeRawUnsafe(sql);
    const after = async (id: string) => (await prisma.workerKycDocument.findUniqueOrThrow({ where: { id } })).documentNumber;
    expect(await after(oldFull.id)).toBe(`XXXXXXXX${LAST4}`);
    expect(await after(oldLoose.id)).toBe(`XXXXXXXX${LAST4}`);
    expect(await after(aadhaar.id)).toBe('P1234567');
    expect(await stored('PAN')).toBe('ABCDE1234F');
    // Nothing in the table still holds a 12-digit number
    expect(await prisma.$queryRaw`SELECT 1 FROM worker_kyc_documents WHERE regexp_replace(document_number, '[^0-9]', '', 'g') ~ '^[0-9]{12}$'`).toEqual([]);
  });
});
