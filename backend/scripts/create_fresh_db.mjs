import { PrismaClient } from '@prisma/client';
if (!process.env.DATABASE_URL) throw new Error('DATABASE_URL is not set. Set it in backend/.env (see backend/.env.example).');
const url = new URL(process.env.DATABASE_URL);
if (!['localhost', '127.0.0.1'].includes(url.hostname)) throw new Error('REFUSED: this script only runs against a local database.');
url.pathname = '/postgres';
const prisma = new PrismaClient({ datasources: { db: { url: url.href } } });
try {
  await prisma.$connect();
  try {
    await prisma.$executeRawUnsafe('DROP DATABASE IF EXISTS fixkaro_migrate_verify');
  } catch (e) {
    console.log('drop warning:', e.message);
  }
  await prisma.$executeRawUnsafe('CREATE DATABASE fixkaro_migrate_verify');
  console.log('DB fixkaro_migrate_verify CREATED');
} catch (e) {
  console.error('Error:', e.message);
} finally {
  await prisma.$disconnect();
}
