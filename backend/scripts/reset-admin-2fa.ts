import { PrismaClient, UserRole } from '@prisma/client';

// Turns off 2FA for an admin who lost their authenticator. Needs database access.
// Usage: npm run admin:reset-2fa -- <phone or email>
const prisma = new PrismaClient();

async function main() {
  const id = process.argv[2]?.trim();
  if (!id) throw new Error('Usage: npm run admin:reset-2fa -- <phone or email>');

  const user = await prisma.user.findFirst({
    where: {
      role: { in: [UserRole.ADMIN, UserRole.STAFF] },
      OR: [{ phone: id }, { phone: `+91${id.replace(/\D/g, '').slice(-10)}` }, { email: id.toLowerCase() }]
    }
  });
  if (!user) throw new Error(`No admin account found for "${id}".`);

  const { count } = await prisma.adminTotp.updateMany({
    where: { adminUserId: user.id },
    data: { isEnabled: false, verifiedAt: null }
  });
  await prisma.auditLog.create({
    data: { actorId: user.id, action: 'TOTP_RESET_BY_SCRIPT', entityType: 'AdminUser', entityId: user.id }
  });
  console.log(count > 0 ? '2FA is now off. Sign in and set it up again.' : 'This account had no 2FA set up.');
}

main()
  .catch((err) => {
    console.error(err instanceof Error ? err.message : err);
    process.exitCode = 1;
  })
  .finally(() => prisma.$disconnect());
