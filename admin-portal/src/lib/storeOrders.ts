// How a store's orders are grouped on its Orders page, and what the store can do next.
// The allowed moves match firestore.rules (storeMoving, storeRejecting).
import type { Order, StoreStatus } from './types';

export type StoreAction = 'confirm' | 'reject' | 'ready' | 'collected';

export type OrderGroups = {
  /** Waiting for the store to confirm or decline. */
  incoming: Order[];
  /** Confirmed, being prepared. */
  preparing: Order[];
  /** Ready, waiting for the courier (or, for pickup, the customer). */
  ready: Order[];
  /** Picked up, delivered, cancelled or declined, and orders from before the store had owners. */
  done: Order[];
};

export function groupStoreOrders(orders: Order[]): OrderGroups {
  const groups: OrderGroups = { incoming: [], preparing: [], ready: [], done: [] };
  for (const order of orders) {
    const active = order.status === 'placed' || order.status === 'accepted';
    if (active && order.storeStatus === 'new') groups.incoming.push(order);
    else if (active && order.storeStatus === 'preparing') groups.preparing.push(order);
    else if (active && order.storeStatus === 'ready') groups.ready.push(order);
    else groups.done.push(order);
  }
  // Oldest first in the queues the kitchen works through; newest first in the history.
  const oldestFirst = (a: Order, b: Order) => a.createdAt.getTime() - b.createdAt.getTime();
  groups.incoming.sort(oldestFirst);
  groups.preparing.sort(oldestFirst);
  groups.ready.sort(oldestFirst);
  groups.done.sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime());
  return groups;
}

/** What the store can do with this order now. */
export function storeActions(order: Order): StoreAction[] {
  if (order.status === 'placed' && order.storeStatus === 'new') return ['confirm', 'reject'];
  if ((order.status === 'placed' || order.status === 'accepted') && order.storeStatus === 'preparing') return ['ready'];
  if (order.fulfillment === 'pickup' && order.status === 'placed' && order.storeStatus === 'ready') return ['collected'];
  return [];
}

export const ACTION_LABELS: Record<StoreAction, string> = {
  confirm: 'Confirm',
  reject: 'Decline',
  ready: 'Mark ready',
  collected: 'Mark collected',
};

/** The store status an action moves to. */
export const ACTION_TARGET: Record<Exclude<StoreAction, 'collected'>, StoreStatus> = {
  confirm: 'preparing',
  reject: 'rejected',
  ready: 'ready',
};

/** e.g. "Today 18:30" or "Fri 5 Dec 12:00", Manila time, for scheduled orders. */
export function scheduleText(when: Date, now = new Date()): string {
  const day = (d: Date) => d.toLocaleDateString('en-PH', { timeZone: 'Asia/Manila' });
  const time = when.toLocaleTimeString('en-GB', { timeZone: 'Asia/Manila', hour: '2-digit', minute: '2-digit' });
  if (day(when) === day(now)) return `Today ${time}`;
  if (day(when) === day(new Date(now.getTime() + 86_400_000))) return `Tomorrow ${time}`;
  const date = when.toLocaleDateString('en-GB', { timeZone: 'Asia/Manila', weekday: 'short', day: 'numeric', month: 'short' });
  return `${date} ${time}`;
}

/** Where the order is, in the store's words. */
export function storeOrderLabel(order: Order): string {
  if (order.storeStatus === 'rejected') return 'Declined';
  if (order.fulfillment === 'pickup') {
    switch (order.status) {
      case 'cancelled': return 'Cancelled by the customer';
      case 'delivered': return 'Collected';
      default: break;
    }
    switch (order.storeStatus) {
      case 'new': return 'New pickup order';
      case 'preparing': return 'Preparing · Pickup';
      default: return 'Ready · Waiting for the customer';
    }
  }
  switch (order.status) {
    case 'cancelled': return 'Cancelled by the customer';
    case 'delivered': return 'Delivered';
    case 'pickedUp': return 'Picked up';
    default: break;
  }
  const courier = order.courierName ? `Courier: ${order.courierName}` : 'Waiting for a courier';
  switch (order.storeStatus) {
    case 'new': return 'New order';
    case 'preparing': return `Preparing · ${courier}`;
    case 'ready': return `Ready · ${courier}`;
    default: return courier;
  }
}
