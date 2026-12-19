import { describe, expect, it } from 'vitest';

function allocate(total: number, subtotal: number, delivery: number, service: number) {
  const vendorCommission = Math.round(subtotal * 0.10);
  const riderCommission = Math.round(delivery * 0.10);
  const vendorNet = subtotal - vendorCommission;
  const riderNet = delivery - riderCommission;
  const platformRevenue = vendorCommission + riderCommission + service;
  return { debit: total, credits: vendorNet + riderNet + platformRevenue };
}

describe('ledger allocation', () => {
  it('keeps payment debits and settlement credits equal', () => {
    const allocation = allocate(1230, 1060, 150, 20);
    expect(allocation.credits).toBe(allocation.debit);
  });

  it('handles zero delivery and service in a balanced allocation', () => {
    const allocation = allocate(1000, 1000, 0, 0);
    expect(allocation.credits).toBe(allocation.debit);
  });
});
