/**
 * What /ready answered recently, kept in memory (one server process). The pilot-health endpoint reads it so the
 * launch-day owner can see "ready flapped three times in the last 15 minutes" without logging into the server.
 * Only a time and a yes/no are kept: no reasons, no migration names.
 */
const MAX_SAMPLES = 500;
const samples: { at: number; ok: boolean }[] = [];

export function recordReadiness(ok: boolean, at: number = Date.now()): void {
  samples.push({ at, ok });
  if (samples.length > MAX_SAMPLES) samples.splice(0, samples.length - MAX_SAMPLES);
}

export interface ReadinessWindow {
  checks: number;
  notReady: number;
  lastOk: boolean | null;
  /** Times the answer changed between ready and not ready */
  changes: number;
  windowMinutes: number;
}

export function readinessWindow(minutes: number, now: number = Date.now()): ReadinessWindow {
  const since = now - minutes * 60_000;
  const inWindow = samples.filter((s) => s.at >= since);
  let changes = 0;
  for (let i = 1; i < inWindow.length; i++) if (inWindow[i].ok !== inWindow[i - 1].ok) changes++;
  return {
    checks: inWindow.length,
    notReady: inWindow.filter((s) => !s.ok).length,
    lastOk: samples.length ? samples[samples.length - 1].ok : null,
    changes,
    windowMinutes: minutes,
  };
}

/** Tests only. */
export function resetReadinessHistoryForTesting(): void {
  samples.length = 0;
}
