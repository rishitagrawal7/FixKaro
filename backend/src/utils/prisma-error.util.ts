/**
 * Rethrows Prisma request/validation errors so Fastify's global error handler
 * maps them to safe 4xx responses instead of leaking internals in local catch blocks.
 */
export function rethrowIfPrismaError(err: any): void {
  const code = err?.code;
  const name = err?.name || err?.constructor?.name || '';
  if (
    code === 'P2000' ||
    code === 'P2023' ||
    code === 'P2025' ||
    code === 'P2002' ||
    code === 'P2003' ||
    name === 'PrismaClientValidationError' ||
    name === 'PrismaClientKnownRequestError'
  ) {
    throw err;
  }
}

/**
 * First line of any catch that would otherwise fall back to in-memory data: a database failure must
 * reach the client (503 when the database is unreachable), never be replaced by a silent "success".
 */
export function rethrowIfDatabaseError(err: any): void {
  const name: string = err?.constructor?.name || err?.name || '';
  if (name.startsWith('Prisma') || /^P\d{4}$/.test(err?.code ?? '')) throw err;
}

