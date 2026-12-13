// Rehearses the production upgrade on a throwaway copy, on a LOCAL database server only.
//   npx tsx scripts/rehearse_migration.ts
// 1. builds a database at the OLD schema (migrations already released) with 2,000 bookings,
// 2. dumps it and restores the dump into a copy (what you would do from production),
// 3. applies the pending migrations and the bank encryption backfill to the copy,
// 4. checks row counts and values, boots the app against the copy, and rehearses the rollback.
// Both databases are dropped at the end. Nothing else is touched.
import { execSync, spawn, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import dotenv from 'dotenv';
import { PrismaClient } from '@prisma/client';
import { performBackup, parseDatabaseUrl } from './backup-db.js';
import { performRestore } from './restore-db.js';
import { backfillBankAccounts, revertBankAccounts } from './encrypt_bank_accounts.js';

dotenv.config();

const SOURCE = 'fixkaro_rehearsal_src';
const COPY = 'fixkaro_rehearsal_copy';
/** Migrations added since the last release; everything else is already in production. */
const PENDING = ['20261214090000_encrypt_bank_and_persist_reviews'];
const BOOKINGS = 2000;
const here = path.dirname(fileURLToPath(import.meta.url));
const backend = path.resolve(here, '..');
const port = 3997;

const base = process.env.DATABASE_URL ?? '';
const urlFor = (name: string) => {
  const url = new URL(base);
  url.pathname = `/${name}`;
  return url.toString();
};
const pass = (text: string) => console.log(`PASS  ${text}`);
const check = (ok: boolean, text: string) => {
  if (!ok) throw new Error(text);
  pass(text);
};

const SEED = [
  `INSERT INTO users (id, phone, role, updated_at) SELECT gen_random_uuid(), '+9170' || lpad(n::text, 8, '0'), 'CUSTOMER', now() FROM generate_series(1, 400) n`,
  `INSERT INTO users (id, phone, role, updated_at) SELECT gen_random_uuid(), '+9171' || lpad(n::text, 8, '0'), 'WORKER', now() FROM generate_series(1, 40) n`,
  `INSERT INTO customer_profiles (id, user_id, full_name, referral_code, updated_at) SELECT gen_random_uuid(), id, 'Customer ' || right(phone, 4), 'RH' || right(phone, 6), now() FROM users WHERE role = 'CUSTOMER'`,
  `INSERT INTO worker_profiles (id, user_id, full_name, updated_at) SELECT gen_random_uuid(), id, 'Worker ' || right(phone, 4), now() FROM users WHERE role = 'WORKER'`,
  `INSERT INTO addresses (id, customer_id, house_flat, street_area, city, pincode, updated_at) SELECT gen_random_uuid(), id, '12', 'Lashkar', 'Gwalior', '474001', now() FROM customer_profiles`,
  `INSERT INTO service_categories (id, name, slug, updated_at) VALUES (gen_random_uuid(), 'Rehearsal', 'rehearsal', now())`,
  `INSERT INTO services (id, category_id, title, base_price_paise, updated_at) SELECT gen_random_uuid(), (SELECT id FROM service_categories WHERE slug = 'rehearsal'), 'Service ' || n, 20000 + n * 100, now() FROM generate_series(1, 8) n`,
  `INSERT INTO bookings (id, booking_reference, customer_id, address_id, worker_id, status, scheduled_start_time, scheduled_end_time, subtotal_paise, total_paise, updated_at)
   SELECT gen_random_uuid(), 'RH-' || n, c.id, a.id, w.id,
          (ARRAY['COMPLETED','COMPLETED','COMPLETED','CANCELLED','ASSIGNED'])[1 + n % 5]::"BookingStatus",
          now() - (n || ' minutes')::interval, now() - (n || ' minutes')::interval + interval '1 hour', 59900, 59900, now()
   FROM generate_series(1, ${BOOKINGS}) n
   JOIN (SELECT id, row_number() OVER (ORDER BY id) AS r FROM customer_profiles) c ON c.r = 1 + n % 400
   JOIN addresses a ON a.customer_id = c.id
   JOIN (SELECT id, row_number() OVER (ORDER BY id) AS r FROM worker_profiles) w ON w.r = 1 + n % 40`,
  `INSERT INTO booking_items (id, booking_id, service_id, unit_price_paise) SELECT gen_random_uuid(), b.id, (SELECT id FROM services LIMIT 1), b.total_paise FROM bookings b`,
  `INSERT INTO payments (id, booking_id, gateway_order_id, amount_paise, status, updated_at) SELECT gen_random_uuid(), id, 'order_' || booking_reference, total_paise, 'CAPTURED', now() FROM bookings WHERE status = 'COMPLETED' AND right(booking_reference, 1) IN ('0','2','4')`,
  `INSERT INTO cash_collections (id, booking_id, worker_id, amount_paise, status) SELECT gen_random_uuid(), id::text, worker_id, total_paise, 'CONFIRMED' FROM bookings WHERE status = 'COMPLETED' AND right(booking_reference, 1) NOT IN ('0','2','4')`,
  `INSERT INTO worker_ratings (id, booking_id, worker_id, customer_id, score, updated_at) SELECT gen_random_uuid(), b.id::text, w.user_id, c.user_id, 5, now() FROM bookings b JOIN worker_profiles w ON w.id = b.worker_id JOIN customer_profiles c ON c.id = b.customer_id WHERE b.status = 'COMPLETED' AND right(b.booking_reference, 1) = '1'`,
  `INSERT INTO worker_payment_methods (id, worker_id, type, details, masked_details, ifsc, updated_at) SELECT gen_random_uuid()::text, user_id::text, 'BANK_ACCOUNT', '5010' || lpad((row_number() OVER ())::text, 10, '0'), 'x', 'HDFC0001234', now() FROM worker_profiles LIMIT 30`,
  `INSERT INTO worker_payment_methods (id, worker_id, type, details, masked_details, updated_at) SELECT gen_random_uuid()::text, user_id::text, 'UPI', 'w' || right(full_name, 4) || '@upi', 'x', now() FROM worker_profiles ORDER BY id DESC LIMIT 10`,
  `INSERT INTO worker_payouts (id, worker_id, amount_paise, status, updated_at) SELECT gen_random_uuid()::text, worker_id, 50000, 'PAID', now() FROM worker_payment_methods`,
  `INSERT INTO payout_batches (id, batch_number, total_amount_paise, worker_count, updated_at) VALUES (gen_random_uuid(), 'PB-REHEARSAL', 1500000, 30, now())`,
  `INSERT INTO payout_batch_items (id, batch_id, worker_id, worker_name, amount_paise, bank_account, ifsc_code, status) SELECT gen_random_uuid(), (SELECT id FROM payout_batches), w.id, w.full_name, 50000, m.details, 'HDFC0001234', 'PAID' FROM worker_payment_methods m JOIN worker_profiles w ON w.user_id::text = m.worker_id WHERE m.type = 'BANK_ACCOUNT'`,
];

async function rowCounts(prisma: PrismaClient): Promise<Map<string, number>> {
  const tables = await prisma.$queryRawUnsafe<{ tablename: string }[]>("SELECT tablename FROM pg_tables WHERE schemaname = 'public' AND tablename <> '_prisma_migrations' ORDER BY 1");
  const counts = new Map<string, number>();
  for (const { tablename } of tables) {
    const [row] = await prisma.$queryRawUnsafe<{ n: bigint }[]>(`SELECT count(*) AS n FROM "${tablename}"`);
    counts.set(tablename, Number(row.n));
  }
  return counts;
}

/** A fingerprint of every bank value, to prove the backfill and its rollback lose nothing. */
async function bankFingerprint(prisma: PrismaClient): Promise<string> {
  const [row] = await prisma.$queryRawUnsafe<{ f: string }[]>(
    `SELECT md5(coalesce((SELECT string_agg(id || ':' || details, ',' ORDER BY id) FROM worker_payment_methods), '') || '|' ||
                coalesce((SELECT string_agg(id::text || ':' || bank_account, ',' ORDER BY id) FROM payout_batch_items), '')) AS f`,
  );
  return row.f;
}
const plainAccounts = async (prisma: PrismaClient) => {
  const [row] = await prisma.$queryRawUnsafe<{ n: bigint }[]>(
    `SELECT (SELECT count(*) FROM worker_payment_methods WHERE type = 'BANK_ACCOUNT' AND details ~ '^[0-9]+$') +
            (SELECT count(*) FROM payout_batch_items WHERE bank_account ~ '^[0-9]+$') AS n`,
  );
  return Number(row.n);
};

function migrate(database: string, migrationsFrom: string): void {
  execSync(`npx prisma migrate deploy --schema "${migrationsFrom}"`, { cwd: backend, env: { ...process.env, DATABASE_URL: urlFor(database) }, stdio: 'pipe' });
}

async function main(): Promise<void> {
  if (!base) throw new Error('DATABASE_URL is not set (backend/.env)');
  const server = parseDatabaseUrl(base);
  if (!['localhost', '127.0.0.1', '::1', '[::1]'].includes(server.host)) throw new Error('Local database servers only');
  if ([SOURCE, COPY].includes(server.database)) throw new Error('DATABASE_URL points at a rehearsal database');

  const work = fs.mkdtempSync(path.join(os.tmpdir(), 'fixkaro-rehearsal-'));
  const admin = new PrismaClient();
  const drop = async () => {
    for (const name of [SOURCE, COPY]) await admin.$executeRawUnsafe(`DROP DATABASE IF EXISTS ${name} WITH (FORCE)`);
  };
  try {
    await drop();
    await admin.$executeRawUnsafe(`CREATE DATABASE ${SOURCE}`);
    await admin.$executeRawUnsafe(`CREATE DATABASE ${COPY}`);

    // 1. the schema production has now: every migration except the pending ones
    fs.cpSync(path.join(backend, 'prisma', 'migrations'), path.join(work, 'migrations'), { recursive: true });
    for (const name of PENDING) fs.rmSync(path.join(work, 'migrations', name), { recursive: true });
    fs.copyFileSync(path.join(backend, 'prisma', 'schema.prisma'), path.join(work, 'schema.prisma'));
    migrate(SOURCE, path.join(work, 'schema.prisma'));
    const source = new PrismaClient({ datasources: { db: { url: urlFor(SOURCE) } } });
    for (const sql of SEED) await source.$executeRawUnsafe(sql);
    const before = await rowCounts(source);
    const originalBank = await bankFingerprint(source);
    await source.$disconnect();
    check(before.get('bookings') === BOOKINGS, `seeded old schema: ${before.get('bookings')} bookings, ${before.get('payments')} payments, ${before.get('worker_payment_methods')} payout methods`);

    // 2. dump and restore, as from production
    const dump = performBackup({ databaseUrl: urlFor(SOURCE), backupDir: work });
    if (!dump.success || !dump.filePath) throw new Error(dump.error);
    const restored = performRestore({ backupFile: dump.filePath, targetDb: COPY, confirmTargetDb: COPY, databaseUrl: base });
    if (!restored.success) throw new Error(restored.error);
    pass(`dumped and restored into a copy (${Math.ceil((dump.fileSizeBytes ?? 0) / 1024)} KB)`);

    // 3. upgrade the copy
    let started = Date.now();
    migrate(COPY, path.join(backend, 'prisma', 'schema.prisma'));
    pass(`pending migrations applied in ${((Date.now() - started) / 1000).toFixed(1)} s`);
    const copy = new PrismaClient({ datasources: { db: { url: urlFor(COPY) } } });
    const after = await rowCounts(copy);
    const changed = [...before].filter(([t, n]) => after.get(t) !== n).map(([t, n]) => `${t} ${n}->${after.get(t)}`);
    check(changed.length === 0, `row counts unchanged by the migration (${before.size} tables)${changed.join(', ')}`);

    const dry = await backfillBankAccounts(copy, false);
    check((await bankFingerprint(copy)) === originalBank, `backfill dry run changed nothing: ${JSON.stringify(dry)}`);
    started = Date.now();
    await backfillBankAccounts(copy, true);
    pass(`backfill applied in ${((Date.now() - started) / 1000).toFixed(1)} s`);
    check((await plainAccounts(copy)) === 0, 'no plain bank account number is left');
    const again = await backfillBankAccounts(copy, true);
    check(Object.values(again).every((n) => n === 0), 'running the backfill again changes nothing');
    check((await rowCounts(copy)).get('bookings') === BOOKINGS, 'bookings still all there');

    // 4. the app boots on the upgraded copy
    const app = spawn('npx tsx src/server.ts', { cwd: backend, shell: true, stdio: 'ignore', env: { ...process.env, DATABASE_URL: urlFor(COPY), PORT: String(port), NODE_ENV: 'development' } });
    let status = 0;
    for (let i = 0; i < 60 && status !== 200; i++) {
      try { status = (await fetch(`http://127.0.0.1:${port}/ready`)).status; } catch { /* not up yet */ }
      if (status !== 200) await new Promise((r) => setTimeout(r, 1000));
    }
    if (process.platform === 'win32') spawnSync(`taskkill /pid ${app.pid} /T /F`, { shell: true });
    else app.kill();
    check(status === 200, `app boots on the upgraded copy (/ready ${status})`);

    // 5. rollback
    const reverted = await revertBankAccounts(copy);
    check((await bankFingerprint(copy)) === originalBank, `rollback restores every bank value exactly: ${JSON.stringify(reverted)}`);
    await copy.$disconnect();
    console.log('\nREHEARSAL PASSED');
  } finally {
    await drop().catch(() => {});
    await admin.$disconnect();
    fs.rmSync(work, { recursive: true, force: true });
  }
}

main().catch((err) => {
  console.error(`FAIL  ${String(err.stderr ?? err.message).replace(/postgres(ql)?:\/\/\S+/g, '<database url>').slice(-600)}`);
  process.exit(1);
});
