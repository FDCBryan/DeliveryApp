import {
  Bytes,
  Timestamp,
  collection,
  deleteDoc,
  doc,
  getCountFromServer,
  getDoc,
  getDocs,
  limit,
  onSnapshot,
  orderBy,
  query,
  setDoc,
  updateDoc,
  where,
  writeBatch,
  type DocumentData,
} from 'firebase/firestore';
import { firebase } from './firebase';
import { STANDARD_SETTINGS, type DeliverySettings } from './delivery';
import type { MenuItem, Order, OrderStatus, Review, Store, StoreStatus, UserProfile } from './types';

// Collection names match the app's FirestorePath.
const STORES = 'stores';
const MENU = 'menu';
const LOGOS = 'storeLogos';
const ORDERS = 'orders';
const USERS = 'users';
const ADMINS = 'admins';
const CONFIG = 'config';
const DELIVERY_SETTINGS = 'delivery';
const REVIEWS = 'reviews';

const db = () => firebase().db;

// ── Admins ───────────────────────────────────────────────────────────────
export async function isAdmin(uid: string): Promise<boolean> {
  return (await getDoc(doc(db(), ADMINS, uid))).exists();
}

// ── Profiles and store owners ────────────────────────────────────────────
export async function getProfile(uid: string): Promise<UserProfile | null> {
  const snapshot = await getDoc(doc(db(), USERS, uid));
  return snapshot.exists() ? { ...(snapshot.data() as UserProfile), id: uid } : null;
}

/** Store owners sign up here; an admin then links them to their store. */
export async function createOwnerProfile(uid: string, name: string, phone: string): Promise<void> {
  const profile: UserProfile = { id: uid, role: 'storeOwner', name: name.trim(), phone: phone.trim() };
  await setDoc(doc(db(), USERS, uid), profile);
}

/** Every store-owner account (admins only), for linking owners to stores. */
export async function listOwnerAccounts(): Promise<UserProfile[]> {
  const snapshot = await getDocs(query(collection(db(), USERS), where('role', '==', 'storeOwner')));
  return snapshot.docs
    .map((d) => ({ ...(d.data() as UserProfile), id: d.id }))
    .sort((a, b) => a.name.localeCompare(b.name));
}

export async function storesOwnedBy(uid: string): Promise<Store[]> {
  const snapshot = await getDocs(query(collection(db(), STORES), where('ownerIDs', 'array-contains', uid)));
  return snapshot.docs
    .map((d) => ({ ...(d.data() as Store), id: d.id }))
    .sort((a, b) => a.name.localeCompare(b.name));
}

/** Every courier account (admins only), newest sign-ups waiting for approval first. */
export async function listCouriers(): Promise<UserProfile[]> {
  const snapshot = await getDocs(query(collection(db(), USERS), where('role', '==', 'courier')));
  return snapshot.docs
    .map((d) => ({ ...(d.data() as UserProfile), id: d.id }))
    .sort((a, b) => Number(Boolean(a.isApproved)) - Number(Boolean(b.isApproved)) || a.name.localeCompare(b.name));
}

/** Admins only. Taking approval away also takes the courier offline. */
export async function setCourierApproved(uid: string, approved: boolean): Promise<void> {
  await updateDoc(doc(db(), USERS, uid), approved ? { isApproved: true } : { isApproved: false, isOnline: false });
}

/** Admins only. */
export async function setStoreOwners(storeID: string, ownerIDs: string[]): Promise<void> {
  await updateDoc(doc(db(), STORES, storeID), { ownerIDs });
}

// ── Stores ───────────────────────────────────────────────────────────────
export async function listStores(): Promise<Store[]> {
  const snapshot = await getDocs(collection(db(), STORES));
  return snapshot.docs
    .map((d) => ({ ...(d.data() as Store), id: d.id }))
    .sort((a, b) => a.name.localeCompare(b.name));
}

export async function getStore(id: string): Promise<Store | null> {
  const snapshot = await getDoc(doc(db(), STORES, id));
  return snapshot.exists() ? { ...(snapshot.data() as Store), id } : null;
}

/** Writes the whole store document (fields left out, like a removed logoVersion, are dropped). */
export async function saveStore(store: Store): Promise<void> {
  await setDoc(doc(db(), STORES, store.id), store);
}

export async function setStoreFlag(id: string, flag: 'isOpen' | 'isFeatured', value: boolean): Promise<void> {
  await updateDoc(doc(db(), STORES, id), { [flag]: value });
}

/** Deletes the store, its menu and its logo. */
export async function deleteStore(id: string): Promise<void> {
  const menu = await getDocs(collection(db(), STORES, id, MENU));
  const batch = writeBatch(db());
  menu.docs.forEach((d) => batch.delete(d.ref));
  batch.delete(doc(db(), LOGOS, id));
  batch.delete(doc(db(), STORES, id));
  await batch.commit();
}

// ── Logos ────────────────────────────────────────────────────────────────
export async function getLogo(storeID: string): Promise<{ bytes: Uint8Array; contentType: string } | null> {
  const snapshot = await getDoc(doc(db(), LOGOS, storeID));
  if (!snapshot.exists()) return null;
  const data = snapshot.data();
  return { bytes: (data.image as Bytes).toUint8Array(), contentType: data.contentType as string };
}

/** Saves the logo bytes and returns the new version to put on the store. */
export async function saveLogo(storeID: string, bytes: Uint8Array, contentType: string): Promise<number> {
  const version = Date.now();
  await setDoc(doc(db(), LOGOS, storeID), { image: Bytes.fromUint8Array(bytes), contentType, version });
  return version;
}

