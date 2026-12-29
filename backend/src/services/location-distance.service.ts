import { PrismaClient, VerificationStatus, BookingStatus } from '@prisma/client';

export interface LocationCoordinates {
  latitude: number;
  longitude: number;
}

export interface WorkerLocationEligibilityResult {
  eligible: boolean;
  distanceKm: number | null;
  serviceAreaMatched: boolean;
  reason?: string;
}

export interface ServiceabilityCheckResult {
  serviceable: boolean;
  pincode?: string;
  cityName?: string;
  activeWorkersCount: number;
  message?: string;
}

export interface WorkerEtaResult {
  estimatedMinutes: number | null;
  distanceKm: number | null;
  calculatedAt: string;
  source: 'HAVERSINE_URBAN_SPEED' | 'LOCATION_UNAVAILABLE';
  confidence: 'HIGH' | 'MEDIUM' | 'LOW';
}

export type JobExecutionProgress =
  | 'NOT_STARTED'
  | 'IN_PROGRESS'
  | 'READY_FOR_COMPLETION'
  | 'COMPLETED';

export interface WorkerArrivalInfo {
  hasArrived: boolean;
  arrivedAt: string | null;
  waitingPeriodMinutes: number;
  waitingExpiredAt: string | null;
  waitingExpired: boolean;
}

export interface BookingWorkerLocationStatusResult {
  bookingId: string;
  bookingReference: string;
  bookingStatus: BookingStatus;
  isAssigned: boolean;
  worker: {
    fullName: string;
    avatarUrl?: string | null;
    ratingAvg: number;
    totalJobs: number;
    isOnline: boolean;
  } | null;
  eta: WorkerEtaResult | null;
  lastKnownLocation: {
    latitude: number;
    longitude: number;
    accuracy?: number;
    heading?: number;
    speed?: number;
    updatedAt?: string;
    isStale?: boolean;
  } | null;
  workerLocation?: {
    latitude: number;
    longitude: number;
    accuracy?: number;
    heading?: number;
    speed?: number;
    updatedAt?: string;
    isStale?: boolean;
  } | null;
  lastUpdatedAt: string;
  workerArrival: WorkerArrivalInfo;
  executionProgress: JobExecutionProgress;
  customerConfirmedAt: string | null;
}

export interface PreBookingServiceabilityResult {
  serviceAvailable: boolean;
  eligibleWorkerCount: number;
  nearestWorkerDistanceKm: number | null;
  estimatedArrivalMinutes: number | null;
  reason?: string;
}

/**
 * Standard Haversine formula for calculating spherical distance between two points on Earth.
 * Returns straight-line distance in kilometers rounded to 2 decimal places.
 */
export function calculateHaversineDistanceKm(
  lat1: number,
  lon1: number,
  lat2: number,
  lon2: number
): number {
  if (
    lat1 < -90 || lat1 > 90 ||
    lat2 < -90 || lat2 > 90 ||
    lon1 < -180 || lon1 > 180 ||
    lon2 < -180 || lon2 > 180
  ) {
    throw new Error('Invalid coordinate range for Haversine distance calculation.');
  }

  const R = 6371.0; // Mean Earth radius in km
  const dLat = (lat2 - lat1) * (Math.PI / 180);
  const dLon = (lon2 - lon1) * (Math.PI / 180);

  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(lat1 * (Math.PI / 180)) *
      Math.cos(lat2 * (Math.PI / 180)) *
      Math.sin(dLon / 2) *
      Math.sin(dLon / 2);

  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  const distance = R * c;

  return Math.round(distance * 100) / 100;
}

/**
 * Calculates server-authoritative Worker ETA using a calibrated urban transit model
 * (25 km/h avg urban speed + 5 min dispatch/preparation buffer).
 */
export function calculateWorkerEta(distanceKm: number | null): WorkerEtaResult {
  const calculatedAt = new Date().toISOString();

  if (distanceKm == null || isNaN(distanceKm)) {
    return {
      estimatedMinutes: null,
      distanceKm: null,
      calculatedAt,
      source: 'LOCATION_UNAVAILABLE',
      confidence: 'LOW',
    };
  }

  if (distanceKm <= 0.05) {
    return {
      estimatedMinutes: 2,
      distanceKm: 0,
      calculatedAt,
      source: 'HAVERSINE_URBAN_SPEED',
      confidence: 'HIGH',
    };
  }

  // Transit time in minutes: (distanceKm / 25 km/h) * 60 min + 5 min buffer
  const transitMinutes = (distanceKm / 25.0) * 60.0;
  const estimatedMinutes = Math.max(3, Math.round(transitMinutes + 5.0));

  const confidence = distanceKm <= 15.0 ? 'HIGH' : distanceKm <= 35.0 ? 'MEDIUM' : 'LOW';

  return {
    estimatedMinutes,
    distanceKm,
    calculatedAt,
    source: 'HAVERSINE_URBAN_SPEED',
    confidence,
  };
}

