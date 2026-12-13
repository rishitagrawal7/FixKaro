import { watchDatabase } from '../utils/db-outage-guard.js';
import { PrismaClient } from '@prisma/client';
import pino from 'pino';

const logger = pino({ name: 'MembershipService' });

export interface MembershipPlan {
  id: string;
  name: string;
  description: string;
  price: number;
  durationMonths: number;
  discountPercentage: number;
  freeServicesCount: number;
  isActive: boolean;
}

export interface CustomerMembership {
  id: string;
  userId: string;
  planId: string;
  planName: string;
  startDate: Date;
  endDate: Date;
  status: 'ACTIVE' | 'EXPIRED' | 'CANCELLED' | 'SUSPENDED';
  freeServicesRemaining: number;
  discountPercentage: number;
  autoRenew: boolean;
  createdAt: Date;
}

export class MembershipService {
  private static instance: MembershipService;
  private prisma: PrismaClient;

  private plans: Map<string, MembershipPlan> = new Map();
  private memberships: Map<string, CustomerMembership[]> = new Map();

  private constructor() {
    this.prisma = watchDatabase(new PrismaClient());
    this.initDefaultPlans();
  }

  public static getInstance(): MembershipService {
    if (!MembershipService.instance) {
      MembershipService.instance = new MembershipService();
    }
    return MembershipService.instance;
  }

  private initDefaultPlans() {
    const defaultPlans: MembershipPlan[] = [
      {
        id: 'plan_silver_amc',
        name: 'FixKaro Silver Shield AMC',
        description: '10% discount on all service visits + 2 free inspection calls/year',
        price: 999,
        durationMonths: 12,
        discountPercentage: 10,
        freeServicesCount: 2,
        isActive: true,
      },
      {
        id: 'plan_gold_amc',
        name: 'FixKaro Gold Care AMC',
        description: '20% discount + 4 free service calls + priority technician dispatch',
        price: 1999,
        durationMonths: 12,
        discountPercentage: 20,
        freeServicesCount: 4,
        isActive: true,
      },
    ];

    for (const plan of defaultPlans) {
      this.plans.set(plan.id, plan);
    }
  }

  public getPlans(): MembershipPlan[] {
    return Array.from(this.plans.values()).filter((p) => p.isActive);
  }

  public getPlanById(planId: string): MembershipPlan | undefined {
    return this.plans.get(planId);
  }

  public savePlan(plan: MembershipPlan): MembershipPlan {
    this.plans.set(plan.id, plan);
    logger.info({ planId: plan.id, name: plan.name }, 'Membership plan saved');
    return plan;
  }

  public getActiveMembership(userId: string): CustomerMembership | undefined {
    const list = this.memberships.get(userId) || [];
    const now = new Date();
    return list.find((m) => m.status === 'ACTIVE' && m.endDate > now);
  }

  public getMembershipHistory(userId: string): CustomerMembership[] {
    return this.memberships.get(userId) || [];
  }

  public subscribe(
    userId: string,
    planId: string,
    paymentReference?: string
  ): { success: boolean; membership: CustomerMembership } {
    const plan = this.plans.get(planId);
    if (!plan || !plan.isActive) {
      throw new Error('Selected membership plan is inactive or invalid.');
    }

    const active = this.getActiveMembership(userId);
    if (active) {
      throw new Error(`Customer already has an active ${active.planName} subscription valid until ${active.endDate.toISOString().split('T')[0]}.`);
    }

    const startDate = new Date();
    const endDate = new Date();
    endDate.setMonth(endDate.getMonth() + plan.durationMonths);

    const memId = `mem_${Date.now()}_${Math.random().toString(36).substring(2, 6)}`;
    const membership: CustomerMembership = {
      id: memId,
      userId,
      planId: plan.id,
      planName: plan.name,
      startDate,
      endDate,
      status: 'ACTIVE',
      freeServicesRemaining: plan.freeServicesCount,
      discountPercentage: plan.discountPercentage,
      autoRenew: false,
      createdAt: startDate,
    };

    const userList = this.memberships.get(userId) || [];
    userList.unshift(membership);
    this.memberships.set(userId, userList);

    logger.info({ userId, planId, memId }, 'Customer subscribed to membership plan');
    return { success: true, membership };
  }

  public cancelMembership(
    userId: string,
    membershipId: string,
    reason: string
  ): { success: boolean; membership: CustomerMembership } {
    const list = this.memberships.get(userId) || [];
    const mem = list.find((m) => m.id === membershipId);
    if (!mem) {
      throw new Error('Membership subscription record not found.');
    }

    mem.status = 'CANCELLED';
    logger.info({ userId, membershipId, reason }, 'Membership subscription cancelled');
    return { success: true, membership: mem };
  }
}
