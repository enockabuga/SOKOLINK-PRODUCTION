import { describe, expect, it } from 'vitest';
import { calculateStandardDeliveryFee } from '../../src/features/delivery/pricing';

describe('calculateStandardDeliveryFee', () => {
  it('enforces the KES 50 standard minimum', () => {
    expect(calculateStandardDeliveryFee({
      roadDistanceKm: 0,
      baseFeeKes: 10,
      ratePerKmKes: 0,
    })).toBe(50);
  });

  it('adds distance and weight charges', () => {
    expect(calculateStandardDeliveryFee({
      roadDistanceKm: 3.5,
      baseFeeKes: 50,
      ratePerKmKes: 20,
      weightKg: 2,
      weightRatePerKgKes: 10,
    })).toBe(140);
  });

  it('adds handling and surcharges before eligible discounts', () => {
    expect(calculateStandardDeliveryFee({
      roadDistanceKm: 2,
      baseFeeKes: 50,
      ratePerKmKes: 20,
      handlingChargeKes: 30,
      surchargesKes: 15,
      discountsKes: 25,
    })).toBe(110);
  });

  it('does not allow negative inputs to reduce the fee below the minimum', () => {
    expect(calculateStandardDeliveryFee({
      roadDistanceKm: -10,
      baseFeeKes: -20,
      ratePerKmKes: -5,
      weightKg: -2,
      handlingChargeKes: -50,
      discountsKes: 100,
    })).toBe(50);
  });
});
