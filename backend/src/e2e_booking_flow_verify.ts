import { PrismaClient, UserRole, BookingStatus, VerificationStatus } from '@prisma/client';
import { signJwt } from './utils/crypto.js';
import { getEnv } from './config/env.js';

async function runE2EBookingFlow() {
  const prisma = new PrismaClient();
  await prisma.$connect();
  const env = getEnv();
  const baseUrl = 'http://localhost:3000';

  console.log('=== FIXKARO E2E BOOKING FLOW VERIFICATION ===');

  // 1. Prepare test category, service, service area
  const cat = await prisma.serviceCategory.upsert({
    where: { slug: 'e2e-plumbing-test' },
    update: {},
    create: {
      name: 'E2E Plumbing',
      slug: 'e2e-plumbing-test',
      description: 'E2E Test Category'
    }
  });

  let service = await prisma.service.findFirst({
    where: { categoryId: cat.id }
  });
  if (!service) {
    service = await prisma.service.create({
      data: {
        categoryId: cat.id,
        title: 'Tap Leakage Fix E2E',
        basePricePaise: BigInt(19900),
        taxRateBasisPoints: 1800,
        durationMinutes: 30,
        isActive: true
      }
    });
  }

  await prisma.serviceArea.upsert({
    where: { pincode: '560002' },
    update: { isServiceable: true },
    create: {
      cityName: 'Bangalore',
      pincode: '560002',
      isServiceable: true
    }
  });

  // 2. Prepare Customer User & Address
  const customerUser = await prisma.user.create({
    data: {
      phone: `+9191${Date.now().toString().slice(-8)}`,
      role: UserRole.CUSTOMER,
      customerProfile: {
        create: {
          fullName: 'E2E Test Customer',
          referralCode: `E2EC${Math.floor(100000 + Math.random() * 900000)}`
        }
      }
    },
    include: { customerProfile: true }
  });

  const customerAddress = await prisma.address.create({
    data: {
      customerId: customerUser.customerProfile!.id,
      houseFlat: 'Apt 4B',
      streetArea: 'Koramangala 5th Block',
      pincode: '560002',
      city: 'Bangalore'
    }
  });

  // 3. Prepare Worker User
  const workerUser = await prisma.user.create({
    data: {
      phone: `+9192${Date.now().toString().slice(-8)}`,
      role: UserRole.WORKER,
      workerProfile: {
        create: {
          fullName: 'E2E Pro Technician',
          verificationStatus: VerificationStatus.VERIFIED,
          isOnline: true
        }
      }
    },
    include: { workerProfile: true }
  });

  // 4. Prepare Admin User
  const adminUser = await prisma.user.create({
    data: {
      phone: `+9193${Date.now().toString().slice(-8)}`,
      role: UserRole.ADMIN,
      adminUser: {
        create: {
          fullName: 'E2E Dispatch Admin',
          department: 'Operations'
        }
      }
    },
    include: { adminUser: true }
  });

  const customerToken = signJwt({ userId: customerUser.id, role: UserRole.CUSTOMER }, env.JWT_SECRET);
  const workerToken = signJwt({ userId: workerUser.id, role: UserRole.WORKER }, env.JWT_SECRET);
  const adminToken = signJwt({ userId: adminUser.id, role: UserRole.ADMIN }, env.JWT_SECRET);

  console.log(`[SETUP] Customer ID: ${customerUser.id}`);
  console.log(`[SETUP] Worker Profile ID: ${workerUser.workerProfile!.id}`);
  console.log(`[SETUP] Admin ID: ${adminUser.id}`);

  // Helper fetch function
  async function apiCall(method: string, path: string, token: string, body?: any) {
    const res = await fetch(`${baseUrl}${path}`, {
      method,
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${token}`
      },
      body: body ? JSON.stringify(body) : undefined
    });
    const text = await res.text();
    let json: any = null;
    try {
      json = JSON.parse(text);
    } catch {
      json = { raw: text };
    }
    return { status: res.status, data: json };
  }

  // STEP 1: Customer creates booking
  const scheduledTime = new Date(Date.now() + 3600 * 1000).toISOString();
  console.log('\n--- Step 1: Customer Creates Booking ---');
  const createRes = await apiCall('POST', '/api/v1/bookings', customerToken, {
    items: [{ serviceId: service.id, quantity: 1 }],
    addressId: customerAddress.id,
    scheduledStartTime: scheduledTime
  });

  console.log(`Customer Create Status: HTTP ${createRes.status}`);
  if (createRes.status !== 201 && createRes.status !== 200) {
    console.error('Create booking failed:', JSON.stringify(createRes.data));
    process.exit(1);
  }
  const bookingId = createRes.data.data.id;
  const bookingRef = createRes.data.data.bookingReference;
  console.log(`Booking created: ID = ${bookingId}, Ref = ${bookingRef}, Status = ${createRes.data.data.status}`);

  // Ensure booking is in CONFIRMED state for assignment (simulates completed checkout/cash on delivery/advance)
  let currentBooking = await prisma.booking.findUnique({ where: { id: bookingId } });
  if (currentBooking?.status === BookingStatus.CREATED || currentBooking?.status === BookingStatus.PENDING_PAYMENT) {
    await prisma.booking.update({
      where: { id: bookingId },
      data: { status: BookingStatus.CONFIRMED }
    });
    console.log('Transitioned booking to CONFIRMED for assignment');
  }

  // STEP 2: Admin Assigns Worker via Dispatch Board
  console.log('\n--- Step 2: Admin Assigns Worker ---');
  const assignRes = await apiCall('POST', '/api/v1/admin/dispatch/assign', adminToken, {
    bookingId,
    workerId: workerUser.workerProfile!.id,
    reason: 'E2E Automated Test Dispatch'
  });
  console.log(`Admin Dispatch Assign Status: HTTP ${assignRes.status}`);
  console.log(`Assign Response Message: ${assignRes.data.message || JSON.stringify(assignRes.data)}`);

  // STEP 3: Worker sets status to WORKER_EN_ROUTE
  console.log('\n--- Step 3: Worker En Route ---');
  const enRouteRes = await apiCall('PATCH', `/api/v1/worker/jobs/${bookingId}/status`, workerToken, {
    status: 'WORKER_EN_ROUTE'
  });
  console.log(`Worker En Route Status: HTTP ${enRouteRes.status}`);
  console.log(`Status after en route: ${enRouteRes.data?.data?.booking?.status || JSON.stringify(enRouteRes.data)}`);

  // STEP 4: Worker Reports Arrival
  console.log('\n--- Step 4: Worker Arrived ---');
  const arriveRes = await apiCall('POST', `/api/v1/worker/jobs/${bookingId}/arrive`, workerToken);
  console.log(`Worker Arrive Status: HTTP ${arriveRes.status}`);

  // Calculate start job OTP for step 5
  const rawRef = bookingRef.replaceAll(/\D/g, '');
  const startJobOtp = (rawRef.length >= 4 ? rawRef.slice(-4) : bookingId.replaceAll(/\D/g, '').slice(-4)).padEnd(4, '0').slice(0, 4);

  // STEP 5: Worker transitions to WORK_IN_PROGRESS
  console.log('\n--- Step 5: Worker Starts Job (WORK_IN_PROGRESS) ---');
  const inProgressRes = await apiCall('PATCH', `/api/v1/worker/jobs/${bookingId}/status`, workerToken, {
    status: 'WORK_IN_PROGRESS',
    startJobOtp
  });
  console.log(`Worker In Progress Status: HTTP ${inProgressRes.status}`);
  console.log(`Status after in progress: ${inProgressRes.data?.data?.booking?.status || JSON.stringify(inProgressRes.data)}`);

  // STEP 6: Worker Completes Job
  console.log('\n--- Step 6: Worker Completes Job ---');
  const completeRes = await apiCall('PATCH', `/api/v1/worker/jobs/${bookingId}/status`, workerToken, {
    status: 'COMPLETED'
  });
  console.log(`Worker Completed Status: HTTP ${completeRes.status}`);
  console.log(`Status after completion: ${completeRes.data?.data?.booking?.status || JSON.stringify(completeRes.data)}`);

  // STEP 7: Customer Views Booking and Verifies Status
  console.log('\n--- Step 7: Customer Verifies Booking ---');
  const customerViewRes = await apiCall('GET', `/api/v1/bookings/${bookingId}`, customerToken);
  console.log(`Customer View Status: HTTP ${customerViewRes.status}`);
  const finalStatus = customerViewRes.data?.data?.status;
  console.log(`Final Verified Customer View Status: ${finalStatus}`);

  // Verify in Database directly
  const dbBooking = await prisma.booking.findUnique({ where: { id: bookingId } });
  console.log(`Database Confirmed Status: ${dbBooking?.status}`);

  if (dbBooking?.status === BookingStatus.COMPLETED && customerViewRes.status === 200) {
    console.log('\n>>> E2E BOOKING LIFECYCLE VERIFICATION PASSED SUCCESSFULLY! <<<');
  } else {
    console.error('\n>>> E2E BOOKING LIFECYCLE FAILED! <<<');
    process.exit(1);
  }

  await prisma.$disconnect();
}

runE2EBookingFlow().catch((err) => {
  console.error('Fatal error in E2E script:', err);
  process.exit(1);
});
