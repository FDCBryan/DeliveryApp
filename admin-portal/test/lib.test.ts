import { describe, expect, it } from 'vitest';
import { centerSquare } from '../src/lib/image';
import { formatMoney, moneyInput, parseMoney } from '../src/lib/money';
import { countByStatus, dailyTotals, revenue } from '../src/lib/stats';
import { monogram, newStoreID, type Order } from '../src/lib/types';

describe('money (minor units, like the app)', () => {
  it('parses amounts without floating-point drift', () => {
    expect(parseMoney('12.99')).toBe(1299);
    expect(parseMoney('0.1')).toBe(10);
    expect(parseMoney('5')).toBe(500);
    expect(parseMoney(' 2.30 ')).toBe(230);
  });
  it('rejects bad input', () => {
    for (const bad of ['', '-1', '1.234', 'abc', '1,50']) expect(parseMoney(bad)).toBeNull();
  });
  it('round-trips through the edit field', () => {
    expect(parseMoney(moneyInput(899))).toBe(899);
    expect(formatMoney(1299)).toContain('12.99');
    expect(formatMoney(4900)).toBe('₱49.00');
    expect(formatMoney(123450)).toBe('₱1,234.50');
  });
});

describe('store helpers', () => {
  it('monogram matches the iOS rule', () => {
    expect(monogram('Burger Barn')).toBe('BB');
    expect(monogram('Green Bowl Co.')).toBe('GB');
    expect(monogram('The Corner Bakery')).toBe('CB');
    expect(monogram('Fish & Chips')).toBe('FC');
    expect(monogram('7-Eleven')).toBe('E');
    expect(monogram('   ')).toBe('?');
  });
  it('makes readable, unique-ish store IDs', () => {
    expect(newStoreID('Taco Town!', () => 0.5)).toMatch(/^store-taco-town-[0-9a-z]{4}$/);
    expect(newStoreID('***', () => 0)).toBe('store-store-0000');
  });
});

describe('logo crop', () => {
  it('takes the centered square', () => {
    expect(centerSquare(400, 200)).toEqual({ sx: 100, sy: 0, side: 200 });
    expect(centerSquare(300, 500)).toEqual({ sx: 0, sy: 100, side: 300 });
  });
});

describe('dashboard stats', () => {
  const at = (iso: string) => new Date(iso);
  const order = (status: Order['status'], total: number, created: string): Order =>
    ({ id: created, status, total, createdAt: at(created), updatedAt: at(created) }) as Order;
  const orders = [
    order('delivered', 1000, '2026-11-30T09:00:00'),
    order('placed', 500, '2026-11-30T10:00:00'),
    order('delivered', 2000, '2026-11-28T12:00:00'),
    order('cancelled', 900, '2026-11-28T13:00:00'),
  ];

  it('counts only delivered orders as revenue', () => {
    expect(revenue(orders)).toBe(3000);
  });
  it('buckets the last 7 days, oldest first, including empty days', () => {
    const week = dailyTotals(orders, at('2026-11-30T18:00:00'));
    expect(week).toHaveLength(7);
    expect(week[6]).toMatchObject({ revenue: 1000, orders: 2 });
    expect(week[4]).toMatchObject({ revenue: 2000, orders: 2 });
    expect(week[0]).toMatchObject({ revenue: 0, orders: 0 });
  });
  it('counts by status', () => {
    expect(countByStatus(orders)).toEqual({ placed: 1, accepted: 0, pickedUp: 0, delivered: 2, cancelled: 1 });
  });
});
