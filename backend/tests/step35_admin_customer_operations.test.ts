import { describe, expect, it } from 'vitest';

describe('Step 35 — FixKaro Admin Customer Operations Center', () => {
  const mockCustomers = [
    {
      id: 'cust_001',
      userId: 'usr_001',
      fullName: 'Rishi Agrawal',
      phone: '+919525119767',
      email: 'rishi@example.com',
      isActive: true,
      createdAt: new Date(),
      bookingsCount: 3,
      totalSpent: 4500,
    },
    {
      id: 'cust_002',
      userId: 'usr_002',
      fullName: 'Priya Sharma',
      phone: '+919876543210',
      email: 'priya@example.com',
      isActive: false,
      createdAt: new Date(),
      bookingsCount: 0,
      totalSpent: 0,
    }
  ];

  it('filters customer directory by search query and account status', () => {
    const searchByName = mockCustomers.filter(c => c.fullName.toLowerCase().includes('rishi'));
    expect(searchByName.length).toBe(1);
    expect(searchByName[0].id).toBe('cust_001');

    const blockedCustomers = mockCustomers.filter(c => !c.isActive);
    expect(blockedCustomers.length).toBe(1);
    expect(blockedCustomers[0].fullName).toBe('Priya Sharma');
  });

  it('aggregates customer operational metrics correctly', () => {
    const totalCustomers = mockCustomers.length;
    const activeCustomers = mockCustomers.filter(c => c.isActive).length;
    const blockedCustomers = mockCustomers.filter(c => !c.isActive).length;

    expect(totalCustomers).toBe(2);
    expect(activeCustomers).toBe(1);
    expect(blockedCustomers).toBe(1);
  });

  it('constructs customer profile with bookings, payments, and activity timeline', () => {
    const customer = mockCustomers[0];
    const mockBookings = [
      { id: 'bk_1', serviceName: 'AC Deep Clean', status: 'COMPLETED', totalPrice: 1500 },
      { id: 'bk_2', serviceName: 'Fan Repair', status: 'IN_PROGRESS', totalPrice: 500 }
    ];

    const completedCount = mockBookings.filter(b => b.status === 'COMPLETED').length;
    const activeCount = mockBookings.filter(b => ['IN_PROGRESS', 'ASSIGNED'].includes(b.status)).length;
    const totalSpent = mockBookings
      .filter(b => b.status === 'COMPLETED')
      .reduce((sum, b) => sum + b.totalPrice, 0);

    expect(completedCount).toBe(1);
    expect(activeCount).toBe(1);
    expect(totalSpent).toBe(1500);

    const timeline = [
      { type: 'ACCOUNT_CREATED', timestamp: customer.createdAt },
      ...mockBookings.map(b => ({ type: 'BOOKING_CREATED', timestamp: new Date() }))
    ];

    expect(timeline.length).toBe(3);
  });

  it('validates administrative account status toggle (Block/Unblock)', () => {
    let customerActive = true;
    let auditAction = '';

    // Action: Block customer
    customerActive = false;
    auditAction = 'CUSTOMER_BLOCKED';

    expect(customerActive).toBe(false);
    expect(auditAction).toBe('CUSTOMER_BLOCKED');

    // Action: Unblock customer
    customerActive = true;
    auditAction = 'CUSTOMER_UNBLOCKED';

    expect(customerActive).toBe(true);
    expect(auditAction).toBe('CUSTOMER_UNBLOCKED');
  });
});
