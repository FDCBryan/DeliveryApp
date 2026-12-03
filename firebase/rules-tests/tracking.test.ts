// Phase 3: the courier's live position and the customer ↔ courier chat.
import { afterAll, beforeAll, beforeEach, describe, test } from 'vitest';
import { assertFails, assertSucceeds, type RulesTestEnvironment } from '@firebase/rules-unit-testing';
import { Timestamp, addDoc, collection, deleteDoc, doc, getDoc, getDocs, setDoc, updateDoc } from 'firebase/firestore';
import { ADMIN, COURIER, CUSTOMER, OTHER_COURIER, OTHER_CUSTOMER, STORE, as, order, people, seed, startEnvironment, store } from './helpers';

let env: RulesTestEnvironment;
beforeAll(async () => { env = await startEnvironment(); });
afterAll(async () => { await env.cleanup(); });

const onTheWay = { status: 'accepted', courierID: COURIER, courierName: 'Carla', courierPhone: '0917 000 0003' };

async function seedOrder(extra: Record<string, unknown>) {
  await seed(env, { ...people(), [`stores/${STORE}`]: store(STORE), 'orders/o1': order('o1', extra) });
}

const position = (extra: Record<string, unknown> = {}) => ({
  latitude: 14.56, longitude: 121.03, updatedAt: Timestamp.now(), ...extra,
});
const message = (id: string, extra: Record<string, unknown> = {}) => ({
  id, senderID: CUSTOMER, senderName: 'Ana', text: 'Gate is on the left', sentAt: Timestamp.now(), ...extra,
});
const minutesAgo = (m: number) => Timestamp.fromMillis(Date.now() - m * 60_000);

beforeEach(async () => { await env.clearFirestore(); });

describe('courier position', () => {
  test('the assigned courier shares it while the order is on its way', async () => {
    await seedOrder(onTheWay);
    const ref = (uid: string) => doc(as(env, uid), 'orders/o1/tracking/courier');
    await assertSucceeds(setDoc(ref(COURIER), position()));
    await seed(env, { 'orders/o1': order('o1', { ...onTheWay, status: 'pickedUp' }) });
    await assertSucceeds(setDoc(ref(COURIER), position({ latitude: 14.57 })));
  });

  test('nobody else writes it', async () => {
    await seedOrder(onTheWay);
    for (const uid of [OTHER_COURIER, CUSTOMER, ADMIN]) {
      await assertFails(setDoc(doc(as(env, uid), 'orders/o1/tracking/courier'), position()));
    }
  });

  test('not before acceptance or after delivery', async () => {
    for (const extra of [{ status: 'placed' }, { ...onTheWay, status: 'delivered' }, { ...onTheWay, status: 'cancelled' }]) {
      await seedOrder(extra);
      await assertFails(setDoc(doc(as(env, COURIER), 'orders/o1/tracking/courier'), position()));
    }
  });

  test('only a fresh, valid position under the courier document', async () => {
    await seedOrder(onTheWay);
    const db = as(env, COURIER);
    await assertFails(setDoc(doc(db, 'orders/o1/tracking/courier'), position({ latitude: 91 })));
    await assertFails(setDoc(doc(db, 'orders/o1/tracking/courier'), position({ longitude: '121' })));
    await assertFails(setDoc(doc(db, 'orders/o1/tracking/courier'), position({ updatedAt: minutesAgo(10) })));
    await assertFails(setDoc(doc(db, 'orders/o1/tracking/courier'), position({ speed: 30 })));
    await assertFails(setDoc(doc(db, 'orders/o1/tracking/other'), position()));
    await assertSucceeds(setDoc(doc(db, 'orders/o1/tracking/courier'), position({ updatedAt: minutesAgo(1) })));
  });

  test('the customer and courier read it; nobody else does', async () => {
    await seedOrder(onTheWay);
    await seed(env, { 'orders/o1/tracking/courier': position() });
    await assertSucceeds(getDoc(doc(as(env, CUSTOMER), 'orders/o1/tracking/courier')));
    await assertSucceeds(getDoc(doc(as(env, COURIER), 'orders/o1/tracking/courier')));
    await assertFails(getDoc(doc(as(env, OTHER_CUSTOMER), 'orders/o1/tracking/courier')));
    await assertFails(getDoc(doc(as(env, OTHER_COURIER), 'orders/o1/tracking/courier')));
    await assertFails(getDoc(doc(as(env, null), 'orders/o1/tracking/courier')));
  });

  test('never deleted', async () => {
    await seedOrder(onTheWay);
    await seed(env, { 'orders/o1/tracking/courier': position() });
    await assertFails(deleteDoc(doc(as(env, COURIER), 'orders/o1/tracking/courier')));
  });
});

