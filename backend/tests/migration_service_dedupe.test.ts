import { execSync } from 'node:child_process';
import { cpSync, mkdirSync, mkdtempSync, readdirSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { randomUUID } from 'node:crypto';
import { afterAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';

/**
 * Migration 20261125000000_service_category_title_unique merges duplicate services (same category and
 * title). Every reference to a removed duplicate must move to the kept service: the four foreign keys
 * (booking_items, service_price_histories, area_service_prices, service_addons) and the columns that hold
 * service ids without one (customer_favorites, commission_rules, coupons, worker_certificates,
 * worker_profiles.selected_services, amc_service_plans.eligible_services).
 * Runs the real `prisma migrate deploy` on throwaway databases next to the test database.
 */
const TARGET = '20261125000000_service_category_title_unique';
const BACKEND = join(__dirname, '..');

describe('Service de-duplication migration', () => {
  const url = process.env.DATABASE_URL ?? 'postgresql://localhost/fixkaro_test_b';
  assertAllowedTestDatabase(url);
  const base = new URL(url);
  const run = `${Date.now()}`.slice(-9);
  const created: string[] = [];
  const workDir = mkdtempSync(join(tmpdir(), 'fixkaro-mig-'));

  const urlFor = (db: string) => {
    const u = new URL(base);
    u.pathname = `/${db}`;
    u.search = '?schema=public';
    return u.toString();
  };
  const admin = () => {
    const u = new URL(base);
    u.pathname = '/postgres';
    u.search = '';
    return new PrismaClient({ datasources: { db: { url: u.toString() } } });
  };
  /** A migrations folder holding every migration up to (and, if asked, including) the target. */
  const migrationsUpTo = (includeTarget: boolean) => {
    const dir = join(workDir, includeTarget ? 'with' : 'before');
    mkdirSync(join(dir, 'migrations'), { recursive: true });
    cpSync(join(BACKEND, 'prisma', 'schema.prisma'), join(dir, 'schema.prisma'));
    cpSync(join(BACKEND, 'prisma', 'migrations', 'migration_lock.toml'), join(dir, 'migrations', 'migration_lock.toml'));
    for (const name of readdirSync(join(BACKEND, 'prisma', 'migrations'))) {
      if (!/^\d{14}_/.test(name)) continue;
      if (name < TARGET || (includeTarget && name === TARGET)) {
        cpSync(join(BACKEND, 'prisma', 'migrations', name), join(dir, 'migrations', name), { recursive: true });
      }
    }
    return join(dir, 'schema.prisma');
  };
  const deploy = (db: string, schema: string) =>
    execSync(`npx prisma migrate deploy --schema "${schema}"`, { cwd: BACKEND, env: { ...process.env, DATABASE_URL: urlFor(db) }, stdio: 'pipe' });
  const newDatabase = async (suffix: string) => {
    const name = `${new URL(url).pathname.slice(1)}_${suffix}_${run}`.toLowerCase();
    const a = admin();
    await a.$executeRawUnsafe(`CREATE DATABASE "${name}"`);
    await a.$disconnect();
    created.push(name);
    return name;
  };
  const uniqueIndexExists = async (db: PrismaClient) =>
    ((await db.$queryRawUnsafe(`SELECT 1 FROM pg_indexes WHERE indexname = 'services_category_id_title_key'`)) as unknown[]).length === 1;

  afterAll(async () => {
    const a = admin();
    for (const name of created) await a.$executeRawUnsafe(`DROP DATABASE IF EXISTS "${name}" WITH (FORCE)`);
    await a.$disconnect();
    rmSync(workDir, { recursive: true, force: true });
  }, 120000);

  it('applies on an empty database and leaves no duplicate services', async () => {
    const name = await newDatabase('migfresh');
    deploy(name, migrationsUpTo(true));
    const db = new PrismaClient({ datasources: { db: { url: urlFor(name) } } });
    try {
      expect(await uniqueIndexExists(db)).toBe(true);
      const dups = (await db.$queryRawUnsafe(`SELECT category_id, title FROM services GROUP BY 1, 2 HAVING COUNT(*) > 1`)) as unknown[];
      expect(dups).toHaveLength(0);
    } finally {
      await db.$disconnect();
    }
  }, 240000);

  it('moves every reference from the removed duplicates to the kept service, keeping the data', async () => {
    const name = await newDatabase('migdata');
    deploy(name, migrationsUpTo(false));
    const db = new PrismaClient({ datasources: { db: { url: urlFor(name) } } });
    const id = () => randomUUID();
    const [user, customer, address, category, keep, dupA, dupB, other, booking, worker, workerUser, user2, customer2] =
      Array.from({ length: 13 }, id);
    const q = (sql: string, ...params: unknown[]) => db.$executeRawUnsafe(sql, ...params);
    try {
      await q(`INSERT INTO users (id, phone, updated_at) VALUES ($1::uuid, '+910000000001', now()), ($2::uuid, '+910000000002', now()), ($3::uuid, '+910000000003', now())`, user, workerUser, user2);
      await q(`INSERT INTO customer_profiles (id, user_id, full_name, referral_code, updated_at) VALUES ($1::uuid, $2::uuid, 'Migration Customer', 'MIGTEST1', now()), ($3::uuid, $4::uuid, 'Second Customer', 'MIGTEST2', now())`, customer, user, customer2, user2);
      await q(`INSERT INTO addresses (id, customer_id, house_flat, street_area, pincode, city, updated_at) VALUES ($1::uuid, $2::uuid, '1', 'Lashkar', '474001', 'Gwalior', now())`, address, customer);
      await q(`INSERT INTO service_categories (id, name, slug, updated_at) VALUES ($1::uuid, 'Migration Plumbing', 'migration-plumbing', now())`, category);
      // The kept service is the oldest of the three with the same category and title
      await q(`INSERT INTO services (id, category_id, title, base_price_paise, created_at, updated_at) VALUES
        ($1::uuid, $5::uuid, 'Tap Repair', 30000, now() - interval '3 days', now()),
        ($2::uuid, $5::uuid, 'Tap Repair', 31000, now() - interval '2 days', now()),
        ($3::uuid, $5::uuid, 'Tap Repair', 32000, now() - interval '1 day', now()),
        ($4::uuid, $5::uuid, 'Pipe Fitting', 40000, now(), now())`, keep, dupA, dupB, other, category);
      await q(`INSERT INTO bookings (id, booking_reference, customer_id, address_id, scheduled_start_time, scheduled_end_time, subtotal_paise, total_paise, updated_at)
        VALUES ($1::uuid, 'MIG-0001', $2::uuid, $3::uuid, now(), now(), 63000, 63000, now())`, booking, customer, address);
      await q(`INSERT INTO booking_items (id, booking_id, service_id, unit_price_paise) VALUES ($1::uuid, $3::uuid, $4::uuid, 31000), ($2::uuid, $3::uuid, $5::uuid, 32000)`, id(), id(), booking, dupA, dupB);
      await q(`INSERT INTO service_price_histories (id, service_id, old_price_paise, new_price_paise, reason, changed_by) VALUES ($1::uuid, $2::uuid, 30000, 31000, 'raise', 'admin')`, id(), dupA);
      // Same pincode on the kept service and a duplicate: the kept row wins; a new pincode moves across
      await q(`INSERT INTO area_service_prices (id, service_id, pincode, updated_at) VALUES ($1::uuid, $4::uuid, '474001', now()), ($2::uuid, $5::uuid, '474001', now()), ($3::uuid, $6::uuid, '474009', now())`, id(), id(), id(), keep, dupA, dupB);
      await q(`INSERT INTO service_addons (id, service_id, name, price_paise, updated_at) VALUES ($1::uuid, $2::uuid, 'Washer', 2000, now())`, id(), dupB);
      // One customer saved two copies (becomes one), another saved one copy (moves); favorites key on the user
      await q(`INSERT INTO customer_favorites (id, customer_id, service_id) VALUES ($1::uuid, $4::uuid, $5::uuid), ($2::uuid, $4::uuid, $6::uuid), ($3::uuid, $7::uuid, $6::uuid)`, id(), id(), id(), user, keep, dupA, user2);
      await q(`INSERT INTO commission_rules (id, scope, service_id, rate_percent, updated_at) VALUES ($1::uuid, 'SERVICE', $2::uuid, 15, now())`, id(), dupA);
      await q(`INSERT INTO coupons (code, title, description, type, value_paise, service_ids) VALUES ('MIGTAP', 'Tap offer', 'Tap offer', 'FLAT', 5000, ARRAY[$1, $2, $3]::text[])`, dupA, other, dupB);
      await q(`INSERT INTO worker_profiles (id, user_id, full_name, selected_services, updated_at) VALUES ($1::uuid, $2::uuid, 'Migration Worker', ARRAY[$3, $4]::text[], now())`, worker, workerUser, dupB, category);
      await q(`INSERT INTO worker_certificates (id, worker_id, certificate_type, issuing_authority, issue_date, service_id, updated_at) VALUES ($1::uuid, $2::uuid, 'Plumbing', 'ITI Gwalior', now(), $3, now())`, id(), workerUser, dupA);
      await q(`INSERT INTO amc_service_plans (id, name, description, price_paise, eligible_services, updated_at) VALUES ($1::uuid, 'Yearly care', 'Yearly care', 99900, ARRAY[$2, 'plumbing']::text[], now())`, id(), dupB);

      deploy(name, migrationsUpTo(true));

      const one = async (sql: string, ...p: unknown[]) => ((await db.$queryRawUnsafe(sql, ...p)) as any[]);
      expect(await uniqueIndexExists(db)).toBe(true);
      expect((await one(`SELECT id FROM services WHERE category_id = $1::uuid ORDER BY title`, category)).map((r) => r.id)).toEqual([other, keep]);
      // Bookings keep both lines, now on the kept service
      expect((await one(`SELECT service_id FROM booking_items WHERE booking_id = $1::uuid`, booking)).map((r) => r.service_id)).toEqual([keep, keep]);
      expect((await one(`SELECT service_id FROM service_price_histories`)).map((r) => r.service_id)).toEqual([keep]);
      expect((await one(`SELECT pincode FROM area_service_prices WHERE service_id = $1::uuid ORDER BY pincode`, keep)).map((r) => r.pincode)).toEqual(['474001', '474009']);
      expect((await one(`SELECT service_id FROM service_addons`)).map((r) => r.service_id)).toEqual([keep]);
      expect((await one(`SELECT customer_id, service_id FROM customer_favorites ORDER BY customer_id`)).map((r) => r.service_id)).toEqual([keep, keep]);
      expect((await one(`SELECT service_id FROM commission_rules`)).map((r) => r.service_id)).toEqual([keep]);
      expect([...(await one(`SELECT service_ids FROM coupons WHERE code = 'MIGTAP'`))[0].service_ids].sort()).toEqual([keep, other].sort());
      expect([...(await one(`SELECT selected_services FROM worker_profiles WHERE id = $1::uuid`, worker))[0].selected_services].sort()).toEqual([category, keep].sort());
      expect((await one(`SELECT service_id FROM worker_certificates`)).map((r) => r.service_id)).toEqual([keep]);
      expect([...(await one(`SELECT eligible_services FROM amc_service_plans`))[0].eligible_services].sort()).toEqual([keep, 'plumbing'].sort());

      // Nothing anywhere still points at a removed duplicate
      const removed = [dupA, dupB];
      const dangling = await one(`
        SELECT 'booking_items' t FROM booking_items WHERE service_id = ANY($1::uuid[])
        UNION ALL SELECT 'service_price_histories' FROM service_price_histories WHERE service_id = ANY($1::uuid[])
        UNION ALL SELECT 'area_service_prices' FROM area_service_prices WHERE service_id = ANY($1::uuid[])
        UNION ALL SELECT 'service_addons' FROM service_addons WHERE service_id = ANY($1::uuid[])
        UNION ALL SELECT 'customer_favorites' FROM customer_favorites WHERE service_id = ANY($1::uuid[])
        UNION ALL SELECT 'commission_rules' FROM commission_rules WHERE service_id = ANY($1::uuid[])
        UNION ALL SELECT 'worker_certificates' FROM worker_certificates WHERE service_id = ANY($2::text[])
        UNION ALL SELECT 'coupons' FROM coupons WHERE service_ids && $2::text[]
        UNION ALL SELECT 'worker_profiles' FROM worker_profiles WHERE selected_services && $2::text[]
        UNION ALL SELECT 'amc_service_plans' FROM amc_service_plans WHERE eligible_services && $2::text[]`, removed, removed);
      expect(dangling).toEqual([]);
    } finally {
      await db.$disconnect();
    }
  }, 300000);
});
