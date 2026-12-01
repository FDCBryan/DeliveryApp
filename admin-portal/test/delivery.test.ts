import { describe, expect, it } from 'vitest';
import { cosine, distanceKm, feeForKm, STANDARD_SETTINGS, validateSettings } from '../src/lib/delivery';
import { validateStoreForm } from '../src/lib/storeForm';

// Same cases as DeliveryPricingTests.swift: the portal preview must match what the app charges.
describe('delivery pricing (same as the app)', () => {
  it.each([
    [0, 4900], [2.5, 4900], [3, 4900], [3.11, 5100], [5.4, 7300], [10, 11900],
  ])('%s km costs %s', (km, fee) => {
    expect(feeForKm(km, STANDARD_SETTINGS)).toBe(fee);
  });

  it('measures straight-line distance like the app', () => {
    const store = { latitude: 14.5547, longitude: 121.0244 };
    const home = { latitude: 14.5701, longitude: 121.0485 };
    expect(distanceKm(store, home)).toBeCloseTo(3.11, 2);
    expect(distanceKm(store, store)).toBe(0);
  });

  it('cosine series is accurate across delivery latitudes', () => {
    for (let deg = -60; deg <= 60; deg += 5) {
      const x = (deg * Math.PI) / 180;
      expect(Math.abs(cosine(x) - Math.cos(x))).toBeLessThan(0.00002);
    }
  });

  it('validates settings like the rules', () => {
    expect(validateSettings(STANDARD_SETTINGS)).toBeNull();
    expect(validateSettings({ ...STANDARD_SETTINGS, baseFee: -1 })).toMatch(/Base fee/);
    expect(validateSettings({ ...STANDARD_SETTINGS, maxKm: 0 })).toMatch(/Maximum/);
    expect(validateSettings({ ...STANDARD_SETTINGS, includedKm: 12 })).toMatch(/Included distance can/);
  });
});

describe('store form', () => {
  const form = { name: 'Crispy Queen', tagline: '', cuisine: 'Chicken', address: 'IT Park', deliveryMinutes: '30', isOpen: true, isFeatured: false };
  it('needs a map pin before a store can be open', () => {
    expect(validateStoreForm(form)).toMatch(/location/);
    expect(validateStoreForm({ ...form, isOpen: false })).toBeNull();
    expect(validateStoreForm({ ...form, location: { latitude: 10.33, longitude: 123.9 } })).toBeNull();
  });
});