describe('order chat', () => {
  test('the customer and courier message each other while the order is on its way', async () => {
    await seedOrder(onTheWay);
    await assertSucceeds(setDoc(doc(as(env, CUSTOMER), 'orders/o1/messages/m1'), message('m1')));
    await assertSucceeds(setDoc(doc(as(env, COURIER), 'orders/o1/messages/m2'),
      message('m2', { senderID: COURIER, senderName: 'Carla', text: 'On my way' })));
  });

  test('nobody else joins in, or sends as someone else', async () => {
    await seedOrder(onTheWay);
    await assertFails(setDoc(doc(as(env, OTHER_CUSTOMER), 'orders/o1/messages/m1'), message('m1', { senderID: OTHER_CUSTOMER })));
    await assertFails(setDoc(doc(as(env, OTHER_COURIER), 'orders/o1/messages/m1'), message('m1', { senderID: OTHER_COURIER })));
    await assertFails(setDoc(doc(as(env, COURIER), 'orders/o1/messages/m1'), message('m1')));
  });

  test('closed before a courier accepts and after the order finishes', async () => {
    for (const extra of [{ status: 'placed' }, { ...onTheWay, status: 'delivered' }]) {
      await seedOrder(extra);
      await assertFails(setDoc(doc(as(env, CUSTOMER), 'orders/o1/messages/m1'), message('m1')));
    }
  });

  test('a message is 1 to 500 characters, sent now, under its own id', async () => {
    await seedOrder(onTheWay);
    const db = as(env, CUSTOMER);
    await assertFails(setDoc(doc(db, 'orders/o1/messages/m1'), message('m1', { text: '' })));
    await assertFails(setDoc(doc(db, 'orders/o1/messages/m1'), message('m1', { text: 'x'.repeat(501) })));
    await assertFails(setDoc(doc(db, 'orders/o1/messages/m1'), message('m1', { sentAt: minutesAgo(10) })));
    await assertFails(setDoc(doc(db, 'orders/o1/messages/m1'), message('other')));
    await assertFails(setDoc(doc(db, 'orders/o1/messages/m1'), message('m1', { read: true })));
    await assertSucceeds(setDoc(doc(db, 'orders/o1/messages/m1'), message('m1', { text: 'x'.repeat(500) })));
  });

  test('messages stay readable to the two of them after delivery', async () => {
    await seedOrder({ ...onTheWay, status: 'delivered' });
    await seed(env, { 'orders/o1/messages/m1': message('m1') });
    await assertSucceeds(getDocs(collection(as(env, CUSTOMER), 'orders/o1/messages')));
    await assertSucceeds(getDocs(collection(as(env, COURIER), 'orders/o1/messages')));
    await assertFails(getDocs(collection(as(env, OTHER_COURIER), 'orders/o1/messages')));
  });

  test('never edited or deleted', async () => {
    await seedOrder(onTheWay);
    await seed(env, { 'orders/o1/messages/m1': message('m1') });
    await assertFails(updateDoc(doc(as(env, CUSTOMER), 'orders/o1/messages/m1'), { text: 'Changed' }));
    await assertFails(deleteDoc(doc(as(env, CUSTOMER), 'orders/o1/messages/m1')));
  });

  test('an auto id must match the id field', async () => {
    await seedOrder(onTheWay);
    await assertFails(addDoc(collection(as(env, CUSTOMER), 'orders/o1/messages'), message('whatever')));
  });
});
