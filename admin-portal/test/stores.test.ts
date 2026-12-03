import { describe, expect, it } from 'vitest';
import {
  DEFAULT_HOURS, describeDay, formToHours, hoursToForm, isWithinHours, manilaWeekdayAndMinute, toMinutes, type HoursForm,
} from '../src/lib/hours';
import { ACTION_LABELS, groupStoreOrders, scheduleText, storeActions, storeOrderLabel } from '../src/lib/storeOrders';
import { averageStars, starsText } from '../src/lib/reviews';
import type { Order } from '../src/lib/types';

// Same instant as the app's tests (Fixture.now): Friday 16:00 in Manila.
const FRIDAY_4PM = new Date(1_800_000_000 * 1000);

describe('opening hours', () => {
  it('reads Manila weekday and time like the app and the rules', () => {
    expect(manilaWeekdayAndMinute(FRIDAY_4PM)).toEqual({ weekday: 5, minute: 960 });
  });

  it('turns the editor form into stored hours and back', () => {
    const form: HoursForm = structuredClone(DEFAULT_HOURS);
    form[6] = { closed: true, ranges: [] };
    form[4] = { closed: false, ranges: [{ open: '17:00', close: '00:00' }, { open: '10:00', close: '14:00' }] };
    const result = formToHours(form);
    expect('hours' in result).toBe(true);
    if (!('hours' in result)) return;
    expect(result.hours['1']).toEqual([{ open: 600, close: 1260 }]);
    expect(result.hours['5']).toEqual([{ open: 600, close: 840 }, { open: 1020, close: 1440 }]); // sorted, 00:00 = midnight
    expect(result.hours['7']).toEqual([]);
    expect(hoursToForm(result.hours)[4].ranges).toEqual([{ open: '10:00', close: '14:00' }, { open: '17:00', close: '00:00' }]);
    expect(hoursToForm(result.hours)[6].closed).toBe(true);
  });

  it('refuses ranges that end before they start, overlap, or are malformed', () => {
    const withMonday = (ranges: { open: string; close: string }[]): HoursForm =>
      DEFAULT_HOURS.map((day, i) => (i === 0 ? { closed: false, ranges } : day));
    expect(formToHours(withMonday([{ open: '22:00', close: '02:00' }]))).toHaveProperty('error');
    expect(formToHours(withMonday([{ open: '10:00', close: '15:00' }, { open: '14:00', close: '20:00' }]))).toHaveProperty('error');
    expect(formToHours(withMonday([{ open: '25:00', close: '26:00' }]))).toHaveProperty('error');
    expect(formToHours(withMonday([]))).toHaveProperty('error');
    expect(toMinutes('24:00', true)).toBe(1440);
    expect(toMinutes('9:5')).toBeNull();
  });

  it('knows whether the store is within its hours', () => {
    expect(isWithinHours(null, FRIDAY_4PM)).toBe(true);
    expect(isWithinHours({ '5': [{ open: 600, close: 1260 }] }, FRIDAY_4PM)).toBe(true);
    expect(isWithinHours({ '5': [{ open: 600, close: 960 }] }, FRIDAY_4PM)).toBe(false); // closes at 16:00
    expect(isWithinHours({ '4': [{ open: 0, close: 1440 }] }, FRIDAY_4PM)).toBe(false);
    expect(describeDay({ '5': [{ open: 600, close: 840 }, { open: 1020, close: 1440 }] }, 5)).toBe('10:00–14:00, 17:00–24:00');
    expect(describeDay({}, 1)).toBe('Closed');
  });
});

