import { PrismaClient } from '@prisma/client';

export interface DomainHealthConfig {
  domainName: string;
  environment: 'PRODUCTION' | 'STAGING';
  sslStatus: 'VALID' | 'EXPIRING_SOON' | 'EXPIRED';
  sslIssuer: string;
  sslExpiresAt: string;
  daysUntilExpiry: number;
  dnsResolvedIp: string;
  gatewayStatus: 'HEALTHY' | 'DEGRADED';
  corsPolicy: string;
  apiVersionPrefix: string;
}

export interface ApiRouteDiagnostic {
  endpoint: string;
  method: string;
  targetService: string;
  rateLimitMaxRpm: number;
  corsEnabled: boolean;
  status: 'ACTIVE' | 'DEPRECATED';
}

export interface DomainSslGatewayDashboardData {
  primaryDomain: string;
  sslHealthStatus: 'VALID' | 'EXPIRING_SOON';
  gatewayLatencyMsP95: number;
  activeRoutesCount: number;
  domains: DomainHealthConfig[];
  routes: ApiRouteDiagnostic[];
}

const mockDomains: DomainHealthConfig[] = [
  {
    domainName: 'api.fixkaro.in',
    environment: 'PRODUCTION',
    sslStatus: 'VALID',
    sslIssuer: 'Lets Encrypt Authority X3',
    sslExpiresAt: new Date(Date.now() + 86400000 * 75).toISOString(),
    daysUntilExpiry: 75,
    dnsResolvedIp: '13.235.12.90',
    gatewayStatus: 'HEALTHY',
    corsPolicy: 'STRICT_ALLOW_ORIGINS (https://admin.fixkaro.in, https://fixkaro.in)',
    apiVersionPrefix: '/api/v1',
  },
  {
    domainName: 'admin.fixkaro.in',
    environment: 'PRODUCTION',
    sslStatus: 'VALID',
    sslIssuer: 'Lets Encrypt Authority X3',
    sslExpiresAt: new Date(Date.now() + 86400000 * 75).toISOString(),
    daysUntilExpiry: 75,
    dnsResolvedIp: '13.235.12.91',
    gatewayStatus: 'HEALTHY',
    corsPolicy: 'STRICT_ALLOW_ORIGINS (https://admin.fixkaro.in)',
    apiVersionPrefix: '/',
  },
];

const mockRoutes: ApiRouteDiagnostic[] = [
  { endpoint: '/api/v1/customer/*', method: 'ALL', targetService: 'Customer-API-Cluster', rateLimitMaxRpm: 120, corsEnabled: true, status: 'ACTIVE' },
  { endpoint: '/api/v1/worker/*', method: 'ALL', targetService: 'Worker-API-Cluster', rateLimitMaxRpm: 180, corsEnabled: true, status: 'ACTIVE' },
  { endpoint: '/api/v1/admin/*', method: 'ALL', targetService: 'Admin-API-Cluster', rateLimitMaxRpm: 300, corsEnabled: true, status: 'ACTIVE' },
];

export async function fetchDomainSslGatewayDashboard(prisma?: PrismaClient): Promise<DomainSslGatewayDashboardData> {
  return {
    primaryDomain: 'api.fixkaro.in',
    sslHealthStatus: 'VALID',
    gatewayLatencyMsP95: 18,
    activeRoutesCount: mockRoutes.length,
    domains: mockDomains,
    routes: mockRoutes,
  };
}

export async function renewSslCertificates(domainName: string): Promise<boolean> {
  const dom = mockDomains.find((d) => d.domainName === domainName);
  if (dom) {
    dom.sslExpiresAt = new Date(Date.now() + 86400000 * 90).toISOString();
    dom.daysUntilExpiry = 90;
    dom.sslStatus = 'VALID';
  }
  return true;
}
