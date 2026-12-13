/** A tiny stand-in for one Prisma model in the hand-written mock clients. */
export function mockTable(rows: () => any[]) {
  const matches = (row: any, where: any = {}) =>
    Object.entries(where).every(([key, want]: [string, any]) =>
      want && typeof want === 'object' && 'in' in want ? want.in.includes(row[key]) : row[key] === want);
  const sorted = (list: any[], orderBy: any) => {
    const orders: [string, string][] = [orderBy ?? []].flat().map((o: any) => Object.entries(o)[0] as [string, string]);
    return [...list].sort((a, b) => {
      for (const [key, direction] of orders) {
        const difference = Number(a[key]) - Number(b[key]);
        if (difference) return direction === 'desc' ? -difference : difference;
      }
      return 0;
    });
  };
  return {
    create: async ({ data }: any) => {
      const row = { id: data.id ?? `00000000-0000-4000-8000-${String(Math.random()).slice(2, 14)}`, createdAt: new Date(), updatedAt: new Date(), ...data };
      rows().push(row);
      return row;
    },
    findFirst: async ({ where, orderBy }: any = {}) => sorted(rows().filter((r) => matches(r, where)), orderBy)[0] ?? null,
    findUnique: async ({ where }: any) => rows().find((r) => matches(r, where)) ?? null,
    findMany: async ({ where, orderBy }: any = {}) => sorted(rows().filter((r) => matches(r, where)), orderBy),
    count: async ({ where }: any = {}) => rows().filter((r) => matches(r, where)).length,
    update: async ({ where, data }: any) => Object.assign(rows().find((r) => matches(r, where)), data),
    updateMany: async ({ where, data }: any) => {
      const found = rows().filter((r) => matches(r, where));
      found.forEach((r) => Object.assign(r, data));
      return { count: found.length };
    },
    delete: async ({ where }: any) => rows().splice(rows().findIndex((r) => matches(r, where)), 1)[0],
  };
}