/**
 * Evaluates whether a specific Worker is eligible to serve a given customer address / booking location.
 * Validates Worker verification, active service areas, and calculates distance if coordinates are present.
 */
export interface WorkerAreaContext {
  profile: Awaited<ReturnType<PrismaClient['workerProfile']['findUnique']>>;
  areas: Awaited<ReturnType<PrismaClient['workerServiceAreaRecord']['findMany']>>;
}

/** Everything checkWorkerLocationEligibility reads about one worker, for checking many jobs at once. */
export async function loadWorkerAreaContext(prisma: PrismaClient, workerUserId: string): Promise<WorkerAreaContext> {
  const [profile, areas] = await Promise.all([
    prisma.workerProfile.findUnique({ where: { userId: workerUserId } }),
    (prisma as any).workerServiceAreaRecord
      ? prisma.workerServiceAreaRecord.findMany({ where: { workerId: workerUserId, isActive: true } })
      : Promise.resolve([]),
  ]);
  return { profile, areas };
}

export async function checkWorkerLocationEligibility(
  prisma: PrismaClient,
  workerUserId: string,
  targetLocation: {
    pincode?: string | null;
    city?: string | null;
    latitude?: number | null;
    longitude?: number | null;
  },
  /** The worker's profile and active areas, when the caller checks many jobs for one worker:
   *  read once instead of twice per job (the job list was waiting on the pool for each). */
  preloaded?: WorkerAreaContext
): Promise<WorkerLocationEligibilityResult> {
  const profile = preloaded ? preloaded.profile : await prisma.workerProfile.findUnique({
    where: { userId: workerUserId },
  });

  if (!profile || profile.verificationStatus !== VerificationStatus.VERIFIED) {
    return {
      eligible: false,
      distanceKm: null,
      serviceAreaMatched: false,
      reason: 'WORKER_NOT_VERIFIED',
    };
  }

  // 1. Service Area check via active WorkerServiceAreaRecords
  const activeAreas = preloaded ? preloaded.areas : (prisma as any).workerServiceAreaRecord
    ? await prisma.workerServiceAreaRecord.findMany({
        where: {
          workerId: workerUserId,
          isActive: true,
        },
      })
    : [];

  let serviceAreaMatched = false;

  if (activeAreas.length > 0) {
    if (targetLocation.pincode) {
      const cleanTargetPin = targetLocation.pincode.trim();
      serviceAreaMatched = activeAreas.some(
        (a: any) => a.pincode.trim() === cleanTargetPin
      );
    } else if (targetLocation.city) {
      const cleanTargetCity = targetLocation.city.trim().toLowerCase();
      serviceAreaMatched = activeAreas.some(
        (a: any) => a.city.trim().toLowerCase() === cleanTargetCity
      );
    }

    if (!serviceAreaMatched) {
      return {
        eligible: false,
        distanceKm: null,
        serviceAreaMatched: false,
        reason: 'OUT_OF_WORKER_SERVICE_AREA',
      };
    }
  } else {
    // No service areas chosen yet: the worker's city, else their own pincode
    if (profile.city && targetLocation.city) {
      serviceAreaMatched =
        profile.city.trim().toLowerCase() === targetLocation.city.trim().toLowerCase();
    } else if (profile.pincode && targetLocation.pincode) {
      serviceAreaMatched = profile.pincode.trim() === targetLocation.pincode.trim();
    } else {
      // No areas, city or pincode: nowhere to match, so no job is theirs until they set one
      serviceAreaMatched = false;
    }

    if (!serviceAreaMatched) {
      return {
        eligible: false,
        distanceKm: null,
        serviceAreaMatched: false,
        reason: 'OUT_OF_WORKER_PROFILE_CITY',
      };
    }
  }

  // 2. Distance Calculation
  let distanceKm: number | null = null;
  if (
    targetLocation.latitude != null &&
    targetLocation.longitude != null &&
    profile.currentLat != null &&
    profile.currentLng != null
  ) {
    try {
      distanceKm = calculateHaversineDistanceKm(
        profile.currentLat,
        profile.currentLng,
        targetLocation.latitude,
        targetLocation.longitude
      );
    } catch (_) {
      distanceKm = null;
    }
  }

  return {
    eligible: true,
    distanceKm,
    serviceAreaMatched: true,
  };
}

