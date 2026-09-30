import { FastifyReply, FastifyRequest } from 'fastify';
import { WalletService } from '../services/wallet.service';

export class WalletController {
  private static walletService = WalletService.getInstance();

  public static async getBalance(req: FastifyRequest, reply: FastifyReply) {
    const user = req.user as unknown as { id: string };
    const balance = await WalletController.walletService.getBalance(user.id);
    return reply.status(200).send({
      success: true,
      balance,
      formattedBalance: `₹${balance.toFixed(2)}`,
    });
  }

  public static async getTransactions(req: FastifyRequest, reply: FastifyReply) {
    const user = req.user as unknown as { id: string };
    const transactions = WalletController.walletService.getTransactions(user.id);
    return reply.status(200).send({
      success: true,
      transactions,
    });
  }

  public static async topUp(req: FastifyRequest, reply: FastifyReply) {
    const user = req.user as unknown as { id: string };
    const { amount, paymentMethod, referenceId } = req.body as {
      amount: number;
      paymentMethod?: string;
      referenceId?: string;
    };

    if (!amount || amount <= 0) {
      return reply.status(400).send({ success: false, error: 'Amount must be greater than zero.' });
    }

    try {
      const res = await WalletController.walletService.topUpWallet(
        user.id,
        amount,
        paymentMethod || 'ONLINE_GATEWAY',
        referenceId
      );
      return reply.status(200).send(res);
    } catch (e: any) {
      return reply.status(400).send({ success: false, error: e.message });
    }
  }

  public static async payBooking(req: FastifyRequest, reply: FastifyReply) {
    const user = req.user as unknown as { id: string };
    const { bookingId, amount } = req.body as { bookingId: string; amount: number };

    if (!bookingId || !amount || amount <= 0) {
      return reply.status(400).send({ success: false, error: 'bookingId and valid amount are required.' });
    }

    try {
      const res = await WalletController.walletService.payBookingWithWallet(user.id, bookingId, amount);
      return reply.status(200).send(res);
    } catch (e: any) {
      return reply.status(400).send({ success: false, error: e.message });
    }
  }

  public static async adminGetCustomerTransactions(req: FastifyRequest, reply: FastifyReply) {
    const { userId } = req.params as { userId: string };
    const balance = await WalletController.walletService.getBalance(userId);
    const transactions = WalletController.walletService.getTransactions(userId);
    return reply.status(200).send({
      success: true,
      userId,
      balance,
      transactions,
    });
  }

  public static async adminAdjustBalance(req: FastifyRequest, reply: FastifyReply) {
    const admin = req.user as unknown as { id: string };
    const { userId, amount, type, reason } = req.body as {
      userId: string;
      amount: number;
      type: 'CREDIT' | 'DEBIT';
      reason: string;
    };

    if (!userId || !amount || amount <= 0 || !type || !reason) {
      return reply.status(400).send({ success: false, error: 'userId, positive amount, type, and reason required.' });
    }

    try {
      const res = await WalletController.walletService.adminAdjustBalance(userId, admin.id, amount, type, reason);
      return reply.status(200).send(res);
    } catch (e: any) {
      return reply.status(400).send({ success: false, error: e.message });
    }
  }
}
