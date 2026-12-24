/** Total change, in paise, of a bulk percentage price change. Negative for a decrease. */
export function bulkPriceDiffPaise(services: { basePricePaise: bigint | number }[], percent: number, direction?: string): number {
  return services.reduce((total, service) => {
    const oldPrice = Number(service.basePricePaise);
    const delta = Math.round(oldPrice * (Number(percent) / 100));
    return total + (direction === 'DECREASE' ? -Math.min(delta, oldPrice) : delta);
  }, 0);
}