/**
 * Checks general platform serviceability and active worker availability for a location.
 */
export async function checkLocationServiceability(
  prisma: PrismaClient,
  location: {
    pincode?: string | null;
    city?: string | null;
    latitude?: number | null;
    longitude?: number | null;
  }
): Promise<ServiceabilityCheckResult> {
  const cleanPin = location.pincode?.trim();

  let isServiceable = true;
  let cityName: string | undefined = location.city ?? undefined;

  if (cleanPin && (prisma as any).serviceArea) {
    const area = await prisma.serviceArea.findUnique({
      where: { pincode: cleanPin },
    });
    if (area) {
      isServiceable = area.isServiceable;
      cityName = area.cityName;
    }
  }

  if (!isServiceable) {
    return {
      serviceable: false,
      pincode: cleanPin,
      cityName,
      activeWorkersCount: 0,
      message: `PIN code ${cleanPin} is not currently serviceable.`,
    };
  }

  // Count active verified online workers covering this area
  const workers = await prisma.workerProfile.findMany({
    where: {
      isOnline: true,
      verificationStatus: VerificationStatus.VERIFIED,
      ...(cleanPin
        ? {
            user: {
              workerServiceAreas: {
                some: {
                  pincode: cleanPin,
                  isActive: true,
                },
              },
            },
          }
        : {}),
    },
  });

  return {
    serviceable: isServiceable,
    pincode: cleanPin,
    cityName,
    activeWorkersCount: workers.length,
    message: isServiceable ? 'Service is available in your area.' : 'Service unavailable in your area.',
  };
}

/**
 * Returns safe assigned-worker location, job status, and ETA for an authorized customer or assigned worker.
 */
