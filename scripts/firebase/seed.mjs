// Loads firebase/seed-data.json (the app's sample data) into Firestore.
//
//   Emulator (default, safe):  npm run seed:emulator
//     → stores, menus, demo accounts (Auth emulator) and sample orders.
//
//   Real project:  GOOGLE_APPLICATION_CREDENTIALS=key.json GCLOUD_PROJECT=<id> node seed.mjs --production
//     → stores and menus only. Never creates demo accounts or orders outside the emulator.
import { readFileSync } from 'node:fs';
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';

const onEmulator = Boolean(process.env.FIRESTORE_EMULATOR_HOST);
const production = process.argv.includes('--production');
if (!onEmulator && !production) {
  console.error('Refusing to seed: FIRESTORE_EMULATOR_HOST is not set. Use `npm run seed:emulator`,');
  console.error('or pass --production to load stores and menus into a real project.');
  process.exit(1);
}

const projectId = process.env.GCLOUD_PROJECT ?? 'demo-deliveryapp';
initializeApp({ projectId });
const db = getFirestore();
const seed = JSON.parse(readFileSync(new URL('../../firebase/seed-data.json', import.meta.url), 'utf8'));

// Sample order times are relative to when the data was exported; shift them to "now".
const shiftMs = Date.now() - Date.parse(seed.exportedAt);
const timestamp = (iso) => Timestamp.fromMillis(Date.parse(iso) + shiftMs);

const batch = db.batch();
for (const store of seed.stores) {
  batch.set(db.doc(`stores/${store.id}`), store);
}
for (const item of seed.menuItems) {
  batch.set(db.doc(`stores/${item.storeID}/menu/${item.id}`), item);
}

if (onEmulator) {
  const auth = getAuth();
  for (const { email, password, user } of seed.demoAccounts) {
    try {
      await auth.createUser({ uid: user.id, email, password, displayName: user.name });
    } catch (error) {
      if (error.code !== 'auth/uid-already-exists' && error.code !== 'auth/email-already-exists') throw error;
    }
    batch.set(db.doc(`users/${user.id}`), user);
  }
  for (const order of seed.orders) {
    batch.set(db.doc(`orders/${order.id}`), {
      ...order,
      createdAt: timestamp(order.createdAt),
      updatedAt: timestamp(order.updatedAt),
    });
  }
  // The demo courier's delivered order isn't active, so they start free to accept.
}

await batch.commit();
console.log(
  `Seeded ${seed.stores.length} stores and ${seed.menuItems.length} menu items` +
  (onEmulator ? `, ${seed.demoAccounts.length} demo accounts and ${seed.orders.length} orders` : '') +
  ` into ${onEmulator ? 'the emulator' : projectId}.`
);
