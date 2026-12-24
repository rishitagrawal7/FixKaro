/**
 * Server-only: makes one account the founder (role ADMIN + SUPER_ADMIN), creating it on an empty database.
 * Safe to run again. There is no API for this on purpose.
 *
 *   npx tsx scripts/assign-super-admin.ts <phone-or-email-or-userId> [--convert]
 *   npm run admin:set-password -- <phone> <password>     (next step: the password for admin sign-in)
 *
 * --convert is needed for a number that already belongs to a customer or professional, because that
 * account then stops working in their app.
 */
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

async function main() {
  const rawInput = process.argv[2]?.trim();
  const convert = process.argv.includes('--convert');
  if (!rawInput || rawInput.startsWith('--')) {
    throw new Error('Usage: npx tsx scripts/assign-super-admin.ts <phone-or-email-or-userId> [--convert]');
  }

  const digits = rawInput.replace(/\D/g, '').replace(/^91(?=\d{10}$)/, '');
  const isPhone = !UUID_REGEX.test(rawInput) && !rawInput.includes('@');
  if (isPhone && digits.length !== 10) throw new Error('Enter a 10-digit mobile number, an email or a user id.');
  const where = UUID_REGEX.test(rawInput)
    ? { id: rawInput }
    : isPhone
      ? { phone: { in: [`+91${digits}`, digits, `91${digits}`] } }
      : { email: rawInput.toLowerCase() };

  const result = await prisma.$transaction(async (tx) => {
    let user = await tx.user.findFirst({ where, include: { adminUser: true, customerProfile: true, workerProfile: true } });
    const created = !user;
    if (!user) {
      if (!isPhone) throw new Error(`No account matches "${rawInput}". To create a new one, give its mobile number.`);
      const made = await tx.user.create({ data: { phone: `+91${digits}`, role: 'ADMIN', isActive: true } });
      user = { ...made, adminUser: null, customerProfile: null, workerProfile: null };
    }
    if (!user.isActive) throw new Error('This account is deactivated. It was not changed.');
    if (user.role !== 'ADMIN' && (user.customerProfile || user.workerProfile) && !convert) {
      throw new Error('This number belongs to a customer or professional account. Use another number, or add --convert to turn it into an admin.');
    }

    const changedRole = user.role !== 'ADMIN';
    if (changedRole) {
      await tx.user.update({ where: { id: user.id }, data: { role: 'ADMIN' } });
      // Sessions opened under the old role end
      await tx.refreshToken.updateMany({ where: { userId: user.id, isRevoked: false }, data: { isRevoked: true } });
    }
    const adminUser = user.adminUser ?? (await tx.adminUser.create({ data: { userId: user.id, fullName: 'Founder', department: 'Executive' } }));
    const role = await tx.role.upsert({
      where: { name: 'SUPER_ADMIN' },
      update: {},
      create: { name: 'SUPER_ADMIN', description: 'Founder & Super Administrator with unconstrained platform control' },
    });
    const link = { adminUserId: adminUser.id, roleId: role.id };
    const linked = await tx.adminUserRole.findUnique({ where: { adminUserId_roleId: link } });
    if (!linked) await tx.adminUserRole.create({ data: link });
    if (created || changedRole || !linked) {
      await tx.auditLog.create({
        data: { actorId: user.id, action: 'SUPER_ADMIN_ASSIGNED_BY_SERVER_SCRIPT', entityType: 'AdminUser', entityId: adminUser.id, newState: { created, changedRole } },
      });
    }
    return { id: adminUser.id, created, changedRole, hasPassword: Boolean(adminUser.passwordHash) };
  });

  console.log(`Admin ${result.id}: role ADMIN, SUPER_ADMIN linked${result.created ? ' (new account)' : ''}.`);
  if (!result.hasPassword) console.log('Next: set the password with  npm run admin:set-password');
}

main()
  .catch((e) => {
    console.error(e instanceof Error ? e.message : e);
    process.exitCode = 1;
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
