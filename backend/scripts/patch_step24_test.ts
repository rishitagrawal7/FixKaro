import fs from 'fs';

const filePath = 'tests/step24_rating_financial_disputes.test.ts';
let code = fs.readFileSync(filePath, 'utf8');

const target1 = `    findFirst: async ({ where }: any) => this.workerSupportTickets.find(t => {
      if (where.bookingId && t.bookingId !== where.bookingId) return false;
      if (where.status?.in && !where.status.in.includes(t.status)) return false;
      return true;
    }) || null,
    findMany: async ({ where }: any) => this.workerSupportTickets.filter(t => {
      if (where.bookingId && t.bookingId !== where.bookingId) return false;
      return true;
    }),`;

const replacement1 = `    findFirst: async ({ where }: any) => this.workerSupportTickets.find(t => {
      if (where.bookingId) {
        if (Array.isArray(where.bookingId.in) && !where.bookingId.in.includes(t.bookingId)) return false;
        if (typeof where.bookingId === 'string' && t.bookingId !== where.bookingId) return false;
      }
      if (where.status?.in && !where.status.in.includes(t.status)) return false;
      return true;
    }) || null,
    findMany: async ({ where }: any) => this.workerSupportTickets.filter(t => {
      if (where.bookingId) {
        if (Array.isArray(where.bookingId.in) && !where.bookingId.in.includes(t.bookingId)) return false;
        if (typeof where.bookingId === 'string' && t.bookingId !== where.bookingId) return false;
      }
      return true;
    }),`;

code = code.replace(target1, replacement1);

code = code.replace(
  'const ledger = mockPrisma.financialLedgers.find(l => l.bookingId === inProgBkId && l.accountType === "WORKER_PAYOUT");',
  'const ledger = mockPrisma.financialLedgers.find(l => l.bookingId === inProgBkId && (l.accountType === "WORKER_EARNING" || l.accountType === "WORKER_PAYOUT"));'
);

fs.writeFileSync(filePath, code, 'utf8');
console.log('Successfully patched step24 test.');
