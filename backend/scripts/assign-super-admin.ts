import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

async function main() {
  const rawInput = process.argv[2]?.trim();
  if (!rawInput) {
    console.error('Usage: npx tsx scripts/assign-super-admin.ts <email-or-phone-or-userId>');
    process.exit(1);
  }

  let whereClause: any;
  if (UUID_REGEX.test(rawInput)) {
    whereClause = { id: rawInput };
  } else if (rawInput.includes('@')) {
    whereClause = { email: rawInput };
  } else {
    const digits = rawInput.replace(/\D/g, '');
    const clean10 = digits.length >= 10 ? digits.slice(-10) : digits;
    const phoneCandidates = Array.from(new Set([
      rawInput,
      clean10,
      `+91${clean10}`,
      `91${clean10}`
    ]));
    whereClause = { phone: { in: phoneCandidates } };
  }

  const user = await prisma.user.findFirst({
    where: whereClause,
    include: { adminUser: true }
  });

  if (!user) {
    console.error(`Not found: No user matched identifier "${rawInput}".`);
    process.exit(1);
  }

  let adminUser = user.adminUser || await prisma.adminUser.findFirst({ where: { userId: user.id } });
  if (!adminUser) {
    adminUser = await prisma.adminUser.create({
      data: {
        userId: user.id,
        fullName: user.phone || 'Founder',
        department: 'Executive'
      }
    });
  }

  let superAdminRole = await prisma.role.findFirst({ where: { name: 'SUPER_ADMIN' } });
  if (!superAdminRole) {
    superAdminRole = await prisma.role.create({
      data: {
        name: 'SUPER_ADMIN',
        description: 'Founder & Super Administrator with unconstrained platform control'
      }
    });
  }

  await prisma.adminUserRole.upsert({
    where: {
      adminUserId_roleId: {
        adminUserId: adminUser.id,
        roleId: superAdminRole.id
      }
    },
    create: {
      adminUserId: adminUser.id,
      roleId: superAdminRole.id
    },
    update: {}
  });

  console.log(`Matched admin user: ID=${adminUser.id}, Name=${adminUser.fullName}, Role=${user.role} | SUPER_ADMIN linked`);
}

main()
  .catch((e) => {
    console.error('Execution error:', e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
