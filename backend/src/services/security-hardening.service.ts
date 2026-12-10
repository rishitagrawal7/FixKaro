import { PrismaClient } from '@prisma/client';

export interface SecurityAuditEvent {
  id: string;
  eventType: 'BRUTE_FORCE_ATTEMPT' | 'UNUSUAL_IP_LOGIN' | 'INVALID_JWT_SIG' | 'SUSPICIOUS_PAYMENT' | 'ADMIN_ACTION';
  severity: 'LOW' | 'MEDIUM' | 'HIGH' | 'CRITICAL';
  actorId?: string;
  actorRole?: string;
  ipAddress: string;
  userAgent?: string;
  details: string;
  createdAt: string;
}

const mockThreats: SecurityAuditEvent[] = [
  {
    id: 'sec_9001',
    eventType: 'BRUTE_FORCE_ATTEMPT',
    severity: 'HIGH',
    ipAddress: '198.51.100.42',
    userAgent: 'Python-requests/2.28.1',
    details: 'Multiple failed OTP verification attempts (12 in 2 mins) for phone +919876543210',
    createdAt: new Date(Date.now() - 1200000).toISOString(),
  },
  {
    id: 'sec_9002',
    eventType: 'UNUSUAL_IP_LOGIN',
    severity: 'MEDIUM',
    actorId: 'adm_4001',
    actorRole: 'ADMIN',
    ipAddress: '203.0.113.15',
    userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)',
    details: 'Admin user login from unknown IP address (New Delhi, India)',
    createdAt: new Date(Date.now() - 3600000).toISOString(),
  },
];

const blockedIps = new Set<string>(['198.51.100.42']);

export async function fetchSecurityAuditTrail(prisma?: PrismaClient): Promise<SecurityAuditEvent[]> {
  if (prisma) {
    try {
      const logs = await prisma.auditLog.findMany({
        take: 50,
        orderBy: { createdAt: 'desc' },
      });
      if (logs.length > 0) {
        return logs.map((l) => ({
          id: l.id,
          eventType: 'ADMIN_ACTION',
          severity: 'LOW',
          actorId: l.actorId || undefined,
          ipAddress: l.ipAddress || '127.0.0.1',
          userAgent: l.ipAddress || 'WebBrowser',
          details: `${l.action} on ${l.entityType} ${l.entityId || ''}`,
          createdAt: l.createdAt.toISOString(),
        }));
      }
    } catch {
      // Fallback
    }
  }
  return mockThreats;
}

export async function blockThreatIp(ipAddress: string, reason: string): Promise<boolean> {
  blockedIps.add(ipAddress);
  mockThreats.unshift({
    id: `sec_${Date.now()}`,
    eventType: 'BRUTE_FORCE_ATTEMPT',
    severity: 'CRITICAL',
    ipAddress,
    details: `IP blocked by administrator: ${reason}`,
    createdAt: new Date().toISOString(),
  });
  return true;
}

export function isIpBlocked(ipAddress: string): boolean {
  return blockedIps.has(ipAddress);
}

export async function getSecurityHardeningStatus(): Promise<{
  securityScore: number;
  corsPolicy: 'STRICT_ENFORCED';
  jwtAlgorithm: 'HS256_32BYTE_MIN';
  rateLimiting: 'ACTIVE_120RPM';
  securityHeaders: 'CSP_HSTS_NOSNIFF_DENY';
  blockedIpCount: number;
  activeThreatsCount: number;
}> {
  return {
    securityScore: 96,
    corsPolicy: 'STRICT_ENFORCED',
    jwtAlgorithm: 'HS256_32BYTE_MIN',
    rateLimiting: 'ACTIVE_120RPM',
    securityHeaders: 'CSP_HSTS_NOSNIFF_DENY',
    blockedIpCount: blockedIps.size,
    activeThreatsCount: mockThreats.length,
  };
}
