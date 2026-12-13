/**
 * Values the pilot changes by editing prisma/pilot_config.json, without a code change.
 * PILOT_CONFIG_PATH points elsewhere in tests.
 */
import fs from 'node:fs';
import path from 'node:path';

const cache = new Map<string, number>();

/** GST on the service price, in basis points (1800 = 18%). */
export function gstBasisPoints(): number {
  const file = process.env.PILOT_CONFIG_PATH || path.resolve(process.cwd(), 'prisma', 'pilot_config.json');
  const cached = cache.get(file);
  if (cached !== undefined) return cached;
  const percent = JSON.parse(fs.readFileSync(file, 'utf8')).gstPercent;
  // No fallback: a missing value must stop pricing rather than charge a guessed tax
  if (typeof percent !== 'number' || percent < 0 || percent > 28) {
    throw new Error('pilot_config.json: gstPercent must be a number from 0 to 28');
  }
  const basisPoints = Math.round(percent * 100);
  cache.set(file, basisPoints);
  return basisPoints;
}

export const gstPercent = () => gstBasisPoints() / 100;