export async function deleteLogo(storeID: string): Promise<void> {
  await deleteDoc(doc(db(), LOGOS, storeID));
}

// ── Menu ─────────────────────────────────────────────────────────────────
export async function listMenu(storeID: string): Promise<MenuItem[]> {
  const snapshot = await getDocs(query(collection(db(), STORES, storeID, MENU), orderBy('sortOrder')));
  return snapshot.docs.map((d) => ({ ...(d.data() as MenuItem), id: d.id }));
}

export function newMenuItemID(storeID: string): string {
  return doc(collection(db(), STORES, storeID, MENU)).id;
}

export async function saveMenuItem(item: MenuItem): Promise<void> {
  await setDoc(doc(db(), STORES, item.storeID, MENU, item.id), item);
}

export async function deleteMenuItem(item: MenuItem): Promise<void> {
  await deleteDoc(doc(db(), STORES, item.storeID, MENU, item.id));
}

/** Rewrites sortOrder 0…n-1 in the given order. */
export async function saveMenuOrder(items: MenuItem[]): Promise<void> {
  const batch = writeBatch(db());
  items.forEach((item, index) => {
    batch.update(doc(db(), STORES, item.storeID, MENU, item.id), { sortOrder: index });
  });
  await batch.commit();
}

// ── Orders and dashboard ─────────────────────────────────────────────────
function toOrder(id: string, data: DocumentData): Order {
  return {
    ...(data as Order),
    id,
    createdAt: (data.createdAt as Timestamp).toDate(),
    updatedAt: (data.updatedAt as Timestamp).toDate(),
    scheduledFor: data.scheduledFor ? (data.scheduledFor as Timestamp).toDate() : undefined,
  };
}

/** A store's latest orders, live. Returns the function that stops listening. */
export function watchStoreOrders(
  storeID: string,
  onChange: (orders: Order[]) => void,
  onError: (error: Error) => void,
  count = 50,
): () => void {
  const q = query(collection(db(), ORDERS), where('storeID', '==', storeID), orderBy('createdAt', 'desc'), limit(count));
  return onSnapshot(q, (snapshot) => onChange(snapshot.docs.map((d) => toOrder(d.id, d.data()))), onError);
}

/** The store confirms (preparing) or finishes (ready) an order. */
export async function setStoreStatus(orderID: string, storeStatus: Exclude<StoreStatus, 'rejected'>): Promise<void> {
  await updateDoc(doc(db(), ORDERS, orderID), { storeStatus, updatedAt: Timestamp.now() });
}

/** The customer has collected a pickup order. */
export async function markCollected(orderID: string): Promise<void> {
  await updateDoc(doc(db(), ORDERS, orderID), { status: 'delivered', updatedAt: Timestamp.now() });
}

/** The store declines a new order, which cancels it. */
export async function rejectOrder(orderID: string): Promise<void> {
  await updateDoc(doc(db(), ORDERS, orderID), { status: 'cancelled', storeStatus: 'rejected', updatedAt: Timestamp.now() });
}

/** Orders created since `since`, newest first (single-field index, no setup needed). */
export async function ordersSince(since: Date): Promise<Order[]> {
  const snapshot = await getDocs(
    query(collection(db(), ORDERS), where('createdAt', '>=', Timestamp.fromDate(since)), orderBy('createdAt', 'desc'), limit(1000)),
  );
  return snapshot.docs.map((d) => toOrder(d.id, d.data()));
}

export async function recentOrders(count = 10): Promise<Order[]> {
  const snapshot = await getDocs(query(collection(db(), ORDERS), orderBy('createdAt', 'desc'), limit(count)));
  return snapshot.docs.map((d) => toOrder(d.id, d.data()));
}

export async function countOrdersByStatus(status: OrderStatus): Promise<number> {
  return (await getCountFromServer(query(collection(db(), ORDERS), where('status', '==', status)))).data().count;
}

export async function countUsers(role: 'customer' | 'courier'): Promise<number> {
  return (await getCountFromServer(query(collection(db(), USERS), where('role', '==', role)))).data().count;
}

// ── Reviews ──────────────────────────────────────────────────────────────
/** The latest reviews, of one store or (admins) of every store. */
export async function listReviews(storeID?: string, count = 100): Promise<Review[]> {
  const q = storeID
    ? query(collection(db(), REVIEWS), where('storeID', '==', storeID), orderBy('createdAt', 'desc'), limit(count))
    : query(collection(db(), REVIEWS), orderBy('createdAt', 'desc'), limit(count));
  const snapshot = await getDocs(q);
  return snapshot.docs.map((d) => ({
    ...(d.data() as Review),
    id: d.id,
    createdAt: (d.data().createdAt as Timestamp).toDate(),
  }));
}

// ── Delivery fee settings ────────────────────────────────────────────────
/** config/delivery, or the standard rates if none have been saved yet. */
export async function getDeliverySettings(): Promise<{ settings: DeliverySettings; saved: boolean }> {
  const snapshot = await getDoc(doc(db(), CONFIG, DELIVERY_SETTINGS));
  if (!snapshot.exists()) return { settings: STANDARD_SETTINGS, saved: false };
  return { settings: snapshot.data() as DeliverySettings, saved: true };
}

export async function saveDeliverySettings(settings: DeliverySettings): Promise<void> {
  await setDoc(doc(db(), CONFIG, DELIVERY_SETTINGS), settings);
}
