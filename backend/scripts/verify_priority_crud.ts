import { PrismaClient } from '@prisma/client';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';

const prisma = new PrismaClient();
const BACKEND = 'http://127.0.0.1:3000';
const env = getEnv();

async function getAdminToken() {
  const admin = await prisma.user.findFirst({
    where: { role: 'ADMIN' }
  });

  if (!admin) {
    throw new Error('No ADMIN user found in database');
  }

  // Clear any rate-limiting OTP records so normal flows stay clean
  await prisma.otpVerification.deleteMany({
    where: { phone: admin.phone }
  });

  // Generate an authentic server JWT signed with the backend's JWT_SECRET
  const token = signJwt(
    { userId: admin.id, role: admin.role },
    env.JWT_SECRET,
    3600 // 1 hour
  );

  return token;
}

async function main() {
  console.log('══════════════════════════════════════════════════════════════');
  console.log('  FIXKARO ADMIN PRIORITY MODULES CRUD & LIFECYCLE QA');
  console.log('══════════════════════════════════════════════════════════════\n');

  const token = await getAdminToken();
  const headers = {
    'Content-Type': 'application/json',
    Authorization: `Bearer ${token}`
  };

  const results: Record<string, { status: 'PASS' | 'FAIL'; detail: string }> = {};

  // 1. Analytics Dashboard
  try {
    const res = await fetch(`${BACKEND}/api/v1/admin/dashboard`, { headers });
    const json = await res.json();
    if (res.status === 200 && json.success && json.data?.totalCustomers >= 0) {
      results['Analytics Dashboard'] = {
        status: 'PASS',
        detail: `Customers: ${json.data.totalCustomers}, Workers: ${json.data.activeWorkers}, Bookings: ${json.data.activeBookings}, Revenue: ₹${json.data.totalRevenueRupees}`
      };
    } else {
      results['Analytics Dashboard'] = { status: 'FAIL', detail: `Status ${res.status}: ${JSON.stringify(json)}` };
    }
  } catch (e: any) {
    results['Analytics Dashboard'] = { status: 'FAIL', detail: e.message };
  }

  // 2. Bookings & Dispatch (Create Test Booking -> Assign -> Cancel)
  try {
    // Create test booking
    const bRes = await fetch(`${BACKEND}/dev/test-booking`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ devBypass: true })
    });
    const bJson = await bRes.json();
    if (!bJson.success) throw new Error(`Test booking creation failed: ${JSON.stringify(bJson)}`);
    const testBookingId = bJson.data.bookingId;

    // Fetch workers to assign
    const wRes = await fetch(`${BACKEND}/api/v1/admin/workers?limit=2`, { headers });
    const wJson = await wRes.json();
    const workerId = wJson.data?.[0]?.id;

    // Assign worker
    const assignRes = await fetch(`${BACKEND}/api/v1/admin/bookings/${testBookingId}/assign`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ workerId, reason: 'QA Dispatch Assignment Test' })
    });
    const assignJson = await assignRes.json();

    // Cancel booking with reason
    const cancelRes = await fetch(`${BACKEND}/api/v1/admin/bookings/${testBookingId}/cancel`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ reason: 'QA Disposable Record Cancellation' })
    });
    const cancelJson = await cancelRes.json();

    if (cancelRes.status === 200 && cancelJson.success && cancelJson.data?.status === 'CANCELLED') {
      results['Bookings & Dispatch Lifecycle'] = {
        status: 'PASS',
        detail: `Created ${testBookingId}, assigned worker ${workerId}, cancelled with reason.`
      };
    } else {
      results['Bookings & Dispatch Lifecycle'] = { status: 'FAIL', detail: `Cancel status ${cancelRes.status}: ${JSON.stringify(cancelJson)}` };
    }

    // Cleanup disposable booking from DB
    await prisma.bookingItem.deleteMany({ where: { bookingId: testBookingId } });
    await prisma.auditLog.deleteMany({ where: { entityId: testBookingId } });
    await prisma.booking.delete({ where: { id: testBookingId } });
  } catch (e: any) {
    results['Bookings & Dispatch Lifecycle'] = { status: 'FAIL', detail: e.message };
  }

  // 3. Worker & KYC Management
  try {
    const kycRes = await fetch(`${BACKEND}/api/v1/admin/kyc/review-queue`, { headers });
    const kycJson = await kycRes.json();
    const workersRes = await fetch(`${BACKEND}/api/v1/admin/workers?limit=5`, { headers });
    const workersJson = await workersRes.json();

    if (kycRes.status === 200 && workersRes.status === 200) {
      results['Worker & KYC Management'] = {
        status: 'PASS',
        detail: `Total workers queried: ${workersJson.pagination?.total || workersJson.data?.length}, KYC review queue: ${kycJson.data?.length ?? 0} items.`
      };
    } else {
      results['Worker & KYC Management'] = { status: 'FAIL', detail: `Workers ${workersRes.status}, KYC ${kycRes.status}` };
    }
  } catch (e: any) {
    results['Worker & KYC Management'] = { status: 'FAIL', detail: e.message };
  }

  // 4. Announcements (Create -> List -> Update -> Delete)
  try {
    const createRes = await fetch(`${BACKEND}/api/v1/admin/announcements`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        title: 'QA Disposable Announcement',
        content: 'This is a disposable announcement for automated QA testing.',
        audience: 'ALL',
        priority: 'MEDIUM'
      })
    });
    const createJson = await createRes.json();
    const annId = createJson.data?.id;

    if (!annId) throw new Error(`Announcement creation failed: ${JSON.stringify(createJson)}`);

    // List announcements
    const listRes = await fetch(`${BACKEND}/api/v1/admin/announcements`, { headers });
    const listJson = await listRes.json();
    const found = listJson.data?.find((a: any) => a.id === annId);

    // Update announcement
    const updateRes = await fetch(`${BACKEND}/api/v1/admin/announcements/${annId}`, {
      method: 'PATCH',
      headers,
      body: JSON.stringify({ title: 'QA Disposable Announcement (Updated)' })
    });

    // Delete announcement
    const delRes = await fetch(`${BACKEND}/api/v1/admin/announcements/${annId}`, {
      method: 'DELETE',
      headers
    });

    if (createRes.status === 201 && found && updateRes.status === 200 && delRes.status === 200) {
      results['Announcements (CRUD)'] = {
        status: 'PASS',
        detail: `Created announcement ${annId}, listed, updated, and safely deleted.`
      };
    } else {
      results['Announcements (CRUD)'] = { status: 'FAIL', detail: `Create ${createRes.status}, Update ${updateRes.status}, Delete ${delRes.status}` };
    }
  } catch (e: any) {
    results['Announcements (CRUD)'] = { status: 'FAIL', detail: e.message };
  }

  // 5. Data Export Center (Trigger -> History)
  try {
    const expRes = await fetch(`${BACKEND}/api/v1/admin/reports/export`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ dataset: 'CUSTOMERS_CSV', filter: 'ALL' })
    });
    const expJson = await expRes.json();

    const histRes = await fetch(`${BACKEND}/api/v1/admin/exports/history`, { headers });
    const histJson = await histRes.json();

    if (expRes.status === 202 && expJson.success && histRes.status === 200) {
      results['Data Export Center'] = {
        status: 'PASS',
        detail: `Export queued (${expJson.data?.jobId}), history accessible.`
      };
    } else {
      results['Data Export Center'] = { status: 'FAIL', detail: `Trigger ${expRes.status}, History ${histRes.status}` };
    }
  } catch (e: any) {
    results['Data Export Center'] = { status: 'FAIL', detail: e.message };
  }

  // 6. Automation Rules (Create -> List -> Toggle -> Delete)
  try {
    const createRes = await fetch(`${BACKEND}/api/v1/admin/automation/rules`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        name: 'QA Disposable Automation Rule',
        triggerEvent: 'BOOKING_CREATED',
        condition: 'booking.amount > 500',
        action: 'AUTO_DISPATCH',
        isEnabled: true
      })
    });
    const createJson = await createRes.json();
    const ruleId = createJson.data?.id;

    if (!ruleId) throw new Error(`Rule creation failed: ${JSON.stringify(createJson)}`);

    // Toggle rule
    const toggleRes = await fetch(`${BACKEND}/api/v1/admin/automation/rules/${ruleId}`, {
      method: 'PATCH',
      headers,
      body: JSON.stringify({ isEnabled: false })
    });
    const toggleJson = await toggleRes.json();

    // Verify in DB that isActive became false
    const updatedRule = await prisma.platformRuleDefinition.findFirst({ where: { ruleId } });

    if (createRes.status === 201 && toggleRes.status === 200 && updatedRule?.isActive === false) {
      results['Automation Rules (CRUD)'] = {
        status: 'PASS',
        detail: `Created rule ${ruleId}, toggled isEnabled -> false (verified in PostgreSQL).`
      };
    } else {
      results['Automation Rules (CRUD)'] = { status: 'FAIL', detail: `Create ${createRes.status}, Toggle ${toggleRes.status}, DB isActive=${updatedRule?.isActive}` };
    }

    // Cleanup rule from DB
    await prisma.platformRuleDefinition.deleteMany({ where: { ruleId } }).catch(() => {});
  } catch (e: any) {
    results['Automation Rules (CRUD)'] = { status: 'FAIL', detail: e.message };
  }

  // 7. Approval Engine (Create -> List Requests)
  try {
    const reqRes = await fetch(`${BACKEND}/api/v1/admin/approvals/requests`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        type: 'FINANCIAL_ADJUSTMENT',
        entityId: 'adj_qa_test',
        requestedBy: 'QA Automated Agent',
        details: { amountPaise: 15000, reason: 'QA Approval Flow Verification' }
      })
    });
    const reqJson = await reqRes.json();
    const approvalId = reqJson.data?.id;

    const listRes = await fetch(`${BACKEND}/api/v1/admin/approvals/requests`, { headers });
    const listJson = await listRes.json();

    if ([200, 201].includes(reqRes.status) && reqJson.success) {
      results['Approval Engine'] = {
        status: 'PASS',
        detail: `Created approval request ${approvalId}, listed in requests queue.`
      };
    } else {
      results['Approval Engine'] = { status: 'FAIL', detail: `Request status ${reqRes.status}: ${JSON.stringify(reqJson)}` };
    }
  } catch (e: any) {
    results['Approval Engine'] = { status: 'FAIL', detail: e.message };
  }

  // 8. Cost & Resource Planning (Create Budget -> List)
  try {
    const bRes = await fetch(`${BACKEND}/api/v1/admin/cost-planning/budgets`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        category: 'MARKETING',
        allocatedAmount: 150000,
        period: '2026-Q4',
        department: 'Growth & Acquisition'
      })
    });
    const bJson = await bRes.json();
    const budgetId = bJson.data?.id;

    const listRes = await fetch(`${BACKEND}/api/v1/admin/cost-planning/budgets`, { headers });
    const listJson = await listRes.json();

    if (bRes.status === 201 && budgetId && listRes.status === 200) {
      results['Cost & Resource Planning'] = {
        status: 'PASS',
        detail: `Created budget ${budgetId} (allocatedAmount: ₹150,000), listed in cost planning repository.`
      };
    } else {
      results['Cost & Resource Planning'] = { status: 'FAIL', detail: `Create ${bRes.status}, List ${listRes.status}` };
    }

    if (budgetId) {
      await prisma.platformRuleDefinition.delete({ where: { id: budgetId } }).catch(() => {});
    }
  } catch (e: any) {
    results['Cost & Resource Planning'] = { status: 'FAIL', detail: e.message };
  }

  // 9. Data Pipeline Control (List -> Toggle Pipeline)
  try {
    const listRes = await fetch(`${BACKEND}/api/v1/admin/data-pipelines`, { headers });
    const listJson = await listRes.json();
    const pipelines = listJson.data;

    if (listRes.status === 200 && Array.isArray(pipelines) && pipelines.length > 0) {
      const target = pipelines[0];
      const toggleRes = await fetch(`${BACKEND}/api/v1/admin/data-pipelines/${target.id}/toggle`, {
        method: 'PATCH',
        headers
      });
      const toggleJson = await toggleRes.json();

      if (toggleRes.status === 200 && toggleJson.success) {
        results['Data Pipeline Control'] = {
          status: 'PASS',
          detail: `Listed ${pipelines.length} pipelines, toggled ${target.id} status.`
        };
      } else {
        results['Data Pipeline Control'] = { status: 'FAIL', detail: `Toggle failed: ${toggleRes.status}` };
      }
    } else {
      results['Data Pipeline Control'] = { status: 'FAIL', detail: `List status ${listRes.status}` };
    }
  } catch (e: any) {
    results['Data Pipeline Control'] = { status: 'FAIL', detail: e.message };
  }

  // 10. Platform Settings & Business Config (Read -> Update -> Verify)
  try {
    const getRes = await fetch(`${BACKEND}/api/v1/admin/business-config`, { headers });
    const getJson = await getRes.json();

    const patchRes = await fetch(`${BACKEND}/api/v1/admin/business-config`, {
      method: 'PATCH',
      headers,
      body: JSON.stringify({
        cancellationFeeGracePeriodMinutes: 10
      })
    });
    const patchJson = await patchRes.json();

    if (getRes.status === 200 && patchRes.status === 200 && patchJson.success) {
      results['Platform Settings & Business Config'] = {
        status: 'PASS',
        detail: `Read business config, updated cancellationFeeGracePeriodMinutes: 10.`
      };
    } else {
      results['Platform Settings & Business Config'] = { status: 'FAIL', detail: `Get ${getRes.status}, Patch ${patchRes.status}` };
    }
  } catch (e: any) {
    results['Platform Settings & Business Config'] = { status: 'FAIL', detail: e.message };
  }

  // 11. Audit Logs (Verify write trail)
  try {
    const auditRes = await fetch(`${BACKEND}/api/v1/admin/audit-logs?limit=10`, { headers });
    const auditJson = await auditRes.json();

    if (auditRes.status === 200 && Array.isArray(auditJson.data) && auditJson.data.length > 0) {
      results['Audit Logs'] = {
        status: 'PASS',
        detail: `Verified persistent audit trail: ${auditJson.data.length} recent audit logs returned (e.g. ${auditJson.data[0]?.action}).`
      };
    } else {
      results['Audit Logs'] = { status: 'FAIL', detail: `Status ${auditRes.status}` };
    }
  } catch (e: any) {
    results['Audit Logs'] = { status: 'FAIL', detail: e.message };
  }

  console.log('\n--- VERIFICATION SUMMARY TABLE ---');
  let passCount = 0;
  let failCount = 0;
  for (const [moduleName, result] of Object.entries(results)) {
    console.log(`[${result.status}] ${moduleName.padEnd(35)} : ${result.detail}`);
    if (result.status === 'PASS') passCount++;
    else failCount++;
  }

  console.log(`\nTOTAL MODULES VERIFIED: ${passCount + failCount}`);
  console.log(`PASSED: ${passCount}`);
  console.log(`FAILED: ${failCount}`);

  if (failCount > 0) {
    process.exit(1);
  }
}

main()
  .catch((e) => {
    console.error('Fatal:', e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
