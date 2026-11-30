import type { Order, OrderStatus } from './types';

export type DayTotal = { day: Date; label: string; revenue: number; orders: number };

export function startOfDay(date: Date): Date {
  const copy = new Date(date);
  copy.setHours(0, 0, 0, 0);
  return copy;
}

/** Revenue counts delivered orders only (cash is collected on delivery). */
export function revenue(orders: Order[]): number {
  return orders.filter((o) => o.status === 'delivered').reduce((sum, o) => sum + o.total, 0);
}

/** One entry per day for the last `days` days (oldest first), including empty days. */
export function dailyTotals(orders: Order[], now: Date, days = 7): DayTotal[] {
  const today = startOfDay(now);
  const result: DayTotal[] = [];
  for (let offset = days - 1; offset >= 0; offset--) {
    const day = new Date(today);
    day.setDate(today.getDate() - offset);
    const next = new Date(day);
    next.setDate(day.getDate() + 1);
    const inDay = orders.filter((o) => o.createdAt >= day && o.createdAt < next);
    result.push({
      day,
      label: day.toLocaleDateString(undefined, { weekday: 'short' }),
      revenue: revenue(inDay),
      orders: inDay.length,
    });
  }
  return result;
}

export function countByStatus(orders: Order[]): Record<OrderStatus, number> {
  const counts: Record<OrderStatus, number> = { placed: 0, accepted: 0, pickedUp: 0, delivered: 0, cancelled: 0 };
  for (const order of orders) counts[order.status] += 1;
  return counts;
}
