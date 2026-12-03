import { afterAll, beforeAll, beforeEach, describe, test } from 'vitest';
import { assertFails, assertSucceeds, type RulesTestEnvironment } from '@firebase/rules-unit-testing';
import {
  Bytes, Timestamp, collection, deleteDoc, doc, getDoc, getDocs, orderBy, query, setDoc, updateDoc, where,
} from 'firebase/firestore';
import {
  ADMIN, COURIER, CUSTOMER, OTHER_OWNER, OWNED_STORE, OWNER, PENDING_OWNER, STORE,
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

const later = () => Timestamp.fromMillis(Date.now() + 1000);
const ownedOrder = (id: string, extra: Record<string, unknown> = {}) =>
  order(id, { storeID: OWNED_STORE, storeName: 'Owned Grill', storeStatus: 'new', ...extra });

describe('signing up as a store owner', () => {
  test('a new user can create a storeOwner profile', async () => {
    await assertSucceeds(setDoc(doc(as(env, 'new-owner'), 'users/new-owner'),
      { id: 'new-owner', role: 'storeOwner', name: 'Nina', phone: '0917' }));
  });

  test('a store owner cannot add themselves to a store', async () => {
    await assertFails(updateDoc(doc(as(env, PENDING_OWNER), `stores/${STORE}`), { ownerIDs: [PENDING_OWNER] }));
  });

  test('admins link owners to a store', async () => {
    await assertSucceeds(updateDoc(doc(as(env, ADMIN), `stores/${STORE}`), { ownerIDs: [PENDING_OWNER] }));
  });

  test('admins can list store-owner accounts', async () => {
    await assertSucceeds(getDocs(query(collection(as(env, ADMIN), 'users'), where('role', '==', 'storeOwner'))));
    await assertFails(getDocs(query(collection(as(env, OWNER), 'users'), where('role', '==', 'storeOwner'))));
  });
});

describe('an owner editing their store', () => {
  test('can change details, hours and opening', async () => {
    const db = as(env, OWNER);
    await assertSucceeds(updateDoc(doc(db, `stores/${OWNED_STORE}`), { tagline: 'New tagline', isOpen: false }));
    await assertSucceeds(updateDoc(doc(db, `stores/${OWNED_STORE}`),
      { hours: { '1': [{ open: 600, close: 1260 }] } }));
  });

  test('cannot feature the store or change its owners', async () => {
    const db = as(env, OWNER);
    await assertFails(updateDoc(doc(db, `stores/${OWNED_STORE}`), { isFeatured: true }));
    await assertFails(updateDoc(doc(db, `stores/${OWNED_STORE}`), { ownerIDs: [OWNER, OTHER_OWNER] }));
  });

  test('still needs a pin to open', async () => {
    await assertFails(updateDoc(doc(as(env, OWNER), `stores/${OWNED_STORE}`), { address: { line: 'No pin' } }));
  });

  test('cannot edit or delete other stores', async () => {
    await assertFails(updateDoc(doc(as(env, OWNER), `stores/${STORE}`), { tagline: 'Hi' }));
    await assertFails(updateDoc(doc(as(env, OTHER_OWNER), `stores/${OWNED_STORE}`), { tagline: 'Hi' }));
    await assertFails(deleteDoc(doc(as(env, OWNER), `stores/${OWNED_STORE}`)));
  });

  test('edits their own menu and logo only', async () => {
    const item = (storeID: string) => ({ id: 'm1', storeID, name: 'Fries', price: 9900, isAvailable: true });
    const logo = { image: Bytes.fromUint8Array(new Uint8Array(500)), contentType: 'image/jpeg', version: 2 };
    const db = as(env, OWNER);
    await assertSucceeds(setDoc(doc(db, `stores/${OWNED_STORE}/menu/m1`), item(OWNED_STORE)));
    await assertSucceeds(deleteDoc(doc(db, `stores/${OWNED_STORE}/menu/m1`)));
    await assertSucceeds(setDoc(doc(db, `storeLogos/${OWNED_STORE}`), logo));
    await assertFails(setDoc(doc(db, `stores/${STORE}/menu/m1`), item(STORE)));
    await assertFails(setDoc(doc(db, `storeLogos/${STORE}`), logo));
  });
});

describe('placing an order at a store with owners', () => {
  test('the order starts as new for the store', async () => {
    await assertSucceeds(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), ownedOrder('o1')));
  });

  test('the store step cannot be skipped', async () => {
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), ownedOrder('o1', { storeStatus: 'ready' })));
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o2'), ownedOrder('o2', { storeStatus: null })));
  });

  test('a store without owners has no store step', async () => {
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), order('o1', { storeStatus: 'new' })));
  });
});