export async function getBookingWorkerLocationAndEta(
  prisma: PrismaClient,
  bookingId: string,
  requestingUserId: string,
  userRole: string
): Promise<BookingWorkerLocationStatusResult> {
  const booking = await prisma.booking.findUnique({
    where: { id: bookingId },
    include: {
      address: true,
      customer: true,
    },
  });

  if (!booking) {
    throw new Error('BOOKING_NOT_FOUND');
  }

  // The booking's own worker; older bookings only have the assignment audit log
  let assignedWorkerUserId: string | null = null;
  if ((booking as any).workerId) {
    const assigned = await prisma.workerProfile.findUnique({ where: { id: (booking as any).workerId } });
    assignedWorkerUserId = assigned?.userId ?? null;
  }
  // A booking back in the queue is nobody's, whatever the old assignment records say
  const reopened = !(booking as any).workerId && ['CONFIRMED', 'ASSIGNING_WORKER'].includes(booking.status);
  if (!assignedWorkerUserId && !reopened && (prisma as any).auditLog) {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: bookingId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] },
      },
      orderBy: { createdAt: 'desc' },
    });

    if (assignmentLog) {
      assignedWorkerUserId = (assignmentLog.newState as any)?.workerUserId || assignmentLog.actorId || null;
    }
  }

  // Customer authorization check: Customer must own the booking
  const isCustomerOwner = booking.customer?.userId === requestingUserId;
  const isAssignedWorker = assignedWorkerUserId === requestingUserId;
  const isAdmin = userRole === 'ADMIN';

  if (!isCustomerOwner && !isAssignedWorker && !isAdmin) {
    throw new Error('FORBIDDEN');
  }

  const now = new Date().toISOString();
  const nowMs = Date.now();

  // ── Fetch AuditLog enrichment data ─────────────────────────────────────────
  let workerArrival: WorkerArrivalInfo = {
    hasArrived: false,
    arrivedAt: null,
    waitingPeriodMinutes: 15,
    waitingExpiredAt: null,
    waitingExpired: false,
  };
  let executionProgress: JobExecutionProgress = 'NOT_STARTED';
  let customerConfirmedAt: string | null = null;

  if ((prisma as any).auditLog) {
    const relevantLogs = await prisma.auditLog.findMany({
      where: {
        entityId: bookingId,
        action: {
          in: [
            'WORKER_ARRIVED',
            'WORKER_STARTED_JOB',
            'WORKER_READY_FOR_COMPLETION',
            'CUSTOMER_CONFIRMED_SERVICE',
          ],
        },
      },
      orderBy: { createdAt: 'asc' },
    });

    for (const log of relevantLogs) {
      // Arrival and progress of a professional who no longer holds the job are not this visit's
      if (log.action !== 'CUSTOMER_CONFIRMED_SERVICE' && (reopened || (log.actorId && assignedWorkerUserId && log.actorId !== assignedWorkerUserId))) continue;
      if (log.action === 'WORKER_ARRIVED') {
        const arrivedAt = log.createdAt.toISOString();
        const waitingMinutes = (log.newState as any)?.waitingPeriodMinutes ?? 15;
        const expiryMs = log.createdAt.getTime() + waitingMinutes * 60 * 1000;
        const waitingExpiredAt = new Date(expiryMs).toISOString();
        workerArrival = {
          hasArrived: true,
          arrivedAt,
          waitingPeriodMinutes: waitingMinutes,
          waitingExpiredAt,
          waitingExpired: nowMs > expiryMs,
        };
        if (executionProgress === 'NOT_STARTED') {
          executionProgress = 'IN_PROGRESS';
        }
      } else if (log.action === 'WORKER_STARTED_JOB') {
        executionProgress = 'IN_PROGRESS';
      } else if (log.action === 'WORKER_READY_FOR_COMPLETION') {
        executionProgress = 'READY_FOR_COMPLETION';
      } else if (log.action === 'CUSTOMER_CONFIRMED_SERVICE') {
        customerConfirmedAt = log.createdAt.toISOString();
        executionProgress = 'COMPLETED';
      }
    }

    if (booking.status === BookingStatus.COMPLETED && executionProgress !== 'COMPLETED') {
      executionProgress = 'COMPLETED';
    }
    if (booking.status === BookingStatus.WORK_IN_PROGRESS && executionProgress === 'NOT_STARTED') {
      executionProgress = 'IN_PROGRESS';
    }
  }

  // ── Early return for unassigned / terminal ───────────────────────────────
  if (!assignedWorkerUserId || booking.status === BookingStatus.CANCELLED || booking.status === BookingStatus.COMPLETED) {
    return {
      bookingId: booking.id,
      bookingReference: booking.bookingReference,
      bookingStatus: booking.status,
      isAssigned: false,
      worker: null,
      eta: null,
      lastKnownLocation: null,
      workerLocation: null,
      lastUpdatedAt: now,
      workerArrival,
      executionProgress,
      customerConfirmedAt,
    };
  }

  // Look up worker profile
  const workerProfile = await prisma.workerProfile.findUnique({
    where: { userId: assignedWorkerUserId },
  });

  if (!workerProfile) {
    return {
      bookingId: booking.id,
      bookingReference: booking.bookingReference,
      bookingStatus: booking.status,
      isAssigned: true,
      worker: null,
      eta: null,
      lastKnownLocation: null,
      workerLocation: null,
      lastUpdatedAt: now,
      workerArrival,
      executionProgress,
      customerConfirmedAt,
    };
  }

  // Calculate distance & ETA if coordinates are available
  let distanceKm: number | null = null;
  if (
    booking.address?.latitude != null &&
    booking.address?.longitude != null &&
    workerProfile.currentLat != null &&
    workerProfile.currentLng != null
  ) {
    try {
      distanceKm = calculateHaversineDistanceKm(
        workerProfile.currentLat,
        workerProfile.currentLng,
        booking.address.latitude,
        booking.address.longitude
      );
    } catch (_) {
      distanceKm = null;
    }
  }

  const eta = calculateWorkerEta(distanceKm);

  const profileUpdatedAt = workerProfile.updatedAt ? new Date(workerProfile.updatedAt).getTime() : 0;
  const isStale = profileUpdatedAt > 0 && (nowMs - profileUpdatedAt) > 5 * 60 * 1000;

  const locationData =
    workerProfile.currentLat != null && workerProfile.currentLng != null
      ? {
          latitude: workerProfile.currentLat,
          longitude: workerProfile.currentLng,
          accuracy: (workerProfile as any).currentAccuracy ?? 10.0,
          heading: (workerProfile as any).currentHeading ?? 0.0,
          speed: (workerProfile as any).currentSpeed ?? 0.0,
          updatedAt: workerProfile.updatedAt ? workerProfile.updatedAt.toISOString() : now,
          isStale,
        }
      : null;

  return {
    bookingId: booking.id,
    bookingReference: booking.bookingReference,
    bookingStatus: booking.status,
    isAssigned: true,
    worker: {
      fullName: workerProfile.fullName,
      avatarUrl: workerProfile.avatarUrl,
      ratingAvg: Number(workerProfile.ratingAvg),
      totalJobs: workerProfile.totalJobs,
      isOnline: workerProfile.isOnline,
    },
    eta,
    lastKnownLocation: locationData,
    workerLocation: locationData,
    lastUpdatedAt: workerProfile.updatedAt ? workerProfile.updatedAt.toISOString() : now,
    workerArrival,
    executionProgress,
    customerConfirmedAt,
  };
}

