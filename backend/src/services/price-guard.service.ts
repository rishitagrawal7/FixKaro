import { PrismaClient } from '@prisma/client';
import { checkIsSuperAdmin, getEffectivePermissions, hasPermission } from '../utils/rbac.helper.js';
import { getPlatformControls } from './platform-control.service.js';

export async function canEditPrice(prisma: PrismaClient, user: any): Promise<boolean> {
  if (!user) return false;
  if (await checkIsSuperAdmin(user, prisma)) return true;
  return hasPermission(user.permissions || getEffectivePermissions(String(user.role).toUpperCase()), 'pricing:edit');
}

/** Over 25% or over the founder's limit, and the caller is not the founder. */
export async function priceNeedsFounder(prisma: PrismaClient, user: any, oldPaise: number, newPaise: number): Promise<boolean> {
  if (await checkIsSuperAdmin(user, prisma)) return false;
  const diff = Math.abs(newPaise - oldPaise);
  const limit = (await getPlatformControls(prisma)).payoutAdjustmentLimitPaise || 500000n;
  return (oldPaise > 0 && (diff / oldPaise) * 100 > 25) || BigInt(diff) > limit;
}

/** The same approval request the price screen raises; approving it applies the price. */
export async function requestServicePriceApproval(prisma: PrismaClient, service: { id: string; title: string; basePricePaise: bigint }, newPricePaise: number, userId: string, reason: string): Promise<string> {
  const oldPricePaise = Number(service.basePricePaise);
  const approvalId = `APR-PRICE-${Date.now()}`;
  const payload = {
    id: approvalId, entityType: 'SERVICE_PRICE_CHANGE', entityId: service.id, serviceTitle: service.title,
    oldPricePaise, newPricePaise, diffPaise: Math.abs(newPricePaise - oldPricePaise),
    reason, requesterId: userId, status: 'PENDING_APPROVAL', createdAt: new Date().toISOString(),
  };
  await prisma.platformRuleDefinition.create({
    data: { ruleId: approvalId, ruleName: `Price Change: ${service.title}`, category: 'APPROVAL_REQUEST', conditionJson: JSON.stringify(payload), valueJson: reason, priority: 1, isActive: true, approvalStatus: 'PENDING_APPROVAL', approvedBy: userId },
  });
  await prisma.auditLog.create({ data: { actorId: userId, action: 'PRICE_CHANGE_ROUTED_FOR_APPROVAL', entityType: 'SERVICE', entityId: service.id, newState: payload } });
  return approvalId;
}

export const priceForbidden = { success: false, error: { code: 'FORBIDDEN', message: 'pricing:edit permission required to change prices.' } };
export const priceFounderOnly = { success: false, error: { code: 'FOUNDER_APPROVAL_REQUIRED', message: 'This price change is over the founder limit. Only the founder can make it.' } };
export const priceWaiting = (approvalId: string) => ({ success: true, pendingApproval: true, approvalId, message: 'This price change is large and has been sent to the founder for approval. Nothing was changed.', data: { approvalId } });