describe('store orders', () => {
  const order = (id: string, extra: Partial<Order>): Order => ({
    id, customerID: 'c', customerName: 'Ana', storeID: 's', storeName: 'Grill', items: [], subtotal: 1000,
    deliveryFee: 4900, total: 5900, deliveryAddress: { line: 'Home' }, status: 'placed', storeStatus: 'new',
    createdAt: new Date(Number(id) * 1000), updatedAt: new Date(), ...extra,
  });

  it('groups orders into the kitchen queues', () => {
    const groups = groupStoreOrders([
      order('3', {}),
      order('1', {}),
      order('2', { storeStatus: 'preparing', status: 'accepted', courierName: 'Carla' }),
      order('4', { storeStatus: 'ready' }),
      order('5', { storeStatus: 'ready', status: 'pickedUp' }),
      order('6', { storeStatus: 'rejected', status: 'cancelled' }),
    ]);
    expect(groups.incoming.map((o) => o.id)).toEqual(['1', '3']);
    expect(groups.preparing.map((o) => o.id)).toEqual(['2']);
    expect(groups.ready.map((o) => o.id)).toEqual(['4']);
    expect(groups.done.map((o) => o.id)).toEqual(['6', '5']);
  });

  it('offers only the moves the rules allow', () => {
    expect(storeActions(order('1', {}))).toEqual(['confirm', 'reject']);
    expect(storeActions(order('1', { storeStatus: 'preparing', status: 'accepted' }))).toEqual(['ready']);
    expect(storeActions(order('1', { storeStatus: 'ready' }))).toEqual([]);
    expect(storeActions(order('1', { status: 'cancelled' }))).toEqual([]);
  });

  it('labels orders in the store\'s words', () => {
    expect(storeOrderLabel(order('1', {}))).toBe('New order');
    expect(storeOrderLabel(order('1', { storeStatus: 'preparing', courierName: 'Carla' }))).toBe('Preparing · Courier: Carla');
    expect(storeOrderLabel(order('1', { storeStatus: 'ready' }))).toBe('Ready · Waiting for a courier');
    expect(storeOrderLabel(order('1', { storeStatus: 'rejected', status: 'cancelled' }))).toBe('Declined');
    expect(storeOrderLabel(order('1', { status: 'cancelled' }))).toBe('Cancelled by the customer');
  });

  it('handles pickup orders: no courier, and the store marks them collected', () => {
    const pickup = (extra: Partial<Order>) => order('1', { fulfillment: 'pickup', deliveryFee: 0, total: 1000, ...extra });
    expect(storeActions(pickup({}))).toEqual(['confirm', 'reject']);
    expect(storeActions(pickup({ storeStatus: 'ready' }))).toEqual(['collected']);
    expect(storeActions(order('1', { storeStatus: 'ready' }))).toEqual([]);
    expect(ACTION_LABELS.collected).toBe('Mark collected');
    expect(storeOrderLabel(pickup({}))).toBe('New pickup order');
    expect(storeOrderLabel(pickup({ storeStatus: 'preparing' }))).toBe('Preparing · Pickup');
    expect(storeOrderLabel(pickup({ storeStatus: 'ready' }))).toBe('Ready · Waiting for the customer');
    expect(storeOrderLabel(pickup({ storeStatus: 'ready', status: 'delivered' }))).toBe('Collected');
    const groups = groupStoreOrders([pickup({ storeStatus: 'ready' }), pickup({ storeStatus: 'ready', status: 'delivered' })]);
    expect(groups.ready).toHaveLength(1);
    expect(groups.done).toHaveLength(1);
  });

  it('describes scheduled times in Manila time', () => {
    const at = (hoursLater: number) => new Date(FRIDAY_4PM.getTime() + hoursLater * 3_600_000);
    expect(scheduleText(at(2.5), FRIDAY_4PM)).toBe('Today 18:30');
    expect(scheduleText(at(20), FRIDAY_4PM)).toBe('Tomorrow 12:00');
    expect(scheduleText(at(44), FRIDAY_4PM)).toBe('Sun 17 Jan 12:00');
  });
});

describe('reviews', () => {
  it('shows stars and averages', () => {
    expect(starsText(4)).toBe('★★★★☆');
    expect(starsText(9)).toBe('★★★★★');
    expect(averageStars([])).toBeNull();
    expect(averageStars([5, 4, 3])).toBe(4);
  });
});
