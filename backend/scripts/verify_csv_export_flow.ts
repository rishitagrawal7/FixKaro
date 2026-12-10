import { PrismaClient } from '@prisma/client';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';

const prisma = new PrismaClient();
const env = getEnv();

async function run() {
  const admin = await prisma.user.findFirst({ where: { role: 'ADMIN' } });
  if (!admin) throw new Error('No admin user');
  const token = signJwt({ userId: admin.id, role: admin.role }, env.JWT_SECRET, 86400);

  console.log('1. Initiating CSV Export for BOOKINGS...');
  const res = await fetch('http://127.0.0.1:3000/api/v1/admin/reports/export', {
    method: 'POST',
    headers: { 'Authorization': `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ dataset: 'BOOKINGS', format: 'CSV' })
  });
  console.log('Export initiate status:', res.status);
  const data = await res.json();
  console.log('Export initiate response:', JSON.stringify(data));
  const jobId = data.data.jobId;

  console.log('2. Polling for job completion...');
  let pollRes: any;
  for (let i = 0; i < 15; i++) {
    await new Promise(r => setTimeout(r, 600));
    const chk = await fetch(`http://127.0.0.1:3000/api/v1/admin/reports/export/${jobId}/status`, {
      headers: { 'Authorization': `Bearer ${token}` }
    });
    pollRes = await chk.json();
    console.log(`Poll #${i + 1} status: ${pollRes.data?.status}`);
    if (pollRes.data?.status === 'COMPLETED') break;
  }

  console.log('3. Downloading file via authenticated endpoint...');
  const dl = await fetch(`http://127.0.0.1:3000/api/v1/admin/reports/export/${jobId}/download`, {
    headers: { 'Authorization': `Bearer ${token}` }
  });
  console.log('Download status:', dl.status);
  console.log('Content-Type header:', dl.headers.get('content-type'));
  const text = await dl.text();
  console.log('CSV file length (bytes):', text.length);
  console.log('--- CSV Content Preview ---');
  console.log(text.slice(0, 400));
  console.log('---------------------------');
  await prisma.$disconnect();
}

run().catch(e => {
  console.error(e);
  process.exit(1);
});
