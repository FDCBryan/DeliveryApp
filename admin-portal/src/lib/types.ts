// Mirrors the iOS app's Codable models (DeliveryApp/Core/Models). Field names and
// required fields must match exactly, or the app can't decode what the portal writes.

export type Address = {
  line: string;
  note?: string;
  latitude?: number;
  longitude?: number;
};

/** Minutes after midnight, Manila time. close is after open, at most 1440 (midnight). */
export type HoursRange = { open: number; close: number };

/**
 * ISO weekday "1" (Monday) … "7" (Sunday) → up to two ranges. A missing or empty day is
 * closed. Same shape as the app's WeeklyHours and the rules' openInHours().
 */
export type WeeklyHours = Record<string, HoursRange[]>;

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
  /** Store-owner accounts that run this store; only admins change it. */
  ownerIDs?: string[];
  /** Opening hours; missing or null means open whenever isOpen is on. */
  hours?: WeeklyHours | null;
  imageURL?: string;
  logoURL?: string;
};

/** A choice on a menu item, e.g. "Size" (choose 1) or "Add-ons" (up to 3). Same as the app's OptionGroup. */
export type MenuOption = { id: string; name: string; /** Extra charge in centavos. */ price: number };

export type OptionGroup = {
  id: string;
  name: string;
  /** 0 = optional; 1 or more = required. */
  minChoices: number;
  /** At least 1 and at least minChoices. */
  maxChoices: number;
  options: MenuOption[];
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
  /** Missing or empty for items without choices. */
  optionGroups?: OptionGroup[];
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

/**
 * The kitchen's side of an order at a store with owners: new → preparing → ready, or
 * new → rejected (which also cancels it). Missing at stores without owners.
 */
export type StoreStatus = 'new' | 'preparing' | 'ready' | 'rejected';

export const STORE_STATUS_LABELS: Record<StoreStatus, string> = {
  new: 'New',
  preparing: 'Preparing',
  ready: 'Ready for pickup',
  rejected: 'Declined',
};

/** users/{uid}. Store owners sign up in this portal; customers and couriers in the app. */
export type UserProfile = {
  id: string;
  role: 'customer' | 'courier' | 'storeOwner';
  name: string;
  phone: string;
  /** Couriers: set by admins here; until then they can't go online. */
  isApproved?: boolean;
  /** Couriers: taking orders right now. */
  isOnline?: boolean;
};

/** reviews/{orderID}: the customer's rating of a finished order. Same as the app's Review. */
export type Review = {
  id: string;
  orderID: string;
  storeID: string;
  storeName: string;
  customerID: string;
  customerName: string;
  courierID?: string;
  courierName?: string;
  /** 1–5. */
  storeStars: number;
  /** 1–5; missing for pickup orders. */
  courierStars?: number;
  comment?: string;
  createdAt: Date;
};

/** An option the customer picked, copied onto the order line. */
export type ChosenOption = { group: string; name: string; price: number };

export type OrderItem = {
  menuItemID: string;
  name: string;
  /** Item price plus chosen options, for one unit. */
  unitPrice: number;
  quantity: number;
  options?: ChosenOption[];
  /** The customer's instructions for this item. */
  note?: string;
};

export type Order = {
  id: string;
  customerID: string;
  customerName: string;
  customerPhone?: string;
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
  storeStatus?: StoreStatus | null;
  /** The customer's note for the store. */
  storeNote?: string;
  /** Missing on delivery orders. Pickup orders have no courier or fee; the store marks them collected. */
  fulfillment?: 'delivery' | 'pickup';
  /** A time slot the customer chose; missing means as soon as possible. */
  scheduledFor?: Date;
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
