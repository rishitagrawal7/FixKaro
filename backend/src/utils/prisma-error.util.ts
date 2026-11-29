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
