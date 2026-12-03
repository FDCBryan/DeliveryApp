// How a store's orders are grouped on its Orders page, and what the store can do next.
// The allowed moves match firestore.rules (storeMoving, storeRejecting).
import type { Order, StoreStatus } from './types';

export type StoreAction = 'confirm' | 'reject' | 'ready';

export type OrderGroups = {
  /** Waiting for the store to confirm or decline. */
  incoming: Order[];
  /** Confirmed, being prepared. */
  preparing: Order[];
  /** Ready, waiting for the courier to pick it up. */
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
  return [];
}

/** The store status an action moves to. */
export const ACTION_TARGET: Record<StoreAction, StoreStatus> = {
  confirm: 'preparing',
  reject: 'rejected',
  ready: 'ready',
};

/** Where the order is, in the store's words. */
export function storeOrderLabel(order: Order): string {
  if (order.storeStatus === 'rejected') return 'Declined';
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
