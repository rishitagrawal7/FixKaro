import { FastifyReply, FastifyRequest } from 'fastify';
import { computePilotHealth } from '../services/pilot-health.service.js';
import { MAX_RECONCILIATION_DAYS, buildCashReconciliation, isValidDay, reconciliationToCsv } from '../services/cash-reconciliation.service.js';
import { pilotHealthThresholds } from '../config/pilot-settings.js';
import { istDate } from '../utils/ist.js';

const prismaOf = (request: FastifyRequest) => (request.server as any).prisma;
const bad = (reply: FastifyReply, request: FastifyRequest, message: string) =>
  reply.status(400).send({ success: false, error: { code: 'INVALID_INPUT', message, requestId: request.id } });

/** GET /api/v1/admin/diagnostics/pilot-health: the runbook stop triggers, counts only. Read-only. */
export async function getPilotHealthHandler(request: FastifyRequest, reply: FastifyReply) {
  const data = await computePilotHealth(prismaOf(request));
  return reply.status(200).send({ success: true, data });
}

/**
 * GET /api/v1/admin/cash-collection/reconciliation?date=YYYY-MM-DD | ?from=..&to=.. (India days, at most 31)
 * &format=json|csv. Read-only; phone numbers masked; a CSV download is recorded in the export log.
 */
export async function getCashReconciliationHandler(request: FastifyRequest, reply: FastifyReply) {
  const q = (request.query ?? {}) as Record<string, string | undefined>;
  const today = istDate(new Date());
  const from = q.date ?? q.from ?? today;
  const to = q.date ?? q.to ?? from;
  if (!isValidDay(from) || !isValidDay(to)) return bad(reply, request, 'Dates must be real days written YYYY-MM-DD.');
  if (to < from) return bad(reply, request, '"to" must not be before "from".');
  const days = (Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / 86_400_000 + 1;
  if (days > MAX_RECONCILIATION_DAYS) return bad(reply, request, `At most ${MAX_RECONCILIATION_DAYS} days at a time.`);
  const format = (q.format ?? 'json').toLowerCase();
  if (format !== 'json' && format !== 'csv') return bad(reply, request, 'format must be json or csv.');

  const prisma = prismaOf(request);
  const report = await buildCashReconciliation(prisma, { from, to, unconfirmedAfterHours: pilotHealthThresholds().cashUnconfirmedAfterHours });
  if (format === 'csv') {
    await prisma.dataExportLog?.create?.({
      data: { actorId: request.user?.userId ?? null, actorName: request.user?.fullName ?? null, module: 'cash_collection', reportType: 'CASH_RECONCILIATION', rowCount: report.rows.length, format: 'CSV', filtersJson: { from, to } },
    }).catch(() => undefined);
    return reply
      .status(200)
      .header('content-type', 'text/csv; charset=utf-8')
      .header('content-disposition', `attachment; filename="cash-reconciliation-${from}${to === from ? '' : `_to_${to}`}.csv"`)
      .header('cache-control', 'no-store')
      .send(reconciliationToCsv(report));
  }
  return reply.status(200).send({ success: true, data: report });
}
