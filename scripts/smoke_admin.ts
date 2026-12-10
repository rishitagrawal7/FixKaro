/**
 * End-to-end HTTP smoke test for Admin API Foundation (Batch 0)
 * Uses real HTTP dev login as SUPER_ADMIN (+919109048346) then calls
 * core Foundation and batch endpoints, validating the exact shape.
 */
const axios = {
  async get(url: string, opts?: any) {
    const res = await fetch(url, { headers: opts?.headers });
    if (opts?.validateStatus && !opts.validateStatus(res.status)) {
      const body = await res.text();
      const err: any = new Error(`GET ${url} failed status validation: ${res.status}`);
      err.response = { status: res.status, data: body };
      throw err;
    }
    if (!opts?.validateStatus && !res.ok && res.status !== 304) {
      const body = await res.text();
      const err: any = new Error(`GET ${url} failed with ${res.status}: ${body}`);
      err.response = { status: res.status, data: body };
      throw err;
    }
    const contentType = res.headers.get('content-type') || '';
    const data = contentType.includes('application/json') ? await res.json() : await res.text();
    return { status: res.status, data, headers: Object.fromEntries(res.headers.entries()) };
  },
  async post(url: string, body?: any, opts?: any) {
    const res = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', ...(opts?.headers || {}) },
      body: JSON.stringify(body),
    });
    if (opts?.validateStatus && !opts.validateStatus(res.status)) {
      const b = await res.text();
      const err: any = new Error(`POST ${url} failed status validation: ${res.status}`);
      err.response = { status: res.status, data: b };
      throw err;
    }
    if (!opts?.validateStatus && !res.ok) {
      const b = await res.text();
      const err: any = new Error(`POST ${url} failed with ${res.status}: ${b}`);
      err.response = { status: res.status, data: b };
      throw err;
    }
    const contentType = res.headers.get('content-type') || '';
    const data = contentType.includes('application/json') ? await res.json() : await res.text();
    return { status: res.status, data, headers: Object.fromEntries(res.headers.entries()) };
  },
  async delete(url: string, opts?: any) {
    const res = await fetch(url, {
      method: 'DELETE',
      headers: opts?.headers || {},
    });
    if (!res.ok) {
      const b = await res.text();
      const err: any = new Error(`DELETE ${url} failed with ${res.status}: ${b}`);
      err.response = { status: res.status, data: b };
      throw err;
    }
    const contentType = res.headers.get('content-type') || '';
    const data = contentType.includes('application/json') ? await res.json() : await res.text();
    return { status: res.status, data, headers: Object.fromEntries(res.headers.entries()) };
  }
};

const BASE_URL = process.env.API_BASE_URL || 'http://localhost:3000';
const SUPER_ADMIN_PHONE = '+919109048346';

