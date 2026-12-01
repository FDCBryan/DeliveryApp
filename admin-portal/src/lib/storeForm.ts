import type { Coordinate } from './delivery';

export type Form = {
  name: string;
  tagline: string;
  cuisine: string;
  address: string;
  location?: Coordinate;
  deliveryMinutes: string;
  isOpen: boolean;
  isFeatured: boolean;
};

export const empty: Form = { name: '', tagline: '', cuisine: '', address: '', deliveryMinutes: '30', isOpen: true, isFeatured: false };

/** Same checks as the app's StoreDraft.validate() (logo is optional here; see docs/ADMIN-PORTAL.md). */
export function validateStoreForm(form: Form): string | null {
  if (!form.name.trim()) return 'Enter the store name.';
  if (!form.cuisine.trim()) return 'Enter a cuisine, e.g. Burgers.';
  if (!form.address.trim()) return 'Enter the store address.';
  // Fees are priced by distance from the store, so an open store needs its pin.
  if (form.isOpen && !form.location) return 'Click the map to set the store’s location before opening it.';
  const minutes = Number(form.deliveryMinutes);
  if (!Number.isInteger(minutes) || minutes < 5 || minutes > 180) return 'Delivery time must be 5–180 minutes.';
  return null;
}
