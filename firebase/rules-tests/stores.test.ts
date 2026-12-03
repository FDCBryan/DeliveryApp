import { afterAll, beforeAll, beforeEach, describe, test } from 'vitest';
import { assertFails, assertSucceeds, type RulesTestEnvironment } from '@firebase/rules-unit-testing';
import { Bytes, deleteDoc, doc, getDoc, setDoc, updateDoc } from 'firebase/firestore';
import { ADMIN, COURIER, CUSTOMER, STORE, as, people, seed, startEnvironment, store } from './helpers';

let env: RulesTestEnvironment;
beforeAll(async () => { env = await startEnvironment(); });
afterAll(async () => { await env.cleanup(); });
beforeEach(async () => {
  await env.clearFirestore();
  await seed(env, { ...people(), [`stores/${STORE}`]: store(STORE) });
});

describe('admins', () => {
  test('nobody can make themselves an admin', async () => {
    await assertFails(setDoc(doc(as(env, CUSTOMER), `admins/${CUSTOMER}`), {}));
  });

  test('a user can check whether they are an admin, but not others', async () => {
    await assertSucceeds(getDoc(doc(as(env, ADMIN), `admins/${ADMIN}`)));
    await assertFails(getDoc(doc(as(env, CUSTOMER), `admins/${ADMIN}`)));
  });
});

describe('stores and menus', () => {
  test('signed-in users read stores; visitors do not', async () => {
    await assertSucceeds(getDoc(doc(as(env, CUSTOMER), `stores/${STORE}`)));
    await assertFails(getDoc(doc(as(env, null), `stores/${STORE}`)));
  });

  test('only admins create and delete stores', async () => {
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'stores/new'), store('new')));
    await assertSucceeds(setDoc(doc(as(env, ADMIN), 'stores/new'), store('new')));
    await assertFails(deleteDoc(doc(as(env, COURIER), 'stores/new')));
    await assertSucceeds(deleteDoc(doc(as(env, ADMIN), 'stores/new')));
  });

  test('an open store needs a pin', async () => {
    await assertFails(setDoc(doc(as(env, ADMIN), 'stores/new'), store('new', { address: { line: 'No pin' } })));
    await assertSucceeds(setDoc(doc(as(env, ADMIN), 'stores/new'),
      store('new', { address: { line: 'No pin' }, isOpen: false })));
  });

  test('the delivery time must be 5–180 minutes', async () => {
    await assertFails(updateDoc(doc(as(env, ADMIN), `stores/${STORE}`), { deliveryMinutes: 2 }));
    await assertFails(updateDoc(doc(as(env, ADMIN), `stores/${STORE}`), { deliveryMinutes: 181 }));
  });

  test('only admins edit menus, with whole-centavo prices', async () => {
    const item = { id: 'm1', storeID: STORE, name: 'Burger', price: 19900, isAvailable: true };
    await assertFails(setDoc(doc(as(env, CUSTOMER), `stores/${STORE}/menu/m1`), item));
    await assertSucceeds(setDoc(doc(as(env, ADMIN), `stores/${STORE}/menu/m1`), item));
    await assertFails(setDoc(doc(as(env, ADMIN), `stores/${STORE}/menu/m2`), { ...item, id: 'm2', price: -1 }));
  });

  test('logos must be JPEG or PNG and at most 200 KB', async () => {
    const logo = (size: number, contentType = 'image/png') =>
      ({ image: Bytes.fromUint8Array(new Uint8Array(size)), contentType, version: 1 });
    await assertSucceeds(setDoc(doc(as(env, ADMIN), `storeLogos/${STORE}`), logo(1000)));
    await assertFails(setDoc(doc(as(env, ADMIN), `storeLogos/${STORE}`), logo(1000, 'image/gif')));
    await assertFails(setDoc(doc(as(env, ADMIN), `storeLogos/${STORE}`), logo(201 * 1024)));
    await assertFails(setDoc(doc(as(env, CUSTOMER), `storeLogos/${STORE}`), logo(1000)));
  });
});

describe('delivery rates', () => {
  const rates = { baseFee: 4900, includedKm: 3, perKmFee: 1000, maxKm: 10 };

  test('only admins save rates, within range', async () => {
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'config/delivery'), rates));
    await assertSucceeds(setDoc(doc(as(env, ADMIN), 'config/delivery'), rates));
    await assertFails(setDoc(doc(as(env, ADMIN), 'config/delivery'), { ...rates, maxKm: 60 }));
    await assertFails(setDoc(doc(as(env, ADMIN), 'config/delivery'), { ...rates, includedKm: 20 }));
  });
});

describe('profiles', () => {
  test('a new user creates their own profile as a customer or courier', async () => {
    const profile = (role: string) => ({ id: 'new-user', role, name: 'New', phone: '0917' });
    await assertSucceeds(setDoc(doc(as(env, 'new-user'), 'users/new-user'), profile('courier')));
    await assertFails(setDoc(doc(as(env, 'other-new'), 'users/other-new'), { ...profile('admin'), id: 'other-new' }));
  });

  test('the role cannot change later', async () => {
    await assertFails(updateDoc(doc(as(env, CUSTOMER), `users/${CUSTOMER}`), { role: 'courier' }));
    await assertSucceeds(updateDoc(doc(as(env, CUSTOMER), `users/${CUSTOMER}`), { name: 'Ana R.' }));
  });

  test('profiles are private, except to admins', async () => {
    await assertFails(getDoc(doc(as(env, COURIER), `users/${CUSTOMER}`)));
    await assertSucceeds(getDoc(doc(as(env, ADMIN), `users/${CUSTOMER}`)));
  });
});
