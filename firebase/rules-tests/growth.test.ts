// Phase 4: courier approval and the online switch, pickup, scheduled orders and reviews.
import { afterAll, beforeAll, beforeEach, describe, test } from 'vitest';
import { assertFails, assertSucceeds, type RulesTestEnvironment } from '@firebase/rules-unit-testing';
import { Timestamp, collection, doc, getDoc, getDocs, query, setDoc, updateDoc, where } from 'firebase/firestore';
import {
  ADMIN, COURIER, CUSTOMER, NEW_COURIER, OTHER_CUSTOMER, OWNED_STORE, OWNER, STORE,
  as, order, people, seed, startEnvironment, store,
} from './helpers';

let env: RulesTestEnvironment;
beforeAll(async () => { env = await startEnvironment(); });
afterAll(async () => { await env.cleanup(); });
beforeEach(async () => {
  await env.clearFirestore();
  await seed(env, {
    ...people(),
    [`stores/${STORE}`]: store(STORE),
    [`stores/${OWNED_STORE}`]: store(OWNED_STORE, { name: 'Owned Grill', ownerIDs: [OWNER] }),
  });
});

const inMinutes = (m: number) => Timestamp.fromMillis(Date.now() + m * 60_000);
const ownedOrder = (id: string, extra: Record<string, unknown> = {}) =>
  order(id, { storeID: OWNED_STORE, storeName: 'Owned Grill', storeStatus: 'new', ...extra });
const pickup = (id: string, extra: Record<string, unknown> = {}) => {
  const o = ownedOrder(id, { fulfillment: 'pickup', deliveryFee: 0, distanceKm: 0, ...extra });
  return { ...o, total: o.subtotal };
};
const accept = (uid: string, id = 'o1') =>
  updateDoc(doc(as(env, uid), `orders/${id}`), {
    status: 'accepted', courierID: uid, courierName: 'Carla', courierPhone: '0917', updatedAt: Timestamp.now(),
  });

describe('courier approval and the online switch', () => {
  test('a new courier can neither approve themselves nor go online', async () => {
    const db = as(env, NEW_COURIER);
    await assertFails(updateDoc(doc(db, `users/${NEW_COURIER}`), { isApproved: true }));
    await assertFails(updateDoc(doc(db, `users/${NEW_COURIER}`), { isOnline: true }));
    await assertSucceeds(updateDoc(doc(db, `users/${NEW_COURIER}`), { isOnline: false }));
  });

  test('an approved courier goes online and offline', async () => {
    const db = as(env, COURIER);
    await assertSucceeds(updateDoc(doc(db, `users/${COURIER}`), { isOnline: false }));
    await assertSucceeds(updateDoc(doc(db, `users/${COURIER}`), { isOnline: true }));
    await assertFails(updateDoc(doc(db, `users/${COURIER}`), { isApproved: false }));
  });

  test('customers can\'t mark themselves approved or online', async () => {
    const db = as(env, CUSTOMER);
    await assertFails(updateDoc(doc(db, `users/${CUSTOMER}`), { isApproved: true }));
    await assertFails(updateDoc(doc(db, `users/${CUSTOMER}`), { isOnline: true }));
  });

  test('admins approve couriers, and revoking takes them offline', async () => {
    const db = as(env, ADMIN);
    await assertSucceeds(updateDoc(doc(db, `users/${NEW_COURIER}`), { isApproved: true }));
    await assertFails(updateDoc(doc(db, `users/${COURIER}`), { isApproved: false }));
    await assertSucceeds(updateDoc(doc(db, `users/${COURIER}`), { isApproved: false, isOnline: false }));
  });

  test('admins change nothing else, and approve only couriers', async () => {
    const db = as(env, ADMIN);
    await assertFails(updateDoc(doc(db, `users/${NEW_COURIER}`), { isApproved: true, name: 'Renamed' }));
    await assertFails(updateDoc(doc(db, `users/${CUSTOMER}`), { isApproved: true }));
    await assertFails(updateDoc(doc(as(env, OWNER), `users/${NEW_COURIER}`), { isApproved: true }));
  });

  test('only online, approved couriers see and accept waiting orders', async () => {
    await seed(env, { 'orders/o1': order('o1') });
    const waiting = (uid: string) => getDocs(query(collection(as(env, uid), 'orders'), where('status', '==', 'placed')));
    await assertFails(waiting(NEW_COURIER));
    await assertFails(accept(NEW_COURIER));
    await seed(env, { [`users/${COURIER}`]: { ...people()[`users/${COURIER}`], isOnline: false } });
    await assertFails(waiting(COURIER));
    await assertFails(accept(COURIER));
    await seed(env, { [`users/${COURIER}`]: people()[`users/${COURIER}`] });
    await assertSucceeds(waiting(COURIER));
    await assertSucceeds(accept(COURIER));
  });
});

