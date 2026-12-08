import { PrismaClient, UserRole } from '@prisma/client';
import readline from 'node:readline';
import { hashPassword } from '../src/utils/crypto.js';

const prisma = new PrismaClient();

function prompt(question: string): Promise<string> {
  const rl = readline.createInterface({
    input: process.stdin,
    output: process.stdout
  });
  return new Promise(resolve => {
    rl.question(question, answer => {
      rl.close();
      resolve(answer.trim());
    });
  });
}

async function main() {
  console.log('=== FixKaro Admin Password Setup Utility ===\n');

  // List existing admin/staff users
  const admins = await prisma.user.findMany({
    where: {
      role: { in: [UserRole.ADMIN, UserRole.STAFF] },
      isActive: true
    },
    include: { adminUser: true }
  });

  if (admins.length === 0) {
    console.log('No active administrative accounts found in the database.');
    return;
  }

  console.log('Existing Admin/Staff Accounts:');
  admins.forEach((u, i) => {
    const name = u.adminUser?.fullName || 'Unnamed Admin';
    const dept = u.adminUser?.department || 'Operations';
    const email = u.email || 'No email';
    const hasPw = u.adminUser?.passwordHash ? 'YES' : 'NO';
    console.log(`[${i + 1}] Phone: ${u.phone} | Email: ${email} | Name: ${name} (${dept}) | Role: ${u.role} | Password Set: ${hasPw}`);
  });

  console.log('');

  const targetIdentifier = process.argv[2] || await prompt('Enter Phone or Email of the admin account to configure: ');
  if (!targetIdentifier) {
    console.log('Aborted: No account selected.');
    return;
  }

  const rawId = targetIdentifier.trim();
  const targetUser = admins.find(u =>
    u.phone === rawId ||
    u.phone === `+91${rawId.replace(/\D/g, '')}` ||
    (u.email && u.email.toLowerCase() === rawId.toLowerCase())
  );

  if (!targetUser) {
    console.error(`Error: No admin account found matching "${targetIdentifier}".`);
    return;
  }

  const newPassword = process.argv[3] || await prompt('Enter new secure password (min 8 characters): ');
  if (!newPassword || newPassword.length < 8) {
    console.error('Error: Password must be at least 8 characters long.');
    return;
  }

  const optionalEmail = process.argv[4];
  let emailToSet = targetUser.email;
  if (!emailToSet) {
    const inputEmail = optionalEmail || await prompt('Enter administrative email (e.g. admin@fixkaro.in, optional): ');
    if (inputEmail && inputEmail.includes('@')) {
      emailToSet = inputEmail.trim().toLowerCase();
    }
  }

  const passwordHash = hashPassword(newPassword);

  // Update AdminUser record
  if (targetUser.adminUser) {
    await prisma.adminUser.update({
      where: { id: targetUser.adminUser.id },
      data: {
        passwordHash,
        passwordResetRequired: false,
        failedLoginAttempts: 0,
        lockedUntil: null
      }
    });
  } else {
    await prisma.adminUser.create({
      data: {
        userId: targetUser.id,
        fullName: 'Operations Admin',
        department: 'Operations',
        passwordHash,
        passwordResetRequired: false,
        failedLoginAttempts: 0,
        lockedUntil: null
      }
    });
  }

  // End every existing session, including ones opened by phone OTP
  await prisma.refreshToken.updateMany({
    where: { userId: targetUser.id, isRevoked: false },
    data: { isRevoked: true }
  });

  if (emailToSet && emailToSet !== targetUser.email) {
    await prisma.user.update({
      where: { id: targetUser.id },
      data: { email: emailToSet }
    });
  }

  console.log(`\nSUCCESS: Password configured securely for admin account:`);
  console.log(`- Phone: ${targetUser.phone}`);
  console.log(`- Email: ${emailToSet || 'Not set'}`);
  console.log(`- Role:  ${targetUser.role}`);
  console.log(`- Password hashing: scrypt (with cryptographically random 16-byte salt)\n`);
}

main()
  .catch(err => {
    console.error('Fatal error during admin setup:', err);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