/** A PIN takes bookings only when its service-area row exists and is switched on. */
export function isAreaBookable(area: { isEnabled?: boolean; isServiceable?: boolean; isPaused?: boolean } | null | undefined): boolean {
  return !!area && area.isEnabled !== false && area.isServiceable !== false && area.isPaused !== true;
}

/**
 * Checks pre-booking service availability for a service/category at a target customer location.
 */
export async function checkPreBookingServiceAvailability(
  prisma: PrismaClient,
  params: {
    serviceId?: string;
    categorySlug?: string;
    pincode?: string;
    city?: string;
    latitude?: number;
    longitude?: number;
  }
): Promise<PreBookingServiceabilityResult> {
  const cleanPin = params.pincode?.trim();

  // 1. The service-area row alone decides; the workers below are information
  const area = cleanPin && (prisma as any).serviceArea
    ? await prisma.serviceArea.findUnique({ where: { pincode: cleanPin } })
    : null;
  if (!isAreaBookable(area)) {
    return {
      serviceAvailable: false,
      eligibleWorkerCount: 0,
      nearestWorkerDistanceKm: null,
      estimatedArrivalMinutes: null,
      reason: cleanPin
        ? `Service is currently not available in PIN code ${cleanPin}.`
        : 'A PIN code is needed to check service availability.',
    };
  }

  // 2. Query online, verified workers
  const onlineWorkers = await prisma.workerProfile.findMany({
    where: {
      isOnline: true,
      verificationStatus: VerificationStatus.VERIFIED,
    },
  });

  // 3. Filter workers covering the location and category/service
  const eligibleWorkers: { distanceKm: number | null }[] = [];

  for (const worker of onlineWorkers) {
    // Check service compatibility if specific service or category requested
    if (params.serviceId || params.categorySlug) {
      const skills = worker.selectedServices.map((s) => s.toLowerCase());
      const matches =
        (params.serviceId && skills.includes(params.serviceId.toLowerCase())) ||
        (params.categorySlug && skills.some((s) => s.includes(params.categorySlug!.toLowerCase()) || params.categorySlug!.toLowerCase().includes(s)));

      if (!matches && worker.selectedServices.length > 0) {
        continue;
      }
    }

    // Check location eligibility
    const eligibility = await checkWorkerLocationEligibility(prisma, worker.userId, {
      pincode: cleanPin,
      city: params.city,
      latitude: params.latitude,
      longitude: params.longitude,
    });

    if (eligibility.eligible) {
      eligibleWorkers.push({ distanceKm: eligibility.distanceKm });
    }
  }

  // Nobody online now is not a refusal: the booking is taken and someone is assigned later
  if (eligibleWorkers.length === 0) {
    return {
      serviceAvailable: true,
      eligibleWorkerCount: 0,
      nearestWorkerDistanceKm: null,
      estimatedArrivalMinutes: null,
    };
  }

  // Find nearest worker distance if available
  const distances = eligibleWorkers
    .map((w) => w.distanceKm)
    .filter((d): d is number => d != null);

  const nearestWorkerDistanceKm = distances.length > 0 ? Math.min(...distances) : null;
  const eta = calculateWorkerEta(nearestWorkerDistanceKm);

  return {
    serviceAvailable: true,
    eligibleWorkerCount: eligibleWorkers.length,
    nearestWorkerDistanceKm,
    estimatedArrivalMinutes: eta.estimatedMinutes,
  };
}
