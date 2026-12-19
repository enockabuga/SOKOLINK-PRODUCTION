import { describe, expect, it } from 'vitest';
import { calculateBasketEstimate } from '../../src/features/cart/pricing';

describe('calculateBasketEstimate', () => {
  it('returns zero fees for an empty basket', () => {
    expect(calculateBasketEstimate([])).toEqual({
      subtotalKes: 0,
      vendorCount: 0,
      deliveryFeeKes: 0,
      serviceFeeKes: 0,
      totalKes: 0,
    });
  });

  it('uses one delivery fee and the service fee for one vendor', () => {
    expect(calculateBasketEstimate([
      { vendorId: 'vendor-a', unitPriceKes: 100, quantity: 2 },
    ])).toEqual({
      subtotalKes: 200,
      vendorCount: 1,
      deliveryFeeKes: 150,
      serviceFeeKes: 20,
      totalKes: 370,
    });
  });

  it('charges separate delivery fees for multiple vendors', () => {
    expect(calculateBasketEstimate([
      { vendorId: 'vendor-a', unitPriceKes: 100, quantity: 1 },
      { vendorId: 'vendor-b', unitPriceKes: 250, quantity: 1 },
    ])).toEqual({
      subtotalKes: 350,
      vendorCount: 2,
      deliveryFeeKes: 300,
      serviceFeeKes: 20,
      totalKes: 670,
    });
  });
});