async function runSmokeTest() {
  console.log(`Starting Admin Smoke Test on ${BASE_URL}...`);

  // 1. Request OTP
  console.log('1. Requesting OTP for Super Admin...');
  const reqOtpRes = await axios.post(`${BASE_URL}/api/v1/auth/request-otp`, {
    phone: SUPER_ADMIN_PHONE,
  });
  if (!reqOtpRes.data.success) {
    throw new Error(`Failed to request OTP: ${JSON.stringify(reqOtpRes.data)}`);
  }

  // 2. Fetch fresh OTP via /dev/otp
  console.log('2. Fetching dev OTP...');
  const devOtpRes = await axios.get(`${BASE_URL}/dev/otp?phone=${encodeURIComponent(SUPER_ADMIN_PHONE)}`);
  const otp = devOtpRes.data.otp || devOtpRes.data.data?.otp;
  if (!otp) {
    throw new Error('No OTP returned from /dev/otp');
  }

  // 3. Verify OTP
  console.log('3. Verifying OTP...');
  const verifyRes = await axios.post(`${BASE_URL}/api/v1/auth/verify-otp`, {
    phone: SUPER_ADMIN_PHONE,
    otp,
  });
  const token = verifyRes.data.data?.tokens?.accessToken || verifyRes.data.data?.accessToken;
  if (!token) {
    throw new Error(`No access token returned: ${JSON.stringify(verifyRes.data)}`);
  }
  const headers = { Authorization: `Bearer ${token}` };

  // 4. Call /api/v1/admin/me
  console.log('4. Calling /api/v1/admin/me...');
  const meRes = await axios.get(`${BASE_URL}/api/v1/admin/me`, { headers });
  console.log('Admin Me:', meRes.data.data?.role, 'isSuperAdmin:', meRes.data.data?.isSuperAdmin);

  // 5. Test Settings Store Draft
  console.log('5. Testing B0 Settings Store: Draft setting...');
  const draftRes = await axios.post(`${BASE_URL}/api/v1/admin/settings-store/draft`, {
    namespace: 'smoke_test',
    key: 'test_toggle',
    draftValue: { enabled: true, rateLimit: 50 },
    description: 'Smoke test setting',
    reason: 'Automated smoke test run',
  }, { headers });

  const settingId = draftRes.data.data?.id;
  if (!settingId) {
    throw new Error('Failed to create draft setting');
  }

  // 6. Publish setting
  console.log('6. Testing B0 Settings Store: Publish setting...');
  const pubRes = await axios.post(`${BASE_URL}/api/v1/admin/settings-store/${settingId}/publish`, {
    reason: 'Publishing smoke test setting',
  }, { headers });
  if (pubRes.data.data?.version < 2) {
    throw new Error('Published version was not incremented');
  }

  // 7. Get History
  console.log('7. Testing B0 Settings Store: History...');
  const histRes = await axios.get(`${BASE_URL}/api/v1/admin/settings-store/${settingId}/history`, { headers });
  if (!Array.isArray(histRes.data.data) || histRes.data.data.length < 2) {
    throw new Error('History did not contain draft and publish records');
  }

  // 8. B1 App Control Plane: Public GET
  console.log('8. Testing B1 Public App Config endpoint...');
  const pubAppConfig = await axios.get(`${BASE_URL}/api/v1/app-config/customer_app`);
  if (!pubAppConfig.data.success || !(pubAppConfig.data.data?.config || pubAppConfig.data.data?.publishedConfig)) {
    throw new Error('Public app config response invalid');
  }
  const etag = pubAppConfig.headers['etag'];

  // Test 304 Not Modified
  const notModRes = await axios.get(`${BASE_URL}/api/v1/app-config/customer_app`, {
    headers: { 'if-none-match': etag },
    validateStatus: (s) => s === 304,
  });
  if (notModRes.status !== 304) {
    throw new Error(`Expected 304 with ETag, got ${notModRes.status}`);
  }

  // 9. B1 App Control Plane: Admin endpoints
  console.log('9. Testing B1 Admin App Config endpoints...');
  const listConfigs = await axios.get(`${BASE_URL}/api/v1/admin/app-configs`, { headers });
  if (!Array.isArray(listConfigs.data.data)) {
    throw new Error('Admin list app configs response is not an array');
  }

  const saveDraft = await axios.post(`${BASE_URL}/api/v1/admin/app-configs/CUSTOMER_APP/draft`, {
    draftConfig: { minAppVersion: '2.0.0', forceUpdate: false },
    reason: 'Smoke test draft update',
  }, { headers });
  if (!saveDraft.data.success) {
    throw new Error('Failed to save B1 draft config');
  }

  const publishConfig = await axios.post(`${BASE_URL}/api/v1/admin/app-configs/CUSTOMER_APP/publish`, {
    reason: 'Smoke test publish config',
  }, { headers });
  if (!publishConfig.data.success || publishConfig.data.data?.version < 1) {
    throw new Error('Failed to publish B1 config');
  }

  console.log('✅ Admin Smoke Test (B0 + B1) Passed Successfully!');

  // 10. B2 Catalog & Pricing: Public Quote Preview
  console.log('10. Testing B2 Public Price Quote endpoint...');
  const publicQuote = await axios.post(`${BASE_URL}/api/v1/pricing/quote`, {
    serviceId: '00000000-0000-4000-a000-000000000001', // may return 400 if service not in test DB
  }).catch(e => e.response || e);
  // Public route must NOT return 401
  if (publicQuote?.status === 401) {
    throw new Error('B2 price quote endpoint returned 401 — should be public');
  }

  // 11. B2 Catalog: Services list
  console.log('11. Testing B2 Admin Services Catalog...');
  const servicesList = await axios.get(`${BASE_URL}/api/v1/admin/catalog/services`, { headers });
  if (!Array.isArray(servicesList.data.data)) {
    throw new Error('B2 services list response.data is not an array');
  }

  // 12. B2 Surge Rules
  console.log('12. Testing B2 Pricing Surge Rules...');
  const surgeRules = await axios.get(`${BASE_URL}/api/v1/admin/pricing/surge-rules`, { headers });
  if (!Array.isArray(surgeRules.data.data)) {
    throw new Error('B2 surge rules response.data is not an array');
  }

  // 13. B2 CSV Export
  console.log('13. Testing B2 Services CSV Export...');
  const csvExport = await axios.get(`${BASE_URL}/api/v1/admin/catalog/services/export`, { headers });
  if (!csvExport.headers['content-type']?.includes('text/csv')) {
    throw new Error('B2 CSV export did not return text/csv content type');
  }

  // 14. B3 Bookings Command Center
  console.log('14. Testing B3 Bookings Command Center list...');
  const bookingsRes = await axios.get(`${BASE_URL}/api/v1/admin/bookings-center?page=1&limit=10`, { headers });
  if (!Array.isArray(bookingsRes.data.data)) {
    throw new Error('B3 bookings list response.data is not an array');
  }

  console.log('15. Testing B3 Bookings CSV Export...');
  const bookingsCsv = await axios.get(`${BASE_URL}/api/v1/admin/bookings-center/export`, { headers });
  if (!bookingsCsv.headers['content-type']?.includes('text/csv')) {
    throw new Error('B3 bookings CSV export did not return text/csv');
  }

  // 16. B4 Workers 360
  console.log('16. Testing B4 Workers 360 list...');
  const workersRes = await axios.get(`${BASE_URL}/api/v1/admin/workers-360?page=1&limit=10`, { headers });
  if (!Array.isArray(workersRes.data.data)) {
    throw new Error('B4 workers list response.data is not an array');
  }

  console.log('17. Testing B4 Worker App Controls...');
  const appControlsRes = await axios.get(`${BASE_URL}/api/v1/admin/workers-360/app-controls`, { headers });
  if (!appControlsRes.data.data?.dispatchRadiusKm) {
    throw new Error('B4 worker app controls invalid');
  }

  console.log('18. Testing B4 Workers CSV Export...');
  const workersCsv = await axios.get(`${BASE_URL}/api/v1/admin/workers-360/export`, { headers });
  if (!workersCsv.headers['content-type']?.includes('text/csv')) {
    throw new Error('B4 workers CSV export did not return text/csv');
  }

  // 19. B5 Customers 360
  console.log('19. Testing B5 Customers 360 list...');
  const customers360Res = await axios.get(`${BASE_URL}/api/v1/admin/customers-360?page=1&limit=10`, { headers });
  if (!Array.isArray(customers360Res.data.data)) {
    throw new Error('B5 customers list response.data is not an array');
  }

  console.log('20. Testing B5 Customers 360 CSV Export...');
  const customersCsv = await axios.get(`${BASE_URL}/api/v1/admin/customers-360/export`, { headers });
  if (!customersCsv.headers['content-type']?.includes('text/csv')) {
    throw new Error('B5 customers CSV export did not return text/csv');
  }

  // 21. B6 Money Hub Commissions
  console.log('21. Testing B6 Money Hub Commissions...');
  const commissionsRes = await axios.get(`${BASE_URL}/api/v1/admin/money-hub/commissions`, { headers });
  if (!Array.isArray(commissionsRes.data.data)) {
    throw new Error('B6 commissions response.data is not an array');
  }

  // 22. B6 Payout Batches
  console.log('22. Testing B6 Payout Batches...');
  const payoutBatchesRes = await axios.get(`${BASE_URL}/api/v1/admin/money-hub/payout-batches`, { headers });
  if (!Array.isArray(payoutBatchesRes.data.data)) {
    throw new Error('B6 payout batches response.data is not an array');
  }

  // 23. B6 Daily P&L
  console.log('23. Testing B6 Daily P&L...');
  const pnlRes = await axios.get(`${BASE_URL}/api/v1/admin/money-hub/pnl`, { headers });
  if (pnlRes.data.data?.grossRevenuePaise === undefined) {
    throw new Error('B6 PnL data invalid');
  }

  // 24. B6 Money Hub CSV Export
  console.log('24. Testing B6 Financial CSV Export...');
  const moneyHubCsv = await axios.get(`${BASE_URL}/api/v1/admin/money-hub/export`, { headers });
  if (!moneyHubCsv.headers['content-type']?.includes('text/csv')) {
    throw new Error('B6 financial export did not return text/csv');
  }

  // 25. B7 Support Tickets
  console.log('25. Testing B7 Support Tickets list...');
  const ticketsRes = await axios.get(`${BASE_URL}/api/v1/admin/support-safety/tickets`, { headers });
  if (!Array.isArray(ticketsRes.data.data)) {
    throw new Error('B7 tickets response.data is not an array');
  }

  // 26. B7 SOS Incidents
  console.log('26. Testing B7 SOS Incidents list...');
  const sosRes = await axios.get(`${BASE_URL}/api/v1/admin/support-safety/sos-incidents`, { headers });
  if (!Array.isArray(sosRes.data.data)) {
    throw new Error('B7 SOS incidents response.data is not an array');
  }

  // 27. B7 Disputes
  console.log('27. Testing B7 Disputes list...');
  const disputesRes = await axios.get(`${BASE_URL}/api/v1/admin/support-safety/disputes`, { headers });
  if (!Array.isArray(disputesRes.data.data)) {
    throw new Error('B7 disputes response.data is not an array');
  }

  // 28. B7 Support & Safety CSV Export
  console.log('28. Testing B7 Support CSV Export...');
  const supportCsv = await axios.get(`${BASE_URL}/api/v1/admin/support-safety/export`, { headers });
  if (!supportCsv.headers['content-type']?.includes('text/csv')) {
    throw new Error('B7 support export did not return text/csv');
  }

  // 29. B8 Broadcast Campaigns list
  console.log('29. Testing B8 Broadcast Campaigns list...');
  const campaignsRes = await axios.get(`${BASE_URL}/api/v1/admin/communications/campaigns`, { headers });
  if (!Array.isArray(campaignsRes.data.data)) {
    throw new Error('B8 campaigns response.data is not an array');
  }

  // 30. B8 Create Campaign
  console.log('30. Testing B8 Create Campaign...');
  const createCampRes = await axios.post(
    `${BASE_URL}/api/v1/admin/communications/campaigns`,
    {
      name: 'Smoke Test Campaign',
      title: 'Smoke Test Title',
      targetAudience: 'CUSTOMERS',
      channels: ['SMS'],
      messageBody: 'Hello from automated smoke test',
      reason: 'Automated smoke test validation',
    },
    { headers }
  );
  if (!createCampRes.data.data?.id) {
    throw new Error('B8 create campaign failed');
  }

  // 31. B8 Test-send communication
  console.log('31. Testing B8 Test-Send...');
  const testSendRes = await axios.post(
    `${BASE_URL}/api/v1/admin/communications/test-send`,
    {
      channel: 'SMS',
      recipient: '+919999988888',
      messageBody: 'Test-send probe',
      reason: 'Smoke test verification',
    },
    { headers }
  );
  if (testSendRes.data.data?.status !== 'SENT' && testSendRes.data.data?.status !== 'DELIVERED') {
    throw new Error('B8 test-send did not return SENT');
  }

  // 32. B8 Delivery Logs
  console.log('32. Testing B8 Delivery Logs...');
  const logsRes = await axios.get(`${BASE_URL}/api/v1/admin/communications/delivery-logs`, { headers });
  if (!Array.isArray(logsRes.data.data)) {
    throw new Error('B8 delivery logs response.data is not an array');
  }

  // 33. B8 Providers config
  console.log('33. Testing B8 Providers config...');
  const providersRes = await axios.get(`${BASE_URL}/api/v1/admin/communications/providers`, { headers });
  if (!Array.isArray(providersRes.data.data)) {
    throw new Error('B8 providers response.data is not an array');
  }

  // 34. B8 Communications CSV Export
  console.log('34. Testing B8 Communications CSV Export...');
  const commCsv = await axios.get(`${BASE_URL}/api/v1/admin/communications/export`, { headers });
  if (!commCsv.headers['content-type']?.includes('text/csv')) {
    throw new Error('B8 communications export did not return text/csv');
  }

  // 35. B9 Governance Roles list
  console.log('35. Testing B9 Governance Roles list...');
  const rolesRes = await axios.get(`${BASE_URL}/api/v1/admin/governance/roles`, { headers });
  if (!Array.isArray(rolesRes.data.data)) {
    throw new Error('B9 roles response.data is not an array');
  }

  // 36. B9 Sessions list
  console.log('36. Testing B9 Sessions list...');
  const sessionsRes = await axios.get(`${BASE_URL}/api/v1/admin/governance/sessions`, { headers });
  if (!Array.isArray(sessionsRes.data.data)) {
    throw new Error('B9 sessions response.data is not an array');
  }

  // 37. B9 Login History
  console.log('37. Testing B9 Login History...');
  const loginHistRes = await axios.get(`${BASE_URL}/api/v1/admin/governance/login-history`, { headers });
  if (!Array.isArray(loginHistRes.data.data)) {
    throw new Error('B9 login history response.data is not an array');
  }

  // 38. B9 Approvals Inbox list
  console.log('38. Testing B9 Approvals Inbox list...');
  const approvalsRes = await axios.get(`${BASE_URL}/api/v1/admin/governance/approvals`, { headers });
  if (!Array.isArray(approvalsRes.data.data)) {
    throw new Error('B9 approvals response.data is not an array');
  }

  // 39. B9 Create and Review Approval
  console.log('39. Testing B9 Create and Review Approval...');
  const createApprovalRes = await axios.post(
    `${BASE_URL}/api/v1/admin/governance/approvals`,
    {
      module: 'pricing',
      action: 'surge_override',
      payload: { multiplier: 1.5 },
    },
    { headers }
  );
  const approvalId = createApprovalRes.data.data?.id;
  if (!approvalId) {
    throw new Error('B9 approval creation failed');
  }
  const reviewRes = await axios.post(
    `${BASE_URL}/api/v1/admin/governance/approvals/${approvalId}/review`,
    { decision: 'APPROVED', note: 'Verified by superadmin' },
    { headers }
  );
  if (reviewRes.data.data?.status !== 'APPROVED') {
    throw new Error('B9 review approval did not set status to APPROVED');
  }

  // 40. B9 TOTP Status
  console.log('40. Testing B9 TOTP Status...');
  const totpRes = await axios.get(`${BASE_URL}/api/v1/admin/governance/totp/status`, { headers });
  if (typeof totpRes.data.data?.isEnabled !== 'boolean') {
    throw new Error('B9 TOTP status invalid');
  }

  // 41. B9 Production Checklist
  console.log('41. Testing B9 Production Checklist...');
  const checklistRes = await axios.get(`${BASE_URL}/api/v1/admin/governance/production-checklist`, { headers });
  if (!Array.isArray(checklistRes.data.data?.checklist)) {
    throw new Error('B9 production checklist invalid');
  }

  // 42. B9 Governance CSV Export
  console.log('42. Testing B9 Governance CSV Export...');
  const govCsv = await axios.get(`${BASE_URL}/api/v1/admin/governance/export?type=approvals`, { headers });
  if (!govCsv.headers['content-type']?.includes('text/csv')) {
    throw new Error('B9 governance export did not return text/csv');
  }

  // 43. B10 Analytics Dashboard KPIs
  console.log('43. Testing B10 Dashboard KPIs...');
  const kpiRes = await axios.get(`${BASE_URL}/api/v1/admin/analytics/dashboard-kpis`, { headers });
  if (typeof kpiRes.data.data?.todayBookings !== 'number' || !Array.isArray(kpiRes.data.data?.drillDown?.byStatus)) {
    throw new Error('B10 dashboard KPIs response invalid');
  }

  // 44. B10 Analytics Funnel
  console.log('44. Testing B10 Funnel...');
  const funnelRes = await axios.get(`${BASE_URL}/api/v1/admin/analytics/funnel`, { headers });
  if (!Array.isArray(funnelRes.data.data?.stages)) {
    throw new Error('B10 funnel response invalid');
  }

  // 45. B10 Analytics Cancellation Reasons
  console.log('45. Testing B10 Cancellation Reasons...');
  const cancelRes = await axios.get(`${BASE_URL}/api/v1/admin/analytics/cancellation-reasons`, { headers });
  if (!Array.isArray(cancelRes.data.data?.reasons)) {
    throw new Error('B10 cancellation reasons response invalid');
  }

  // 46. B10 Analytics Worker Utilization
  console.log('46. Testing B10 Worker Utilization...');
  const utilRes = await axios.get(`${BASE_URL}/api/v1/admin/analytics/worker-utilization`, { headers });
  if (typeof utilRes.data.data?.utilizationRatePercent !== 'number') {
    throw new Error('B10 worker utilization response invalid');
  }

  // 47. B10 Analytics Repeat Customer Rate
  console.log('47. Testing B10 Repeat Rate...');
  const repeatRes = await axios.get(`${BASE_URL}/api/v1/admin/analytics/repeat-rate`, { headers });
  if (typeof repeatRes.data.data?.repeatRatePercent !== 'number') {
    throw new Error('B10 repeat rate response invalid');
  }

  // 48. B10 Analytics Margin Analysis
  console.log('48. Testing B10 Margin Analysis...');
  const marginRes = await axios.get(`${BASE_URL}/api/v1/admin/analytics/margin-analysis`, { headers });
  if (!Array.isArray(marginRes.data.data?.byArea) || !Array.isArray(marginRes.data.data?.byService)) {
    throw new Error('B10 margin analysis response invalid');
  }

  // 49. B10 Analytics Saved Reports CRUD
  console.log('49. Testing B10 Saved Reports CRUD...');
  const createReportRes = await axios.post(
    `${BASE_URL}/api/v1/admin/analytics/saved-reports`,
    {
      name: 'Smoke Test Margin Report',
      type: 'MARGIN',
      schedule: 'WEEKLY',
    },
    { headers }
  );
  const repId = createReportRes.data.data?.id;
  if (!repId) {
    throw new Error('B10 create saved report failed');
  }
  const listReportsRes = await axios.get(`${BASE_URL}/api/v1/admin/analytics/saved-reports`, { headers });
  if (!Array.isArray(listReportsRes.data.data) || !listReportsRes.data.data.some((r: any) => r.id === repId)) {
    throw new Error('B10 saved reports list missing created item');
  }
  await axios.delete(`${BASE_URL}/api/v1/admin/analytics/saved-reports/${repId}`, { headers });

  // 50. B10 Analytics CSV Export
  console.log('50. Testing B10 Analytics CSV Export...');
  const analyticsCsv = await axios.get(`${BASE_URL}/api/v1/admin/analytics/export?type=margin`, { headers });
  if (!analyticsCsv.headers['content-type']?.includes('text/csv')) {
    throw new Error('B10 analytics export did not return text/csv');
  }

  console.log('✅ Admin Smoke Test (B0 + B1 + B2 + B3 + B4 + B5 + B6 + B7 + B8 + B9 + B10) Passed Successfully!');


}

runSmokeTest().catch(err => {
  console.error('❌ Smoke Test Failed:', err.response?.data || err.message);
  process.exit(1);
});
