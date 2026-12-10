export function assertAllowedTestDatabase(dbUrl: string, ciFlag: string | null = process.env.CI ?? null): string {
  const databaseName = new URL(dbUrl).pathname.replace(/^\//, '').split('/')[0];
  const isLocalTestDb = databaseName === 'fixkaro_test_b';
  const isCiTestDb = ciFlag === 'true' && databaseName === 'fixkaro_ci';
  if (!isLocalTestDb && !isCiTestDb) {
    throw new Error(`TEST REFUSED: Refusing test execution against database "${databaseName}" (CI=${ciFlag ?? 'unset'})`);
  }
  return databaseName;
}
