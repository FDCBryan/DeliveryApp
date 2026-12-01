// Mirrors the iOS app's Codable models (DeliveryApp/Core/Models). Field names and
// required fields must match exactly, or the app can't decode what the portal writes.

export type Address = {
  line: string;
  note?: string;
  latitude?: number;
  longitude?: number;
};

export type Store = {
  id: string;
  name: string;
  address: Address;
  isOpen: boolean;
  cuisine: string;
  deliveryMinutes: number;
  tagline: string;
  isFeatured: boolean;
  /** Set when storeLogos/{id} holds a logo; bumped on every change. */
  logoVersion?: number;
  imageURL?: string;
  logoURL?: string;
};

export type MenuItem = {
  id: string;
  storeID: string;
  name: string;
  /** Minor units (cents). */
  price: number;
  isAvailable: boolean;
  category: string;
  details: string;
  isPopular: boolean;
  sortOrder: number;
  imageURL?: string;
};

export type OrderStatus = 'placed' | 'accepted' | 'pickedUp' | 'delivered' | 'cancelled';

export const ORDER_STATUSES: OrderStatus[] = ['placed', 'accepted', 'pickedUp', 'delivered', 'cancelled'];

export const STATUS_LABELS: Record<OrderStatus, string> = {
  placed: 'Placed',
  accepted: 'Courier assigned',
  pickedUp: 'Picked up',
  delivered: 'Delivered',
  cancelled: 'Cancelled',
};

export type OrderItem = {
  menuItemID: string;
  name: string;
  unitPrice: number;
  quantity: number;
};

export type Order = {
  id: string;
  customerID: string;
  customerName: string;
  storeID: string;
  storeName: string;
  courierID?: string;
  courierName?: string;
  items: OrderItem[];
  subtotal: number;
  deliveryFee: number;
  total: number;
  /** Straight-line km the fee was based on; missing on orders from before distance pricing. */
  distanceKm?: number;
  deliveryAddress: Address;
  status: OrderStatus;
  createdAt: Date;
  updatedAt: Date;
};

/** Same rule as the app's Store.monogram: up to two initials, skipping filler words. */
export function monogram(name: string): string {
  const skipped = new Set(['co', 'co.', 'inc', 'inc.', 'the', '&', 'and', 'of']);
  const letters = name
    .split(/[\s-]+/)
    .filter((word) => word && !skipped.has(word.toLowerCase()))
    .map((word) => [...word].find((char) => /\p{L}/u.test(char)))
    .filter((char): char is string => Boolean(char))
    .slice(0, 2);
  return letters.length ? letters.join('').toUpperCase() : '?';
}

/** New store IDs: readable slug plus a short random suffix, e.g. "store-taco-town-7f3k". */
export function newStoreID(name: string, random = Math.random): string {
  const slug = name
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 32) || 'store';
  const suffix = Math.floor(random() * 36 ** 4).toString(36).padStart(4, '0');
  return `store-${slug}-${suffix}`;
}