describe('pickup', () => {
  test('a customer orders pickup from a store with owners, with no fee', async () => {
    await assertSucceeds(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), pickup('o1')));
  });

  test('not from a store without owners, and never with a fee', async () => {
    const noOwners = { ...order('o1', { fulfillment: 'pickup', deliveryFee: 0, distanceKm: 0 }) };
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), { ...noOwners, total: noOwners.subtotal }));
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), pickup('o1', { deliveryFee: 5100 })));
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), ownedOrder('o1', { fulfillment: 'drone' })));
  });

  test('couriers can\'t take a pickup order', async () => {
    await seed(env, { 'orders/o1': pickup('o1', { storeStatus: 'ready' }) });
    await assertFails(accept(COURIER));
  });

  test('the store marks it collected once it\'s ready', async () => {
    await seed(env, { 'orders/o1': pickup('o1', { storeStatus: 'preparing' }) });
    const collect = () => updateDoc(doc(as(env, OWNER), 'orders/o1'), { status: 'delivered', updatedAt: Timestamp.now() });
    await assertFails(collect());
    await seed(env, { 'orders/o1': pickup('o1', { storeStatus: 'ready' }) });
    await assertFails(updateDoc(doc(as(env, CUSTOMER), 'orders/o1'), { status: 'delivered', updatedAt: Timestamp.now() }));
    await assertSucceeds(collect());
  });

  test('a delivery order can\'t be marked collected', async () => {
    await seed(env, { 'orders/o1': ownedOrder('o1', { storeStatus: 'ready' }) });
    await assertFails(updateDoc(doc(as(env, OWNER), 'orders/o1'), { status: 'delivered', updatedAt: Timestamp.now() }));
  });
});

describe('scheduled orders', () => {
  test('a customer orders for a slot later today', async () => {
    await assertSucceeds(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), order('o1', { scheduledFor: inMinutes(120) })));
  });

  test('not too soon, too far ahead, or at a store that\'s switched off', async () => {
    const db = as(env, CUSTOMER);
    await assertFails(setDoc(doc(db, 'orders/o1'), order('o1', { scheduledFor: inMinutes(10) })));
    await assertFails(setDoc(doc(db, 'orders/o1'), order('o1', { scheduledFor: inMinutes(60 * 72) })));
    await assertFails(setDoc(doc(db, 'orders/o1'), order('o1', { scheduledFor: 'tomorrow' })));
    await seed(env, { [`stores/${STORE}`]: store(STORE, { isOpen: false }) });
    await assertFails(setDoc(doc(db, 'orders/o1'), order('o1', { scheduledFor: inMinutes(120) })));
  });

  test('a scheduled slot must fall within the store\'s hours', async () => {
    const allDay = Object.fromEntries(['1', '2', '3', '4', '5', '6', '7'].map((d) => [d, [{ open: 0, close: 1440 }]]));
    await seed(env, { [`stores/${STORE}`]: store(STORE, { hours: allDay }) });
    await assertSucceeds(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), order('o1', { scheduledFor: inMinutes(90) })));
    const closedAllWeek = Object.fromEntries(['1', '2', '3', '4', '5', '6', '7'].map((d) => [d, []]));
    await seed(env, { [`stores/${STORE}`]: store(STORE, { hours: closedAllWeek }) });
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o2'), order('o2', { scheduledFor: inMinutes(90) })));
  });

  test('couriers take it from 30 minutes before the slot', async () => {
    await seed(env, { 'orders/o1': order('o1', { scheduledFor: inMinutes(120) }) });
    await assertFails(accept(COURIER));
    await seed(env, { 'orders/o1': order('o1', { scheduledFor: inMinutes(20) }) });
    await assertSucceeds(accept(COURIER));
  });
});

