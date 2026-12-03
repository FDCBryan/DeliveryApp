import { afterAll, beforeAll, beforeEach, describe, test } from 'vitest';
import { assertFails, assertSucceeds, type RulesTestEnvironment } from '@firebase/rules-unit-testing';
import { collection, doc, getDoc, getDocs, query, setDoc, updateDoc, where, Timestamp } from 'firebase/firestore';
import {
  ADMIN, COURIER, CUSTOMER, FAR_PIN, OTHER_COURIER, OTHER_CUSTOMER, STORE,
  as, order, people, seed, startEnvironment, store,
} from './helpers';

let env: RulesTestEnvironment;
beforeAll(async () => { env = await startEnvironment(); });
afterAll(async () => { await env.cleanup(); });
beforeEach(async () => {
  await env.clearFirestore();
  await seed(env, { ...people(), [`stores/${STORE}`]: store(STORE) });
});

const later = () => Timestamp.fromMillis(Date.now() + 1000);

describe('placing an order', () => {
  test('a customer can place a correctly priced order at an open store', async () => {
    await assertSucceeds(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), order('o1')));
  });

  test('a courier cannot place an order', async () => {
    await assertFails(setDoc(doc(as(env, COURIER), 'orders/o1'), order('o1', { customerID: COURIER })));
  });

  test('a customer cannot place an order for someone else', async () => {
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), order('o1', { customerID: OTHER_CUSTOMER })));
  });

  test('the store must be open', async () => {
    await seed(env, { [`stores/${STORE}`]: store(STORE, { isOpen: false }) });
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), order('o1')));
  });

  test('the delivery fee must match the distance', async () => {
    const o = order('o1');
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), { ...o, deliveryFee: 100, total: o.subtotal + 100 }));
  });

  test('the distance cannot be faked', async () => {
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), order('o1', { distanceKm: 0.5 })));
  });

  test('an address beyond the maximum distance is refused', async () => {
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o1'),
      order('o1', { deliveryAddress: { line: 'Far away', ...FAR_PIN } })));
  });

  test('the total must be subtotal + fee', async () => {
    const o = order('o1');
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), { ...o, total: o.total - 100 }));
  });

  test('a new order cannot already have a courier', async () => {
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), order('o1', { courierID: COURIER })));
  });
});

describe('courier flow', () => {
  beforeEach(async () => { await seed(env, { 'orders/o1': order('o1') }); });

  const accept = (uid: string) => updateDoc(doc(as(env, uid), 'orders/o1'), {
    status: 'accepted', courierID: uid, courierName: 'Carla', courierPhone: '0917', updatedAt: later(),
  });

  test('a courier can accept a placed order for themselves', async () => {
    await assertSucceeds(accept(COURIER));
  });

  test('a customer cannot accept an order', async () => {
    await assertFails(accept(CUSTOMER));
  });

  test('a courier cannot accept for another courier', async () => {
    await assertFails(updateDoc(doc(as(env, COURIER), 'orders/o1'), {
      status: 'accepted', courierID: OTHER_COURIER, updatedAt: later(),
    }));
  });

  test('a second courier cannot take an accepted order', async () => {
    await assertSucceeds(accept(COURIER));
    await assertFails(accept(OTHER_COURIER));
  });

  test('accepting cannot change other fields', async () => {
    await assertFails(updateDoc(doc(as(env, COURIER), 'orders/o1'), {
      status: 'accepted', courierID: COURIER, updatedAt: later(), total: 1,
    }));
  });

  test('only the assigned courier moves it to picked up and delivered', async () => {
    await assertSucceeds(accept(COURIER));
    await assertFails(updateDoc(doc(as(env, OTHER_COURIER), 'orders/o1'), { status: 'pickedUp', updatedAt: later() }));
    await assertSucceeds(updateDoc(doc(as(env, COURIER), 'orders/o1'), { status: 'pickedUp', updatedAt: later() }));
    await assertSucceeds(updateDoc(doc(as(env, COURIER), 'orders/o1'), { status: 'delivered', updatedAt: later() }));
  });

  test('steps cannot be skipped', async () => {
    await assertSucceeds(accept(COURIER));
    await assertFails(updateDoc(doc(as(env, COURIER), 'orders/o1'), { status: 'delivered', updatedAt: later() }));
  });
});

describe('cancelling', () => {
  beforeEach(async () => { await seed(env, { 'orders/o1': order('o1') }); });

  test('the customer can cancel while it is placed', async () => {
    await assertSucceeds(updateDoc(doc(as(env, CUSTOMER), 'orders/o1'), { status: 'cancelled', updatedAt: later() }));
  });

  test('another customer cannot cancel it', async () => {
    await assertFails(updateDoc(doc(as(env, OTHER_CUSTOMER), 'orders/o1'), { status: 'cancelled', updatedAt: later() }));
  });

  test('the customer cannot cancel once a courier accepted', async () => {
    await seed(env, { 'orders/o1': order('o1', { status: 'accepted', courierID: COURIER }) });
    await assertFails(updateDoc(doc(as(env, CUSTOMER), 'orders/o1'), { status: 'cancelled', updatedAt: later() }));
  });
});

describe('reading orders', () => {
  beforeEach(async () => {
    await seed(env, {
      'orders/placed': order('placed'),
      'orders/taken': order('taken', { status: 'accepted', courierID: OTHER_COURIER }),
    });
  });

  test('a customer reads their own orders only', async () => {
    const db = as(env, CUSTOMER);
    await assertSucceeds(getDocs(query(collection(db, 'orders'), where('customerID', '==', CUSTOMER))));
    await assertFails(getDoc(doc(as(env, OTHER_CUSTOMER), 'orders/placed')));
  });

  test('couriers read waiting orders and their own, not other couriers\' orders', async () => {
    const db = as(env, COURIER);
    await assertSucceeds(getDocs(query(collection(db, 'orders'), where('status', '==', 'placed'))));
    await assertSucceeds(getDoc(doc(db, 'orders/placed')));
    await assertFails(getDoc(doc(db, 'orders/taken')));
    await assertSucceeds(getDoc(doc(as(env, OTHER_COURIER), 'orders/taken')));
  });

  test('admins read every order', async () => {
    await assertSucceeds(getDocs(collection(as(env, ADMIN), 'orders')));
  });

  test('signed-out visitors read nothing', async () => {
    await assertFails(getDoc(doc(as(env, null), 'orders/placed')));
  });
});
