import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

async function main() {
  const user = await prisma.user.upsert({
    where: { phone: '+919999999999' },
    update: { role: 'ADMIN' },
    create: {
      phone: '+919999999999',
      role: 'ADMIN',
    }
  });

  const adminProfile = await prisma.adminUser.upsert({
    where: { userId: user.id },
    update: { fullName: 'FixKaro Operations Admin', department: 'Operations' },
    create: {
      userId: user.id,
      fullName: 'FixKaro Operations Admin',
      department: 'Operations',
    }
  });

  console.log('Admin ready:', user.phone, user.role, adminProfile.fullName);
}

main()
  .catch(console.error)
  .finally(() => prisma.$disconnect());
