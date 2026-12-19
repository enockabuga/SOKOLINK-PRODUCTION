export type DeliveryPricingInput = {
  roadDistanceKm: number;
  baseFeeKes: number;
  ratePerKmKes: number;
  weightKg?: number;
  weightRatePerKgKes?: number;
  handlingChargeKes?: number;
  surchargesKes?: number;
  discountsKes?: number;
};

export function calculateStandardDeliveryFee(input: DeliveryPricingInput): number {
  const roadDistanceKm = Math.max(0, Number.isFinite(input.roadDistanceKm) ? input.roadDistanceKm : 0);
  const baseFeeKes = Math.max(0, Number.isFinite(input.baseFeeKes) ? input.baseFeeKes : 0);
  const ratePerKmKes = Math.max(0, Number.isFinite(input.ratePerKmKes) ? input.ratePerKmKes : 0);
  const weightKg = Math.max(0, Number.isFinite(input.weightKg) ? input.weightKg ?? 0 : 0);
  const weightRatePerKgKes = Math.max(0, Number.isFinite(input.weightRatePerKgKes) ? input.weightRatePerKgKes ?? 0 : 0);
  const handlingChargeKes = Math.max(0, Number.isFinite(input.handlingChargeKes) ? input.handlingChargeKes ?? 0 : 0);
  const surchargesKes = Math.max(0, Number.isFinite(input.surchargesKes) ? input.surchargesKes ?? 0 : 0);
  const discountsKes = Math.max(0, Number.isFinite(input.discountsKes) ? input.discountsKes ?? 0 : 0);

  const distanceCharge = Math.round(roadDistanceKm * ratePerKmKes);
  const weightCharge = Math.round(weightKg * weightRatePerKgKes);
  const fee = baseFeeKes + distanceCharge + weightCharge + handlingChargeKes + surchargesKes - discountsKes;
  return Math.max(50, Math.round(fee));
}
