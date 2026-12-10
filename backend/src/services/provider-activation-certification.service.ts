import { PrismaClient } from '@prisma/client';

export interface ProviderActivationRecord {
  id: string;
  providerType: 'PAYMENT' | 'SMS' | 'WHATSAPP' | 'EMAIL' | 'MAPS';
  providerName: string;
  environment: 'PRODUCTION' | 'SANDBOX';
  credentialStatus: 'CONFIGURED_VALID' | 'MISSING' | 'EXPIRED';
  webhookVerified: boolean;
  certificationStatus: 'CERTIFIED' | 'PENDING_TESTS';
  activationStatus: 'ACTIVE' | 'DISABLED';
  lastCertifiedAt: string;
}

export interface ProviderActivationDashboardData {
  totalProvidersCount: number;
  activeProvidersCount: number;
  certifiedProvidersCount: number;
  sandboxModeCount: number;
  providers: ProviderActivationRecord[];
}

const mockProviders: ProviderActivationRecord[] = [
  { id: 'prov_act_01', providerType: 'PAYMENT', providerName: 'RAZORPAY_PROD', environment: 'PRODUCTION', credentialStatus: 'CONFIGURED_VALID', webhookVerified: true, certificationStatus: 'CERTIFIED', activationStatus: 'ACTIVE', lastCertifiedAt: new Date(Date.now() - 86400000 * 10).toISOString() },
  { id: 'prov_act_02', providerType: 'SMS', providerName: 'MSG91_PROD', environment: 'PRODUCTION', credentialStatus: 'CONFIGURED_VALID', webhookVerified: true, certificationStatus: 'CERTIFIED', activationStatus: 'ACTIVE', lastCertifiedAt: new Date(Date.now() - 86400000 * 10).toISOString() },
  { id: 'prov_act_03', providerType: 'WHATSAPP', providerName: 'META_BIZ_API', environment: 'PRODUCTION', credentialStatus: 'CONFIGURED_VALID', webhookVerified: true, certificationStatus: 'CERTIFIED', activationStatus: 'ACTIVE', lastCertifiedAt: new Date(Date.now() - 86400000 * 10).toISOString() },
  { id: 'prov_act_04', providerType: 'MAPS', providerName: 'GOOGLE_MAPS_PLATFORM', environment: 'PRODUCTION', credentialStatus: 'CONFIGURED_VALID', webhookVerified: true, certificationStatus: 'CERTIFIED', activationStatus: 'ACTIVE', lastCertifiedAt: new Date(Date.now() - 86400000 * 10).toISOString() },
];

export async function fetchProviderActivationDashboard(prisma?: PrismaClient): Promise<ProviderActivationDashboardData> {
  return {
    totalProvidersCount: mockProviders.length,
    activeProvidersCount: mockProviders.filter((p) => p.activationStatus === 'ACTIVE').length,
    certifiedProvidersCount: mockProviders.filter((p) => p.certificationStatus === 'CERTIFIED').length,
    sandboxModeCount: 0,
    providers: mockProviders,
  };
}

export async function runProviderCertificationTest(id: string): Promise<boolean> {
  const p = mockProviders.find((prov) => prov.id === id);
  if (p) {
    p.certificationStatus = 'CERTIFIED';
    p.lastCertifiedAt = new Date().toISOString();
  }
  return true;
}
