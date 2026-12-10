import { PrismaClient } from '@prisma/client';
const prisma = new PrismaClient({
  datasources: { db: { url: 'postgresql://postgres:freefire@321@localhost:5432/postgres?schema=public' } }
});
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
