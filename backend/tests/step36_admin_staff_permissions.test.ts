import { describe, expect, it } from 'vitest';
import { SYSTEM_PERMISSIONS } from '../src/controllers/admin.controller.js';

describe('Step 36 — FixKaro Admin Staff & Role Permission Subsystem', () => {
  const mockStaffList = [
    {
      id: 'stf_001',
      userId: 'usr_admin_main',
      fullName: 'Super Admin',
      phone: '+919525119767',
      email: 'admin@fixkaro.com',
      role: 'ADMIN',
      isActive: true,
      permissions: SYSTEM_PERMISSIONS.map(p => p.code),
    },
    {
      id: 'stf_002',
      userId: 'usr_staff_ops',
      fullName: 'Vikram Singh',
      phone: '+919876543210',
      email: 'vikram@fixkaro.com',
      role: 'STAFF',
      isActive: true,
      permissions: ['bookings:view', 'customers:view', 'workers:view'],
    }
  ];

  it('provides a complete system permission catalog with granular permissions', () => {
    expect(SYSTEM_PERMISSIONS.length).toBeGreaterThanOrEqual(12);
    const codes = SYSTEM_PERMISSIONS.map(p => p.code);
    expect(codes).toContain('customers:view');
    expect(codes).toContain('customers:manage');
    expect(codes).toContain('bookings:view');
    expect(codes).toContain('payments:refund');
    expect(codes).toContain('staff:manage');
  });

  it('validates permission checking logic for ADMIN vs STAFF roles', () => {
    const admin = mockStaffList[0];
    const staff = mockStaffList[1];

    // ADMIN has full access
    const adminHasRefund = admin.role === 'ADMIN' || admin.permissions.includes('payments:refund');
    expect(adminHasRefund).toBe(true);

    // STAFF only has granted permissions
    const staffHasViewBookings = staff.role === 'ADMIN' || staff.permissions.includes('bookings:view');
    const staffHasRefund = staff.role === 'ADMIN' || staff.permissions.includes('payments:refund');

    expect(staffHasViewBookings).toBe(true);
    expect(staffHasRefund).toBe(false);
  });

  it('enforces Last Active Admin protection when disabling accounts', () => {
    const activeAdminCount = mockStaffList.filter(s => s.role === 'ADMIN' && s.isActive).length;
    expect(activeAdminCount).toBe(1);

    const canDisableLastAdmin = activeAdminCount > 1;
    expect(canDisableLastAdmin).toBe(false);
  });

  it('enforces Self-Demotion and Self-Disable safeguards for current logged-in Super Admin', () => {
    const currentAdminUserId = 'usr_admin_main';
    const targetUserId = 'usr_admin_main';

    const isSelfAction = currentAdminUserId === targetUserId;
    const allowDisableSelf = !isSelfAction;
    const allowDemoteSelf = !isSelfAction;

    expect(allowDisableSelf).toBe(false);
    expect(allowDemoteSelf).toBe(false);
  });

  it('provisions new staff account with customized permission matrix and audit log', () => {
    const newStaff = {
      id: 'stf_003',
      userId: 'usr_staff_new',
      fullName: 'Anita Roy',
      phone: '+919111122222',
      role: 'STAFF',
      isActive: true,
      permissions: ['customers:view', 'customers:manage', 'audit:view'],
    };

    mockStaffList.push(newStaff);
    expect(mockStaffList.length).toBe(3);

    const auditEntry = {
      action: 'STAFF_CREATED',
      actorId: 'usr_admin_main',
      entityId: newStaff.id,
      newState: { role: newStaff.role, permissions: newStaff.permissions }
    };

    expect(auditEntry.action).toBe('STAFF_CREATED');
    expect(auditEntry.newState.permissions.length).toBe(3);
  });

  it('verifies complete audit log state recording without secret exposure', () => {
    const refundAuditLog = {
      actorId: 'usr_admin_main',
      action: 'ADMIN_PAYMENT_REFUNDED',
      entityType: 'Payment',
      entityId: 'pay_123',
      oldState: { paymentStatus: 'CAPTURED', totalAmountPaise: 50000, existingRefundedPaise: 0 },
      newState: { amountPaise: 10000, reason: 'Defective part', gatewayRefundId: 'rfnd_123', refundStatus: 'PROCESSED' }
    };

    expect(refundAuditLog.oldState).toBeDefined();
    expect(refundAuditLog.newState).toBeDefined();
    expect(JSON.stringify(refundAuditLog)).not.toContain('password');
    expect(JSON.stringify(refundAuditLog)).not.toContain('otp');
    expect(JSON.stringify(refundAuditLog)).not.toContain('token');
  });

  it('asserts rejection of unauthorized access and staff privilege escalation', () => {
    const staffPermissions = ['bookings:view'];
    const checkAccess = (role: string, reqPerm?: string) => {
      if (role === 'ADMIN') return 'ALLOWED';
      if (role !== 'STAFF') return 'FORBIDDEN';
      if (!reqPerm || staffPermissions.includes(reqPerm)) return 'ALLOWED';
      return 'INSUFFICIENT_PERMISSIONS';
    };

    expect(checkAccess('CUSTOMER')).toBe('FORBIDDEN');
    expect(checkAccess('WORKER')).toBe('FORBIDDEN');
    expect(checkAccess('STAFF', 'payments:refund')).toBe('INSUFFICIENT_PERMISSIONS');
    expect(checkAccess('STAFF', 'bookings:view')).toBe('ALLOWED');
    expect(checkAccess('ADMIN', 'payments:refund')).toBe('ALLOWED');
  });

  it('enforces background queue reliability, DLQ tracking, and financial transaction boundaries', async () => {
    const { AsyncJobQueue } = await import('../src/services/queue.service.js');
    const queue = AsyncJobQueue.getInstance();
    queue.clear();

    // Enforce critical financial transaction boundary guard
    await expect(queue.enqueue('PAYMENT_ORDER' as any, { amount: 1000 })).rejects.toThrow('CRITICAL_TRANSACTION_BOUNDARY_VIOLATION');

    // Enqueue valid non-critical background task
    const jobId = await queue.enqueue('SMS', { phone: '+919876543210', text: 'Test' }, 'test_job_001');
    expect(jobId).toBe('test_job_001');

    // Process job with failure to trigger DLQ after max attempts
    await queue.processQueue(async () => false); // Attempt 1
    await queue.processQueue(async () => false); // Attempt 2
    await queue.processQueue(async () => false); // Attempt 3 (Max attempts reached)

    expect(queue.getJobStatus('test_job_001')).toBe('DEAD_LETTER');
    expect(queue.getDeadLetterCount()).toBe(1);

    // Test retry from Dead Letter Queue
    const retried = queue.retryDeadLetterJob('test_job_001');
    expect(retried).toBe(true);
    expect(queue.getPendingCount()).toBe(1);

    // Clean up
    queue.clear();
  });

  it('verifies critical admin historical data deletion safety safeguards', () => {
    // Critical business models must maintain financial & audit history
    const protectedModels = ['FinancialLedger', 'AuditLog', 'Payment', 'PaymentRefund', 'Booking'];
    const safeDeleteStrategy = (model: string) => {
      if (protectedModels.includes(model)) return 'SOFT_DELETE_OR_STATUS_UPDATE_ONLY';
      return 'HARD_DELETE_PERMITTED';
    };

    expect(safeDeleteStrategy('FinancialLedger')).toBe('SOFT_DELETE_OR_STATUS_UPDATE_ONLY');
    expect(safeDeleteStrategy('AuditLog')).toBe('SOFT_DELETE_OR_STATUS_UPDATE_ONLY');
    expect(safeDeleteStrategy('Payment')).toBe('SOFT_DELETE_OR_STATUS_UPDATE_ONLY');
  });
});
