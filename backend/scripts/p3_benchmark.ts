import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

const dbUrl = process.env.DATABASE_URL || 'postgresql://postgres:freefire@321@localhost:5432/fixkaro_test_b?schema=public';
if (!dbUrl.includes('fixkaro_test_b')) {
  throw new Error(`REFUSED: DATABASE_URL must point to fixkaro_test_b, got: ${dbUrl}`);
}

async function main() {
  process.env.DATABASE_URL = dbUrl;
  const prisma = new PrismaClient({ datasources: { db: { url: dbUrl } } });
  await prisma.$connect();

  const tag = Date.now();
  const benchAdmin = await prisma.user.create({ data: { phone: `+9188001${String(tag).slice(-5)}`, role: 'ADMIN', isActive: true } });
  const baseCustUser = await prisma.user.create({ data: { phone: `+9188000${String(tag).slice(-5)}`, role: 'CUSTOMER', isActive: true } });
  const baseCust = await prisma.customerProfile.create({ data: { userId: baseCustUser.id, fullName: 'P3 Cust', referralCode: `P3C${String(tag).slice(-5)}` } });
  const baseAddr = await prisma.address.create({ data: { customerId: baseCust.id, label: 'HOME', houseFlat: '1', streetArea: 'P3', city: 'Indore', state: 'MP', pincode: '452001' } });

  console.log('Seeding 2,000 workers, 20,000 bookings, 5,000 tickets...');
  const workerUserRows = Array.from({ length: 2000 }, (_, i) => ({
    phone: `+9177${String(tag).slice(-3)}${String(i).padStart(5, '0')}`,
    role: 'WORKER' as const,
    isActive: true,
  }));
  await prisma.user.createMany({ data: workerUserRows });
  const createdWorkerUsers = await prisma.user.findMany({
    where: { phone: { startsWith: `+9177${String(tag).slice(-3)}` } },
    select: { id: true },
  });
  await prisma.workerProfile.createMany({
    data: createdWorkerUsers.map((u, i) => ({
      userId: u.id,
      fullName: `P3BENCH Worker ${i}`,
      isOnline: i % 3 === 0,
      verificationStatus: 'VERIFIED',
    })),
  });

  const now = new Date();
  const bookingRows = Array.from({ length: 20000 }, (_, i) => ({
    bookingReference: `P3B-${String(tag).slice(-4)}-${String(i).padStart(5, '0')}`,
    customerId: baseCust.id,
    addressId: baseAddr.id,
    scheduledStartTime: now,
    scheduledEndTime: now,
    subtotalPaise: BigInt(50000),
    totalPaise: BigInt(50000),
    status: i % 4 === 0 ? ('CONFIRMED' as const) : ('COMPLETED' as const),
  }));
  for (let i = 0; i < bookingRows.length; i += 5000) {
    await prisma.booking.createMany({ data: bookingRows.slice(i, i + 5000) });
  }

  const ticketRows = Array.from({ length: 5000 }, (_, i) => ({
    customerId: baseCustUser.id,
    category: 'GENERAL',
    subject: `P3BENCH Ticket ${i}`,
    description: 'Bench',
    status: i % 2 === 0 ? 'OPEN' : 'RESOLVED',
    slaDeadline: new Date(now.getTime() - 60000),
  }));
  await prisma.customerSupportTicket.createMany({ data: ticketRows });

  const app = await buildApp(prisma as any);
  const token = signJwt({ userId: benchAdmin.id, role: 'SUPER_ADMIN', name: 'Bench Admin', isSuperAdmin: true }, getEnv().JWT_SECRET, 3600);

  const endpoints = [
    '/api/v1/admin/dashboard',
    '/api/v1/admin/today',
    '/api/v1/admin/bookings?page=1&limit=20',
    '/api/v1/admin/bookings?search=P3B&page=1&limit=20',
    '/api/v1/admin/workers?page=1&limit=20',
    '/api/v1/admin/support-safety/tickets?page=1&limit=20',
    '/api/v1/admin/money-hub/overview',
    '/api/v1/admin/global-search?q=P3B',
  ];

  const results: Array<{ endpoint: string; p50Ms: number; p95Ms: number; status: number }> = [];
  for (const url of endpoints) {
    const times: number[] = [];
    let lastStatus = 0;
    for (let r = 0; r < 11; r++) {
      const t0 = performance.now();
      const res = await app.inject({ method: 'GET', url, headers: { authorization: `Bearer ${token}` } });
      const dt = performance.now() - t0;
      lastStatus = res.statusCode;
      if (r > 0) times.push(dt);
    }
    times.sort((a, b) => a - b);
    const p50 = Number(times[Math.floor(times.length * 0.5)].toFixed(1));
    const p95 = Number(times[Math.min(times.length - 1, Math.floor(times.length * 0.95))].toFixed(1));
    results.push({ endpoint: url, p50Ms: p50, p95Ms: p95, status: lastStatus });
  }
  console.table(results);

  console.log('Cleaning up P3BENCH rows...');
  await prisma.customerSupportTicket.deleteMany({ where: { customerId: baseCustUser.id } });
  await prisma.booking.deleteMany({ where: { customerId: baseCust.id } });
  await prisma.address.deleteMany({ where: { customerId: baseCust.id } });
  await prisma.customerProfile.delete({ where: { id: baseCust.id } });
  await prisma.workerProfile.deleteMany({ where: { userId: { in: createdWorkerUsers.map((u) => u.id) } } });
  await prisma.user.deleteMany({ where: { id: { in: [benchAdmin.id, baseCustUser.id, ...createdWorkerUsers.map((u) => u.id)] } } });

  await app.close();
  await prisma.$disconnect();
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
