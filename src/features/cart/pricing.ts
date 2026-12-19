export type BasketLine = {
  vendorId: string;
  unitPriceKes: number;
  quantity: number;
};

export type BasketEstimate = {
  subtotalKes: number;
  vendorCount: number;
  deliveryFeeKes: number;
  serviceFeeKes: number;
  totalKes: number;
};

export function calculateBasketEstimate(
  lines: BasketLine[],
  deliveryFeePerVendorKes = 150,
  serviceFeeKes = 20,
): BasketEstimate {
  const validLines = lines.filter(
    line =>
      line.quantity > 0
      && Number.isSafeInteger(line.quantity)
      && Number.isSafeInteger(line.unitPriceKes)
      && line.unitPriceKes >= 0,
  );
  const subtotalKes = validLines.reduce(
    (sum, line) => sum+(line.unitPriceKes*line.quantity),
    0,
  );
  const vendorCount = new Set(validLines.map(line => line.vendorId)).size;
  const deliveryFeeKes = vendorCount*deliveryFeePerVendorKes;
  const appliedServiceFeeKes = vendorCount > 0 ? serviceFeeKes : 0;

  return {
    subtotalKes,
    vendorCount,
    deliveryFeeKes,
    serviceFeeKes: appliedServiceFeeKes,
    totalKes: subtotalKes+deliveryFeeKes+appliedServiceFeeKes,
  };
}
