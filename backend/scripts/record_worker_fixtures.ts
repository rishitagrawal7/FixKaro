import fs from 'node:fs';
import path from 'node:path';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';

async function main() {
  process.env.DEV_SKIP_OTP = 'true';
  const prisma = new PrismaClient();
  await prisma.$connect();

  const app = buildApp(prisma);
  await app.ready();

  const fixturesDir = path.resolve(process.cwd(), '..', 'test', 'fixtures');
  fs.mkdirSync(fixturesDir, { recursive: true });

  // 1. Login as demo worker (+919999000002)
  const loginRes = await app.inject({
    method: 'POST',
    url: '/api/v1/worker/auth/verify-otp',
    payload: { phone: '+919999000002', otp: '000000' },
  });
  const loginJson = JSON.parse(loginRes.payload);
  fs.writeFileSync(
    path.join(fixturesDir, 'worker_auth_verify_otp.json'),
    JSON.stringify({ statusCode: loginRes.statusCode, body: loginJson }, null, 2)
  );
  const token = loginJson?.data?.tokens?.accessToken;
  if (!token) {
    throw new Error(`Worker login failed: ${loginRes.statusCode} ${loginRes.payload}`);
  }

  // Find a real booking ID for job-scoped endpoints
  const sampleBooking = await prisma.booking.findFirst({ orderBy: { createdAt: 'desc' } });
  const jobId = sampleBooking?.id || '00000000-0000-4000-8000-000000000001';

  // Enumerate all GET /api/v1/worker/* routes from runtime Fastify route table
  const routes: Array<{ method: string; url: string }> = (app as any).registeredRoutes || [];
  const workerGets = routes.filter(
    (r) => r.method === 'GET' && r.url.startsWith('/api/v1/worker/')
  );

  const summary: Array<{ url: string; status: number; file: string }> = [];
  const server5xx: string[] = [];

  for (const r of workerGets) {
    // Replace :id / :jobId / :bookingId with real sampleBooking.id, :year with 2026, others with 'sample'
    const resolvedUrl = r.url
      .replace(/:(id|jobId|bookingId)\b/g, jobId)
      .replace(/:year\b/g, '2026')
      .replace(/:([a-zA-Z0-9_]+)/g, 'sample');

    const res = await app.inject({
      method: 'GET',
      url: resolvedUrl,
      headers: { authorization: `Bearer ${token}` },
    });

    let body: any = null;
    try {
      body = JSON.parse(res.payload);
    } catch {
      body = res.payload;
    }

    const slug = r.url
      .replace(/^\/api\/v1\/worker\//, '')
      .replace(/:/g, '')
      .replace(/[^a-zA-Z0-9]+/g, '_')
      .replace(/^_+|_+$/g, '');
    const fileName = `worker_${slug}.json`;
    fs.writeFileSync(
      path.join(fixturesDir, fileName),
      JSON.stringify({ method: 'GET', route: r.url, resolvedUrl, statusCode: res.statusCode, body }, null, 2)
    );
    summary.push({ url: r.url, status: res.statusCode, file: fileName });
    if (res.statusCode >= 500) {
      server5xx.push(`${res.statusCode} GET ${resolvedUrl}: ${res.payload.slice(0, 150)}`);
    }
  }

  console.log(`Recorded ${summary.length + 1} worker fixtures to ${fixturesDir}`);
  console.log('5xx count:', server5xx.length);
  if (server5xx.length) console.log('5xx details:', server5xx);

  await app.close();
  await prisma.$disconnect();
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
