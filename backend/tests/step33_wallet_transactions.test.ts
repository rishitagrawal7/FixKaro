import { describe, expect, it } from 'vitest';
import { WalletService } from '../src/services/wallet.service';

describe('Step 33 — Wallet & Transaction History Engine', () => {
  const walletService = WalletService.getInstance();
  const testUserId = 'usr-wallet-test-101';

  it('should initialize with zero balance', async () => {
    const balance = await walletService.getBalance(testUserId);
    expect(balance).toBe(0);
  });

  it('should successfully top up wallet and increase balance', async () => {
    const res = await walletService.topUpWallet(testUserId, 500, 'UPI_ONLINE', 'ref_101');
    expect(res.success).toBe(true);
    expect(res.newBalance).toBe(500);
    expect(res.transaction.type).toBe('CREDIT');
  });

  it('should reject payment if wallet balance is insufficient', async () => {
    await expect(walletService.payBookingWithWallet(testUserId, 'bk_large', 1500)).rejects.toThrow(
      /Insufficient wallet balance/
    );
  });

  it('should process booking payment when balance is sufficient', async () => {
    const res = await walletService.payBookingWithWallet(testUserId, 'bk_201', 300);
    expect(res.success).toBe(true);
    expect(res.newBalance).toBe(200);
    expect(res.transaction.type).toBe('DEBIT');
  });

  it('should enforce idempotency on booking payment', async () => {
    const firstRes = await walletService.payBookingWithWallet(testUserId, 'bk_idempotent_1', 100);
    expect(firstRes.newBalance).toBe(100);

    // Duplicate call for same bookingId
    const secondRes = await walletService.payBookingWithWallet(testUserId, 'bk_idempotent_1', 100);
    expect(secondRes.newBalance).toBe(100); // Balance should NOT be debited twice
  });

  it('should credit refund to wallet safely', async () => {
    const res = await walletService.creditRefund(testUserId, 'bk_cancelled_1', 250, 'Customer cancelled prior to dispatch');
    expect(res.success).toBe(true);
    expect(res.newBalance).toBe(350);
  });

  it('should allow admin adjustment with audit reason', async () => {
    const res = await walletService.adminAdjustBalance(testUserId, 'admin_super', 100, 'CREDIT', 'Loyalty goodwill credit');
    expect(res.success).toBe(true);
    expect(res.newBalance).toBe(450);
  });
});
