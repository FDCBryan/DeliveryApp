// Delivery fees priced by straight-line distance. A copy of the app's DeliveryPricing
// (DeliveryApp/Core/Models/DeliveryPricing.swift) and of the check in firestore.rules —
// change all three together.

/** config/delivery. Money in minor units (cents/centavos). */
export type DeliverySettings = {
  baseFee: number;
  includedKm: number;
  perKmFee: number;
  maxKm: number;
};

/** What the app uses until settings are saved. */
export const STANDARD_SETTINGS: DeliverySettings = { baseFee: 4900, includedKm: 3, perKmFee: 1000, maxKm: 10 };

export type Coordinate = { latitude: number; longitude: number };

const ROUNDING_STEP = 100;

/** base + per km after the included distance, rounded up to a whole currency unit. */
export function feeForKm(km: number, s: DeliverySettings): number {
  const minorUnits = Math.round(s.baseFee + Math.max(0, km - s.includedKm) * s.perKmFee);
  return Math.ceil(minorUnits / ROUNDING_STEP) * ROUNDING_STEP;
}

/** Taylor series for cos up to x⁸; the rules have no trig functions, so all three copies use this. */
export function cosine(x: number): number {
  const x2 = x * x;
  return 1 - x2 / 2 + (x2 * x2) / 24 - (x2 * x2 * x2) / 720 + (x2 * x2 * x2 * x2) / 40320;
}

/** Equirectangular approximation, accurate to well under 1% at delivery distances. */
export function distanceKm(a: Coordinate, b: Coordinate): number {
  const kmPerDegree = 111.32;
  const midLatitude = (((a.latitude + b.latitude) / 2) * Math.PI) / 180;
  const dx = (b.longitude - a.longitude) * kmPerDegree * cosine(midLatitude);
  const dy = (b.latitude - a.latitude) * kmPerDegree;
  return Math.sqrt(dx * dx + dy * dy);
}

/** Problems with a settings form, or null if it can be saved. Matches firestore.rules. */
export function validateSettings(s: DeliverySettings): string | null {
  if (!Number.isInteger(s.baseFee) || s.baseFee < 0) return 'Base fee must be 0 or more.';
  if (!Number.isInteger(s.perKmFee) || s.perKmFee < 0) return 'Price per km must be 0 or more.';
  if (!(s.includedKm >= 0 && s.includedKm <= 50)) return 'Included distance must be 0–50 km.';
  if (!(s.maxKm >= 1 && s.maxKm <= 50)) return 'Maximum delivery distance must be 1–50 km.';
  if (s.includedKm > s.maxKm) return 'Included distance can’t be more than the maximum distance.';
  return null;
}
