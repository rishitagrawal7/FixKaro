export const EXPECTED_LOCAL_DEV_DB = 'fixkaro_test_b';
export const ALLOWED_LOCAL_DEV_DBS = ['fixkaro_test_b', 'fixkaro_test_admin', 'fixkaro_test_load'];

export interface SafeDevEnvOptions {
  allowedDbNames?: string[];
  nodeEnv?: string;
  databaseUrl?: string;
}

/**
 * Ensures local dev/seed scripts never execute in production mode or against
 * a non-local database (such as live `fixkaro` or any external/prod DB).
 */
export function assertSafeLocalDevEnvironment(options?: SafeDevEnvOptions): {
  nodeEnv: string;
  dbName: string;
} {
  const nodeEnv = (options?.nodeEnv ?? process.env.NODE_ENV ?? '').trim().toLowerCase();
  if (nodeEnv === 'production') {
    throw new Error(
      'SAFETY GUARD: Refusing to run dev/seed script when NODE_ENV=production.'
    );
  }

  const dbUrl = (options?.databaseUrl ?? process.env.DATABASE_URL ?? '').trim();
  if (!dbUrl) {
    throw new Error('SAFETY GUARD: DATABASE_URL is required.');
  }

  let dbName = '';
  try {
    const parsed = new URL(dbUrl.replace(/^postgresql:\/\//i, 'http://'));
    dbName = parsed.pathname.replace(/^\//, '').split('?')[0].toLowerCase();
  } catch {
    throw new Error('SAFETY GUARD: DATABASE_URL is not a valid PostgreSQL URL.');
  }

  const isCi = (process.env.CI ?? '').trim().toLowerCase() === 'true';
  // fixkaro_ci only inside CI; locally only the named test databases
  const defaultAllowed = isCi ? [...ALLOWED_LOCAL_DEV_DBS, 'fixkaro_ci'] : ALLOWED_LOCAL_DEV_DBS;
  const allowed = (options?.allowedDbNames ?? defaultAllowed).map((d) =>
    d.toLowerCase()
  );
  if (!allowed.includes(dbName)) {
    throw new Error(
      `SAFETY GUARD: Refusing to run against DB "${dbName}". Expected local dev DB: ${allowed.join(', ')}.`
    );
  }

  return { nodeEnv: nodeEnv || 'development', dbName };
}