describe('the store handling an order', () => {
  beforeEach(async () => { await seed(env, { 'orders/o1': ownedOrder('o1') }); });

  const storeStep = (uid: string, storeStatus: string, extra: Record<string, unknown> = {}) =>
    updateDoc(doc(as(env, uid), 'orders/o1'), { storeStatus, updatedAt: later(), ...extra });

  const accept = () => updateDoc(doc(as(env, COURIER), 'orders/o1'), {
    status: 'accepted', courierID: COURIER, courierName: 'Carla', courierPhone: '0917', updatedAt: later(),
  });

  test('the owner reads the store\'s orders; other owners do not', async () => {
    await assertSucceeds(getDoc(doc(as(env, OWNER), 'orders/o1')));
    await assertSucceeds(getDocs(query(collection(as(env, OWNER), 'orders'),
      where('storeID', '==', OWNED_STORE), orderBy('createdAt', 'desc'))));
    await assertFails(getDoc(doc(as(env, OTHER_OWNER), 'orders/o1')));
    await assertFails(getDocs(query(collection(as(env, OTHER_OWNER), 'orders'), where('storeID', '==', OWNED_STORE))));
  });

  test('couriers cannot accept until the store confirms', async () => {
    await assertFails(accept());
    await assertSucceeds(storeStep(OWNER, 'preparing'));
    await assertSucceeds(accept());
  });

  test('the courier cannot pick up until the store marks it ready', async () => {
    await seed(env, { 'orders/o1': ownedOrder('o1', { storeStatus: 'preparing' }) });
    await assertSucceeds(accept());
    const pickUp = () => updateDoc(doc(as(env, COURIER), 'orders/o1'), { status: 'pickedUp', updatedAt: later() });
    await assertFails(pickUp());
    await assertSucceeds(storeStep(OWNER, 'ready'));
    await assertSucceeds(pickUp());
  });

  test('steps go in order and only by an owner', async () => {
    await assertFails(storeStep(OWNER, 'ready'));
    await assertFails(storeStep(OTHER_OWNER, 'preparing'));
    await assertFails(storeStep(CUSTOMER, 'preparing'));
    await assertFails(storeStep(COURIER, 'preparing'));
  });

  test('the store cannot change anything else', async () => {
    await assertFails(storeStep(OWNER, 'preparing', { total: 1 }));
    await assertFails(storeStep(OWNER, 'preparing', { status: 'accepted' }));
  });

  test('the store can reject a new order, which cancels it', async () => {
    await assertFails(updateDoc(doc(as(env, OWNER), 'orders/o1'), { storeStatus: 'rejected', updatedAt: later() }));
    await assertSucceeds(updateDoc(doc(as(env, OWNER), 'orders/o1'),
      { status: 'cancelled', storeStatus: 'rejected', updatedAt: later() }));
  });

  test('the store cannot reject once it has confirmed', async () => {
    await assertSucceeds(storeStep(OWNER, 'preparing'));
    await assertFails(updateDoc(doc(as(env, OWNER), 'orders/o1'),
      { status: 'cancelled', storeStatus: 'rejected', updatedAt: later() }));
  });

  test('the customer can cancel only before the store confirms', async () => {
    const cancel = () => updateDoc(doc(as(env, CUSTOMER), 'orders/o1'), { status: 'cancelled', updatedAt: later() });
    await assertSucceeds(storeStep(OWNER, 'preparing'));
    await assertFails(cancel());
    await seed(env, { 'orders/o2': ownedOrder('o2') });
    await assertSucceeds(updateDoc(doc(as(env, CUSTOMER), 'orders/o2'), { status: 'cancelled', updatedAt: later() }));
  });
});

describe('store hours', () => {
  /** Manila weekday (1 = Monday) and minute of the day, like the rules compute them. */
  function manilaNow() {
    const t = new Date(Date.now() + 8 * 3600 * 1000);
    return { day: ((t.getUTCDay() + 6) % 7) + 1, minute: t.getUTCHours() * 60 + t.getUTCMinutes() };
  }

  const allDays = (ranges: (day: number) => { open: number; close: number }[]) =>
    Object.fromEntries([1, 2, 3, 4, 5, 6, 7].map((d) => [String(d), ranges(d)]));

  test('orders are accepted during opening hours', async () => {
    await seed(env, { [`stores/${STORE}`]: store(STORE, { hours: allDays(() => [{ open: 0, close: 1440 }]) }) });
    await assertSucceeds(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), order('o1')));
  });

  test('the second range of the day counts too', async () => {
    const hours = allDays(() => [{ open: 0, close: 0 }, { open: 0, close: 1440 }]);
    await seed(env, { [`stores/${STORE}`]: store(STORE, { hours }) });
    await assertSucceeds(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), order('o1')));
  });

  test('orders are refused on a day the store is closed', async () => {
    const { day } = manilaNow();
    const hours = allDays((d) => (d === day ? [] : [{ open: 0, close: 1440 }]));
    await seed(env, { [`stores/${STORE}`]: store(STORE, { hours }) });
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), order('o1')));
  });

  test('orders are refused outside today\'s hours', async () => {
    const { day, minute } = manilaNow();
    // Open only during a window that has already ended (or, just after midnight, not begun).
    const range = minute >= 10 ? { open: 0, close: minute - 5 } : { open: minute + 30, close: 1440 };
    const hours = allDays((d) => (d === day ? [range] : [{ open: 0, close: 1440 }]));
    await seed(env, { [`stores/${STORE}`]: store(STORE, { hours }) });
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), order('o1')));
  });

  test('the open switch still wins over the hours', async () => {
    await seed(env, { [`stores/${STORE}`]: store(STORE, { isOpen: false, hours: allDays(() => [{ open: 0, close: 1440 }]) }) });
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), order('o1')));
  });
});
