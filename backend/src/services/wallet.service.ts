import { watchDatabase } from '../utils/db-outage-guard.js';
import { PrismaClient } from '@prisma/client';
import pino from 'pino';

const logger = pino({ name: 'WalletService' });

export interface WalletTransactionRecord {
  id: string;
  userId: string;
  amount: number;
  type: 'CREDIT' | 'DEBIT';
  source: 'TOP_UP' | 'BOOKING_PAYMENT' | 'REFUND' | 'ADMIN_ADJUSTMENT' | 'PROMO_BONUS';
  status: 'SUCCESS' | 'PENDING' | 'FAILED';
  description: string;
  bookingId?: string;
  referenceId?: string;
  createdAt: Date;
}

export class WalletService {
  private static instance: WalletService;
  private prisma: PrismaClient;

  // In-memory ledger storage mapping userId to array of transactions
  private walletLedger: Map<string, WalletTransactionRecord[]> = new Map();

  private constructor() {
    this.prisma = watchDatabase(new PrismaClient());
  }

  public static getInstance(): WalletService {
    if (!WalletService.instance) {
      WalletService.instance = new WalletService();
    }
    return WalletService.instance;
  }

  public async getBalance(userId: string): Promise<number> {
    const transactions = this.getTransactions(userId);
    let balance = 0;
    for (const tx of transactions) {
      if (tx.status === 'SUCCESS') {
        if (tx.type === 'CREDIT') {
          balance += tx.amount;
        } else if (tx.type === 'DEBIT') {
          balance -= tx.amount;
        }
      }
    }
    return Math.max(0, balance);
  }

  public getTransactions(userId: string): WalletTransactionRecord[] {
    return this.walletLedger.get(userId) || [];
  }

  public async topUpWallet(
    userId: string,
    amount: number,
    paymentMethod: string = 'ONLINE_GATEWAY',
    referenceId?: string
  ): Promise<{ success: boolean; transaction: WalletTransactionRecord; newBalance: number }> {
    if (amount <= 0) {
      throw new Error('Top-up amount must be greater than zero.');
    }

    const txId = `wtx_${Date.now()}_${Math.random().toString(36).substring(2, 7)}`;
    const tx: WalletTransactionRecord = {
      id: txId,
      userId,
      amount,
      type: 'CREDIT',
      source: 'TOP_UP',
      status: 'SUCCESS',
      description: `Wallet top-up via ${paymentMethod}`,
      referenceId: referenceId || `pg_${Date.now()}`,
      createdAt: new Date(),
    };

    const list = this.getTransactions(userId);
    list.unshift(tx);
    this.walletLedger.set(userId, list);

    const newBalance = await this.getBalance(userId);
    logger.info({ userId, amount, newBalance }, 'Wallet top-up successful');

    return { success: true, transaction: tx, newBalance };
  }

  public async payBookingWithWallet(
    userId: string,
    bookingId: string,
    amount: number
  ): Promise<{ success: boolean; transaction: WalletTransactionRecord; newBalance: number }> {
    if (amount <= 0) {
      throw new Error('Payment amount must be greater than zero.');
    }

    const currentBalance = await this.getBalance(userId);
    if (currentBalance < amount) {
      throw new Error(`Insufficient wallet balance. Current: ₹${currentBalance}, Required: ₹${amount}`);
    }

    // Idempotency check: prevent duplicate payment debits for the same booking
    const list = this.getTransactions(userId);
    const existingDebit = list.find((t) => t.bookingId === bookingId && t.type === 'DEBIT' && t.status === 'SUCCESS');
    if (existingDebit) {
      return { success: true, transaction: existingDebit, newBalance: currentBalance };
    }

    const txId = `wtx_${Date.now()}_${Math.random().toString(36).substring(2, 7)}`;
    const tx: WalletTransactionRecord = {
      id: txId,
      userId,
      amount,
      type: 'DEBIT',
      source: 'BOOKING_PAYMENT',
      status: 'SUCCESS',
      description: `Payment for Booking #${bookingId}`,
      bookingId,
      createdAt: new Date(),
    };

    list.unshift(tx);
    this.walletLedger.set(userId, list);

    const newBalance = await this.getBalance(userId);
    logger.info({ userId, bookingId, amount, newBalance }, 'Booking paid via wallet');

    return { success: true, transaction: tx, newBalance };
  }

  public async creditRefund(
    userId: string,
    bookingId: string,
    amount: number,
    reason: string
  ): Promise<{ success: boolean; transaction: WalletTransactionRecord; newBalance: number }> {
    if (amount <= 0) {
      throw new Error('Refund amount must be greater than zero.');
    }

    // Idempotency check
    const list = this.getTransactions(userId);
    const existingRefund = list.find((t) => t.bookingId === bookingId && t.source === 'REFUND');
    if (existingRefund) {
      return { success: true, transaction: existingRefund, newBalance: await this.getBalance(userId) };
    }

    const txId = `wtx_${Date.now()}_${Math.random().toString(36).substring(2, 7)}`;
    const tx: WalletTransactionRecord = {
      id: txId,
      userId,
      amount,
      type: 'CREDIT',
      source: 'REFUND',
      status: 'SUCCESS',
      description: `Refund for Booking #${bookingId}: ${reason}`,
      bookingId,
      createdAt: new Date(),
    };

    list.unshift(tx);
    this.walletLedger.set(userId, list);

    const newBalance = await this.getBalance(userId);
    logger.info({ userId, bookingId, amount, newBalance }, 'Refund credited to wallet');

    return { success: true, transaction: tx, newBalance };
  }

  public async adminAdjustBalance(
    userId: string,
    adminId: string,
    amount: number,
    type: 'CREDIT' | 'DEBIT',
    reason: string
  ): Promise<{ success: boolean; transaction: WalletTransactionRecord; newBalance: number }> {
    if (amount <= 0) {
      throw new Error('Adjustment amount must be greater than zero.');
    }
    if (!reason || reason.trim().length === 0) {
      throw new Error('Reason required for admin wallet adjustment.');
    }

    if (type === 'DEBIT') {
      const currentBalance = await this.getBalance(userId);
      if (currentBalance < amount) {
        throw new Error('Cannot debit wallet balance below zero.');
      }
    }

    const txId = `wtx_admin_${Date.now()}_${Math.random().toString(36).substring(2, 7)}`;
    const tx: WalletTransactionRecord = {
      id: txId,
      userId,
      amount,
      type,
      source: 'ADMIN_ADJUSTMENT',
      status: 'SUCCESS',
      description: `Admin Adjustment (${adminId}): ${reason}`,
      referenceId: adminId,
      createdAt: new Date(),
    };

    const list = this.getTransactions(userId);
    list.unshift(tx);
    this.walletLedger.set(userId, list);

    const newBalance = await this.getBalance(userId);
    logger.info({ userId, adminId, type, amount, newBalance }, 'Admin wallet adjustment processed');

    return { success: true, transaction: tx, newBalance };
  }
}
