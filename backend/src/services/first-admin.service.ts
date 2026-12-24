/**
 * Creates a founder (super admin) account from the server itself, for a database where nobody can sign in yet.
 * There is deliberately no HTTP route for this: whoever can run it already has the database.
 */
import { PrismaClient, UserRole } from '@prisma/client';
import { getEnv } from '../config/env.js';
import { hashPassword } from '../utils/crypto.js';
import { encryptTotpSecret, verifyTotp } from '../utils/totp.helper.js';

export const MIN_ADMIN_PASSWORD_LENGTH = 12;

export class FirstAdminError extends Error {
  constructor(public code: 'INVALID_INPUT' | 'ADMIN_EXISTS' | 'PHONE_IN_USE' | 'EMAIL_IN_USE' | 'INVALID_TOTP', message: string) {
    super(message);
  }
}

export interface FirstAdminInput {
  phone: string;
  fullName: string;
  email?: string | null;
  password: string;
  totpSecret: string;
  totpCode: string;
}

const signInCapableAdmins = (db: any) =>
  db.adminUser.count({ where: { passwordHash: { not: null }, user: { isActive: true, role: { in: [UserRole.ADMIN, UserRole.STAFF] } } } });

export async function hasSignInCapableAdmin(prisma: PrismaClient): Promise<boolean> {
  return (await signInCapableAdmins(prisma)) > 0;
}

export function normaliseAdminPhone(raw: string): string {
  const digits = raw.replace(/\D/g, '').replace(/^91(?=\d{10}$)/, '');
  if (!/^\d{10}$/.test(digits)) throw new FirstAdminError('INVALID_INPUT', 'Enter a 10-digit mobile number.');
  return `+91${digits}`;
}

export async function createFirstAdmin(prisma: PrismaClient, input: FirstAdminInput, options: { addAnother?: boolean } = {}) {
  const phone = normaliseAdminPhone(input.phone);
  const fullName = input.fullName.trim();
  const email = input.email?.trim().toLowerCase() || null;
  if (fullName.length < 2 || fullName.length > 100) throw new FirstAdminError('INVALID_INPUT', 'Enter the name of the person.');
  if (email && !/^[^@\s]+@[^@\s]+$/.test(email)) throw new FirstAdminError('INVALID_INPUT', 'That email address is not valid.');
  if (input.password.length < MIN_ADMIN_PASSWORD_LENGTH) {
    throw new FirstAdminError('INVALID_INPUT', `The password must be at least ${MIN_ADMIN_PASSWORD_LENGTH} characters.`);
  }
  const check = verifyTotp(input.totpCode.trim(), input.totpSecret, null);
  if (!check.valid) throw new FirstAdminError('INVALID_TOTP', 'That authenticator code is not right. Nothing was saved.');

  return prisma.$transaction(async (tx: any) => {
    // Two people running this at once must not both pass the "no admin yet" check
    await tx.$executeRaw`SELECT pg_advisory_xact_lock(1004)`;
    if (!options.addAnother && (await signInCapableAdmins(tx))) {
      throw new FirstAdminError('ADMIN_EXISTS', 'An admin who can sign in already exists. Use --add-another only if you really mean to add one more.');
    }
    const existing = await tx.user.findUnique({ where: { phone }, include: { adminUser: true } });
    // A switched-off staff account stays off: a mistyped number must not revive it as a founder
    if (existing && !existing.isActive) throw new FirstAdminError('PHONE_IN_USE', 'That mobile number belongs to a deactivated account. Use another number.');
    // Never turns a customer or professional into an admin, and never overwrites a working admin's password
    if (existing && (!['ADMIN', 'STAFF'].includes(existing.role) || existing.adminUser?.passwordHash)) {
      throw new FirstAdminError('PHONE_IN_USE', 'That mobile number already belongs to an account. Use another number.');
    }
    if (email && (await tx.user.count({ where: { email, NOT: { phone } } }))) {
      throw new FirstAdminError('EMAIL_IN_USE', 'That email address already belongs to another account.');
    }

    const user = existing
      ? await tx.user.update({ where: { id: existing.id }, data: { role: UserRole.ADMIN, isActive: true, ...(email ? { email } : {}) } })
      : await tx.user.create({ data: { phone, email, role: UserRole.ADMIN, isActive: true } });
    const profile = { passwordHash: hashPassword(input.password), passwordResetRequired: false, failedLoginAttempts: 0, lockedUntil: null };
    const admin = await tx.adminUser.upsert({
      where: { userId: user.id },
      update: profile,
      create: { userId: user.id, fullName, department: 'Executive', ...profile },
    });
    const role = await tx.role.upsert({
      where: { name: 'SUPER_ADMIN' },
      update: {},
      create: { name: 'SUPER_ADMIN', description: 'Founder & Super Administrator with unconstrained platform control' },
    });
    await tx.adminUserRole.upsert({
      where: { adminUserId_roleId: { adminUserId: admin.id, roleId: role.id } },
      update: {},
      create: { adminUserId: admin.id, roleId: role.id },
    });
    const totp = {
      secret: encryptTotpSecret(input.totpSecret, getEnv().JWT_SECRET),
      isEnabled: true,
      verifiedAt: new Date(),
      lastUsedCounter: check.counter,
    };
    await tx.adminTotp.upsert({ where: { adminUserId: user.id }, update: totp, create: { adminUserId: user.id, ...totp } });
    await tx.refreshToken.updateMany({ where: { userId: user.id, isRevoked: false }, data: { isRevoked: true } });
    await tx.auditLog.create({
      data: {
        actorId: user.id,
        action: 'ADMIN_CREATED_BY_SERVER_CLI',
        entityType: 'AdminUser',
        entityId: admin.id,
        newState: { role: 'SUPER_ADMIN', addedToExistingAdmins: Boolean(options.addAnother), twoStepLogin: true },
      },
    });
    return { userId: user.id as string, adminUserId: admin.id as string };
  });
}
