import { PrismaClient } from '@prisma/client';

async function main() {
  const prisma = new PrismaClient();
  const user = await prisma.user.findFirst({ where: { role: 'WORKER' } });
  if (!user) {
    console.log('No worker found');
    return;
  }
  console.log('Testing with worker:', user.id, user.phone);
  const phone = '+919999900010';
  await prisma.user.upsert({
    where: { phone },
    update: { role: 'WORKER' },
    create: { phone, role: 'WORKER' }
  });
  await fetch('http://127.0.0.1:3000/api/v1/worker/auth/request-otp', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ phone })
  });
  const otpRes = await fetch(`http://127.0.0.1:3000/dev/otp?phone=${encodeURIComponent(phone)}`);
  const otpJson = await otpRes.json();
  const verifyRes = await fetch('http://127.0.0.1:3000/api/v1/worker/auth/verify-otp', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ phone, otp: otpJson.data.otp })
  });
  const verifyJson = await verifyRes.json();
  const token = verifyJson.data?.tokens?.accessToken;
  console.log('Got token:', Boolean(token));

  try {
    const count = await prisma.financialLedgerEntry.count();
    console.log('financialLedgerEntry count:', count);
  } catch (err: any) {
    console.log('financialLedgerEntry error:', err.message);
  }
  await prisma.$disconnect();
}

main().catch(console.error);
