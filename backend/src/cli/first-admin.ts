/**
 * First founder account, run on the server:  npm run admin:first        (after `npm run build`)
 * Add one more founder later:                npm run admin:first -- --add-another
 * Asks for everything interactively so no password ends up in shell history or logs.
 */
import readline from 'node:readline';
import { Writable } from 'node:stream';
import { PrismaClient } from '@prisma/client';
import { createFirstAdmin, hasSignInCapableAdmin, MIN_ADMIN_PASSWORD_LENGTH, normaliseAdminPhone } from '../services/first-admin.service.js';
import { generateTotpSecret, generateTotpUri } from '../utils/totp.helper.js';

let hidden = false;
const output = new Writable({
  write(chunk, _encoding, done) {
    if (!hidden) process.stdout.write(chunk);
    done();
  },
});

async function main() {
  const addAnother = process.argv.includes('--add-another');
  if (!process.stdin.isTTY || !process.stdout.isTTY) {
    throw new Error('Run this in an interactive terminal: the authenticator key must not end up in a log or a file.');
  }
  const prisma = new PrismaClient();
  const rl = readline.createInterface({ input: process.stdin, output, terminal: true, historySize: 0 });
  const ask = (question: string, secret = false) =>
    new Promise<string>((resolve) => {
      rl.question(question, (answer) => {
        if (secret) process.stdout.write('\n');
        hidden = false;
        resolve(answer.trim());
      });
      hidden = secret;
    });

  try {
    if (!addAnother && (await hasSignInCapableAdmin(prisma))) {
      throw new Error('An admin who can sign in already exists. Use --add-another only if you really mean to add one more.');
    }
    const phone = normaliseAdminPhone(await ask('Mobile number: '));
    const fullName = await ask('Full name: ');
    const email = await ask('Email (optional): ');
    const password = await ask(`Password (at least ${MIN_ADMIN_PASSWORD_LENGTH} characters, not shown): `, true);
    if (password !== (await ask('Password again: ', true))) throw new Error('The two passwords differ. Nothing was saved.');

    const totpSecret = generateTotpSecret();
    process.stdout.write(
      `\nAdd this to an authenticator app (shown only now):\n  Key:  ${totpSecret}\n  Link: ${generateTotpUri(totpSecret, 'FixKaro Admin', email || phone)}\n\n`,
    );
    const totpCode = await ask('6-digit code from the app: ');
    await createFirstAdmin(prisma, { phone, fullName, email, password, totpSecret, totpCode }, { addAnother });
    // Wipes the key from the visible terminal
    process.stdout.write('\x1Bc');
    process.stdout.write('Admin created with two-step login. Sign in on the admin panel now.\n');
  } finally {
    rl.close();
    await prisma.$disconnect();
  }
}

main().catch((error) => {
  console.error(error instanceof Error ? error.message : 'Could not create the admin.');
  process.exitCode = 1;
});