describe('reviews', () => {
  const delivered = { status: 'delivered', courierID: COURIER, courierName: 'Carla', courierPhone: '0917' };
  const review = (extra: Record<string, unknown> = {}) => ({
    id: 'o1', orderID: 'o1', storeID: STORE, storeName: 'Burger Barn', customerID: CUSTOMER, customerName: 'Ana',
    courierID: COURIER, courierName: 'Carla', storeStars: 5, courierStars: 4, comment: 'Still hot',
    createdAt: Timestamp.now(), ...extra,
  });

  test('the customer rates a delivered order once', async () => {
    await seed(env, { 'orders/o1': order('o1', delivered) });
    const ref = doc(as(env, CUSTOMER), 'reviews/o1');
    await assertSucceeds(setDoc(ref, review()));
    await assertFails(setDoc(ref, review({ storeStars: 1 })));
  });

  test('only once it\'s finished, and only by its customer', async () => {
    await seed(env, { 'orders/o1': order('o1', { ...delivered, status: 'pickedUp' }) });
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'reviews/o1'), review()));
    await seed(env, { 'orders/o1': order('o1', delivered) });
    await assertFails(setDoc(doc(as(env, OTHER_CUSTOMER), 'reviews/o1'), review({ customerID: OTHER_CUSTOMER })));
    await assertFails(setDoc(doc(as(env, COURIER), 'reviews/o1'), review()));
  });

  test('stars are 1 to 5, and the courier is rated only when there was one', async () => {
    await seed(env, { 'orders/o1': order('o1', delivered) });
    const db = as(env, CUSTOMER);
    await assertFails(setDoc(doc(db, 'reviews/o1'), review({ storeStars: 6 })));
    await assertFails(setDoc(doc(db, 'reviews/o1'), review({ courierStars: null })));
    await assertFails(setDoc(doc(db, 'reviews/o1'), review({ comment: 'x'.repeat(501) })));
    await seed(env, { 'orders/o2': { ...pickup('o2'), status: 'delivered', storeStatus: 'ready' } });
    const pickupReview = review({ id: 'o2', orderID: 'o2', storeID: OWNED_STORE, courierID: null, courierName: null });
    await assertFails(setDoc(doc(db, 'reviews/o2'), pickupReview));
    const { courierID: _a, courierName: _b, courierStars: _c, ...noCourier } = pickupReview;
    await assertSucceeds(setDoc(doc(db, 'reviews/o2'), noCourier));
  });

  test('the customer, courier, store owners and admins read it', async () => {
    await seed(env, {
      'orders/o1': ownedOrder('o1', delivered),
      'reviews/o1': review({ storeID: OWNED_STORE }),
    });
    for (const uid of [CUSTOMER, COURIER, OWNER, ADMIN]) {
      await assertSucceeds(getDoc(doc(as(env, uid), 'reviews/o1')));
    }
    await assertFails(getDoc(doc(as(env, OTHER_CUSTOMER), 'reviews/o1')));
    await assertSucceeds(getDocs(query(collection(as(env, OWNER), 'reviews'), where('storeID', '==', OWNED_STORE))));
    // A review that doesn't exist yet: the app checks before offering "Rate this order".
    await assertSucceeds(getDoc(doc(as(env, CUSTOMER), 'reviews/o9')));
  });
});
