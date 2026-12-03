// Shared setup for the security-rules tests. Each test starts from an empty emulator
// and seeds what it needs with the rules turned off.
import { readFileSync } from 'node:fs';
import {
  initializeTestEnvironment,
  type RulesTestContext,
  type RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import { Timestamp, doc, setDoc, type Firestore } from 'firebase/firestore';
import { distanceKm, feeForKm, STANDARD_SETTINGS } from '../../admin-portal/src/lib/delivery';

export const PROJECT_ID = 'demo-deliveryapp';

export async function startEnvironment(): Promise<RulesTestEnvironment> {
  return initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: {
      rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });
}

// ── People ───────────────────────────────────────────────────────────────
export const CUSTOMER = 'customer-1';
export const OTHER_CUSTOMER = 'customer-2';
export const COURIER = 'courier-1';
export const OTHER_COURIER = 'courier-2';
/** Signed up, not approved yet. */
export const NEW_COURIER = 'courier-new';
export const ADMIN = 'admin-1';
export const OWNER = 'owner-1';
export const OTHER_OWNER = 'owner-2';
export const PENDING_OWNER = 'owner-pending';

// ── Places (Makati) ──────────────────────────────────────────────────────
export const STORE_PIN = { latitude: 14.5547, longitude: 121.0244 };
export const NEAR_PIN = { latitude: 14.5701, longitude: 121.0485 }; // ~3 km
export const FAR_PIN = { latitude: 14.7, longitude: 121.2 }; // > 10 km

export const STORE = 'store-burger';
export const OWNED_STORE = 'store-owned';

export function store(id: string, extra: Record<string, unknown> = {}) {
  return {
    id,
    name: 'Burger Barn',
    address: { line: '1 Ayala Ave', ...STORE_PIN },
    isOpen: true,
    cuisine: 'Burgers',
    deliveryMinutes: 30,
    tagline: 'Smash burgers',
    isFeatured: false,
    ...extra,
  };
}

/** An order that passes today's create rule: fee and distance priced from the pins. */
export function order(id: string, extra: Record<string, unknown> = {}) {
  const deliveryAddress = { line: '5 Rockwell Dr', ...NEAR_PIN };
  const km = distanceKm(STORE_PIN, NEAR_PIN);
  const deliveryFee = feeForKm(km, STANDARD_SETTINGS);
  const now = Timestamp.now();
  return {
    id,
    customerID: CUSTOMER,
    customerName: 'Ana',
    customerPhone: '0917 000 0001',
    storeID: STORE,
    storeName: 'Burger Barn',
    storeAddress: { line: '1 Ayala Ave', ...STORE_PIN },
    items: [{ menuItemID: 'm1', name: 'Burger', unitPrice: 19900, quantity: 2 }],
    subtotal: 39800,
    deliveryFee,
    total: 39800 + deliveryFee,
    distanceKm: km,
    deliveryAddress,
    status: 'placed',
    createdAt: now,
    updatedAt: now,
    ...extra,
  };
}

/** Writes documents with the rules off. */
export async function seed(env: RulesTestEnvironment, docs: Record<string, Record<string, unknown>>) {
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    for (const [path, data] of Object.entries(docs)) {
      await setDoc(doc(db, path), data);
    }
  });
}

/** Everyone the tests act as, with their profiles and admin entry. */
export function people(): Record<string, Record<string, unknown>> {
  return {
    [`users/${CUSTOMER}`]: { id: CUSTOMER, role: 'customer', name: 'Ana', phone: '0917 000 0001' },
    [`users/${OTHER_CUSTOMER}`]: { id: OTHER_CUSTOMER, role: 'customer', name: 'Ben', phone: '0917 000 0002' },
    [`users/${COURIER}`]: { id: COURIER, role: 'courier', name: 'Carla', phone: '0917 000 0003', isApproved: true, isOnline: true },
    [`users/${OTHER_COURIER}`]: { id: OTHER_COURIER, role: 'courier', name: 'Dan', phone: '0917 000 0004', isApproved: true, isOnline: true },
    [`users/${NEW_COURIER}`]: { id: NEW_COURIER, role: 'courier', name: 'Eli', phone: '0917 000 0009' },
    [`users/${ADMIN}`]: { id: ADMIN, role: 'customer', name: 'Admin', phone: '0917 000 0005' },
    [`admins/${ADMIN}`]: {},
    [`users/${OWNER}`]: { id: OWNER, role: 'storeOwner', name: 'Olive', phone: '0917 000 0006' },
    [`users/${OTHER_OWNER}`]: { id: OTHER_OWNER, role: 'storeOwner', name: 'Oscar', phone: '0917 000 0007' },
    [`users/${PENDING_OWNER}`]: { id: PENDING_OWNER, role: 'storeOwner', name: 'Paz', phone: '0917 000 0008' },
  };
}

export function as(env: RulesTestEnvironment, uid: string | null): Firestore {
  const context: RulesTestContext = uid ? env.authenticatedContext(uid) : env.unauthenticatedContext();
  return context.firestore() as unknown as Firestore;
}
