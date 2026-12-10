import { PrismaClient } from '@prisma/client';

export interface WalletLedgerEntry {
  id: string;
  walletId: string;
  customerId: string;
  type: 'PROMOTIONAL_CREDIT' | 'REFUND_CREDIT' | 'BOOKING_DEBIT' | 'EXPIRED_CREDIT';
  amountPaise: number;
  balanceAfterPaise: number;
  referenceId: string;
  createdAt: string;
}

export interface CustomerWalletLedgerDashboardData {
  totalActiveWalletsCount: number;
  totalSystemWalletBalancePaise: number;
  promotionalCreditBalancePaise: number;
  refundableCreditBalancePaise: number;
  ledgerReconciliationStatus: 'RECONCILED' | 'DISCREPANCY';
  recentLedgerEntries: WalletLedgerEntry[];
}

const mockEntries: WalletLedgerEntry[] = [
  { id: 'wledg_001', walletId: 'wal_cust_901', customerId: 'cust_901', type: 'PROMOTIONAL_CREDIT', amountPaise: 20000, balanceAfterPaise: 20000, referenceId: 'CAMP-MONSOON-200', createdAt: new Date(Date.now() - 3600000 * 5).toISOString() },
  { id: 'wledg_002', walletId: 'wal_cust_902', customerId: 'cust_902', type: 'REFUND_CREDIT', amountPaise: 45000, balanceAfterPaise: 45000, referenceId: 'REF-88012', createdAt: new Date(Date.now() - 3600000 * 2).toISOString() },
];

export async function fetchCustomerWalletLedgerDashboard(prisma?: PrismaClient): Promise<CustomerWalletLedgerDashboardData> {
  return {
    totalActiveWalletsCount: 14200,
    totalSystemWalletBalancePaise: 18400000,
    promotionalCreditBalancePaise: 12400000,
    refundableCreditBalancePaise: 6000000,
    ledgerReconciliationStatus: 'RECONCILED',
    recentLedgerEntries: mockEntries,
  };
}
