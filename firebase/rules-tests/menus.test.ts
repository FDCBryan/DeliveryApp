// Phase 2: item options, notes on orders, favourite stores.
import { afterAll, beforeAll, beforeEach, describe, test } from 'vitest';
import { assertFails, assertSucceeds, type RulesTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, setDoc, updateDoc } from 'firebase/firestore';
import { ADMIN, COURIER, CUSTOMER, STORE, as, order, people, seed, startEnvironment, store } from './helpers';

let env: RulesTestEnvironment;
beforeAll(async () => { env = await startEnvironment(); });
afterAll(async () => { await env.cleanup(); });
beforeEach(async () => {
  await env.clearFirestore();
  await seed(env, { ...people(), [`stores/${STORE}`]: store(STORE) });
});

const size = {
  id: 'size', name: 'Size', minChoices: 1, maxChoices: 1,
  options: [{ id: 's', name: 'Small', price: 0 }, { id: 'l', name: 'Large', price: 5000 }],
};
const menuItem = (extra: Record<string, unknown> = {}) => ({
  id: 'm1', storeID: STORE, name: 'Burger', price: 19900, isAvailable: true,
  category: 'Burgers', details: '', isPopular: false, sortOrder: 0, ...extra,
});

describe('menu item options', () => {
  test('admins save items with option groups', async () => {
    await assertSucceeds(setDoc(doc(as(env, ADMIN), `stores/${STORE}/menu/m1`), menuItem({ optionGroups: [size] })));
    await assertSucceeds(setDoc(doc(as(env, ADMIN), `stores/${STORE}/menu/m2`), menuItem({ id: 'm2', optionGroups: [] })));
  });

  test('option groups must be a short list', async () => {
    await assertFails(setDoc(doc(as(env, ADMIN), `stores/${STORE}/menu/m1`), menuItem({ optionGroups: size })));
    const many = Array.from({ length: 11 }, (_, i) => ({ ...size, id: `g${i}` }));
    await assertFails(setDoc(doc(as(env, ADMIN), `stores/${STORE}/menu/m1`), menuItem({ optionGroups: many })));
  });
});

describe('order notes and options', () => {
  test('an order can carry options, item notes and a note for the store', async () => {
    const items = [{ menuItemID: 'm1', name: 'Burger', unitPrice: 24900, quantity: 1,
      options: [{ group: 'Size', name: 'Large', price: 5000 }], note: 'No onions' }];
    const o = order('o1', { items, subtotal: 24900, storeNote: 'Extra napkins' });
    await assertSucceeds(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), { ...o, total: 24900 + o.deliveryFee }));
  });

  test('the store note is text of at most 300 characters', async () => {
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), order('o1', { storeNote: 'x'.repeat(301) })));
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), order('o1', { storeNote: 42 })));
    await assertSucceeds(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), order('o1', { storeNote: 'x'.repeat(300) })));
  });

  test('an order has at most 50 lines', async () => {
    const line = { menuItemID: 'm1', name: 'Burger', unitPrice: 0, quantity: 1 };
    await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), order('o1', { items: Array(51).fill(line), subtotal: 0, total: order('o1').deliveryFee })));
  });

  test('nobody edits the note after placing', async () => {
    await assertSucceeds(setDoc(doc(as(env, CUSTOMER), 'orders/o1'), order('o1', { storeNote: 'Gate code 1234' })));
    await assertFails(updateDoc(doc(as(env, CUSTOMER), 'orders/o1'), { storeNote: 'Changed' }));
  });
});

describe('favourite stores', () => {
  test('a customer saves their own favourites', async () => {
    await assertSucceeds(updateDoc(doc(as(env, CUSTOMER), `users/${CUSTOMER}`), { favoriteStoreIDs: [STORE] }));
    await assertSucceeds(updateDoc(doc(as(env, CUSTOMER), `users/${CUSTOMER}`), { favoriteStoreIDs: [] }));
  });

  test('not on someone else\'s profile', async () => {
    await assertFails(updateDoc(doc(as(env, COURIER), `users/${CUSTOMER}`), { favoriteStoreIDs: [STORE] }));
  });

  test('favourites are a list of at most 50', async () => {
    await assertFails(updateDoc(doc(as(env, CUSTOMER), `users/${CUSTOMER}`), { favoriteStoreIDs: STORE }));
    const many = Array.from({ length: 51 }, (_, i) => `store-${i}`);
    await assertFails(updateDoc(doc(as(env, CUSTOMER), `users/${CUSTOMER}`), { favoriteStoreIDs: many }));
  });
});
