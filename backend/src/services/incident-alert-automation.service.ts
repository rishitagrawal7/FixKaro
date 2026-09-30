import { PrismaClient } from '@prisma/client';

export interface IncidentRecord {
  id: string;
  title: string;
  severity: 'SEV_1_CRITICAL' | 'SEV_2_MAJOR' | 'SEV_3_MINOR' | 'SEV_4_INFO';
  status: 'OPEN' | 'ACKNOWLEDGED' | 'RESOLVED' | 'POST_MORTEM_COMPLETED';
  assignedResponder: string;
  sourceAlert: string;
  slaMinutesRemaining: number;
  timeline: { timestamp: string; note: string; author: string }[];
  createdAt: string;
  resolvedAt?: string;
}

export interface IncidentAlertDashboardData {
  activeIncidentsCount: number;
  criticalIncidentsCount: number;
  avgResolutionTimeMinutes: number;
  slaBreachPercentage: number;
  incidents: IncidentRecord[];
}

const mockIncidents: IncidentRecord[] = [
  {
    id: 'inc_9901',
    title: 'Intermittent SMS Delivery Fallback Triggered',
    severity: 'SEV_3_MINOR',
    status: 'RESOLVED',
    assignedResponder: 'usr_admin_ops',
    sourceAlert: 'COMMUNICATION_DELIVERY_DROP_ALERT',
    slaMinutesRemaining: 0,
    timeline: [
      { timestamp: new Date(Date.now() - 3600000 * 2).toISOString(), note: 'Automated alert ingested from MSG91 webhook fallback.', author: 'ALERT_AUTOMATION_ENGINE' },
      { timestamp: new Date(Date.now() - 3600000 * 1.8).toISOString(), note: 'Acknowledged by ops team. Primary route failed, switched to Twilio.', author: 'usr_admin_ops' },
      { timestamp: new Date(Date.now() - 3600000).toISOString(), note: 'MSG91 provider restored. Switched back to primary route.', author: 'usr_admin_ops' },
    ],
    createdAt: new Date(Date.now() - 3600000 * 2).toISOString(),
    resolvedAt: new Date(Date.now() - 3600000).toISOString(),
  },
];

export async function fetchIncidentAlertDashboard(prisma?: PrismaClient): Promise<IncidentAlertDashboardData> {
  return {
    activeIncidentsCount: mockIncidents.filter((i) => i.status !== 'RESOLVED' && i.status !== 'POST_MORTEM_COMPLETED').length,
    criticalIncidentsCount: mockIncidents.filter((i) => i.severity === 'SEV_1_CRITICAL' && i.status !== 'RESOLVED').length,
    avgResolutionTimeMinutes: 18.5,
    slaBreachPercentage: 0.0,
    incidents: mockIncidents,
  };
}

export async function acknowledgeIncident(incidentId: string, responder: string): Promise<boolean> {
  const inc = mockIncidents.find((i) => i.id === incidentId);
  if (inc) {
    inc.status = 'ACKNOWLEDGED';
    inc.assignedResponder = responder;
    inc.timeline.push({
      timestamp: new Date().toISOString(),
      note: `Incident acknowledged by ${responder}`,
      author: responder,
    });
  }
  return true;
}

export async function resolveIncident(incidentId: string, responder: string): Promise<boolean> {
  const inc = mockIncidents.find((i) => i.id === incidentId);
  if (inc) {
    inc.status = 'RESOLVED';
    inc.resolvedAt = new Date().toISOString();
    inc.timeline.push({
      timestamp: new Date().toISOString(),
      note: `Incident resolved by ${responder}`,
      author: responder,
    });
  }
  return true;
}
