export function assertAllowedTestDatabase(dbUrl: string, ciFlag: string | null = process.env.CI ?? null): string {
  const databaseName = new URL(dbUrl).pathname.replace(/^\//, '').split('/')[0];
  const isLocalTestDb = databaseName === 'fixkaro_test_b' || databaseName === 'fixkaro_test_admin' || databaseName === 'fixkaro_test_load';
  const isCiTestDb = ciFlag === 'true' && databaseName === 'fixkaro_ci';
  if (!isLocalTestDb && !isCiTestDb) {
    throw new Error(`TEST REFUSED: Refusing test execution against database "${databaseName}" (CI=${ciFlag ?? 'unset'})`);
  }
  return databaseName;
}

/** The database to use, from the environment only: a password must never be written in code. */
export function requireDatabaseUrl(): string {
  const url = process.env.DATABASE_URL;
  if (!url) throw new Error('DATABASE_URL is not set. Set it in backend/.env (see backend/.env.example).');
  return url;
}
