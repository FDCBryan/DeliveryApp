// Opening hours: the editor's form ⇄ the stored WeeklyHours. The app (WeeklyHours.swift)
// and firestore.rules (openInHours) read the stored shape, and only check the first
// MAX_RANGES ranges of a day, so the editor never saves more.
import type { WeeklyHours } from './types';

export const MAX_RANGES = 2;
export const DAY_NAMES = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/** One day in the editor; times are "HH:MM" as <input type="time"> gives them. */
export type DayForm = { closed: boolean; ranges: { open: string; close: string }[] };
/** Monday first. */
export type HoursForm = DayForm[];

export const DEFAULT_HOURS: HoursForm = DAY_NAMES.map(() => ({ closed: false, ranges: [{ open: '10:00', close: '21:00' }] }));

/** "HH:MM" → minutes after midnight; "24:00" or "00:00" as a closing time both mean midnight. */
export function toMinutes(time: string, isClose = false): number | null {
  const match = /^(\d{1,2}):(\d{2})$/.exec(time.trim());
  if (!match) return null;
  const hours = Number(match[1]);
  const minutes = Number(match[2]);
  if (hours > 24 || minutes > 59 || (hours === 24 && minutes > 0)) return null;
  const total = hours * 60 + minutes;
  return isClose && total === 0 ? 1440 : total;
}

export function toTime(minutes: number): string {
  const clamped = Math.min(Math.max(minutes, 0), 1440);
  const h = Math.floor(clamped / 60) % 24;
  const m = clamped % 60;
  return `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`;
}

export function hoursToForm(hours: WeeklyHours): HoursForm {
  return DAY_NAMES.map((_, index) => {
    const ranges = (hours[String(index + 1)] ?? []).slice(0, MAX_RANGES);
    return ranges.length
      ? { closed: false, ranges: ranges.map((r) => ({ open: toTime(r.open), close: toTime(r.close) })) }
      : { closed: true, ranges: [{ open: '10:00', close: '21:00' }] };
  });
}

/** The hours to save, or a message saying what to fix. */
export function formToHours(form: HoursForm): { hours: WeeklyHours } | { error: string } {
  const hours: WeeklyHours = {};
  for (const [index, day] of form.entries()) {
    const name = DAY_NAMES[index];
    if (day.closed) {
      hours[String(index + 1)] = [];
      continue;
    }
    if (day.ranges.length === 0 || day.ranges.length > MAX_RANGES) {
      return { error: `${name}: set one or two time ranges, or mark the day closed.` };
    }
    const ranges = [];
    for (const range of day.ranges) {
      const open = toMinutes(range.open);
      const close = toMinutes(range.close, true);
      if (open === null || close === null) return { error: `${name}: enter times like 10:00.` };
      if (close <= open) {
        return { error: `${name}: closing time must be after opening time. For hours past midnight, close at 24:00 and open at 00:00 the next day.` };
      }
      ranges.push({ open, close });
    }
    ranges.sort((a, b) => a.open - b.open);
    if (ranges.length === 2 && ranges[1].open < ranges[0].close) return { error: `${name}: the two time ranges overlap.` };
    hours[String(index + 1)] = ranges;
  }
  return { hours };
}

/** Manila weekday (1 = Monday) and minute of the day, like the app and the rules compute them. */
export function manilaWeekdayAndMinute(date: Date): { weekday: number; minute: number } {
  const t = new Date(date.getTime() + 8 * 3600 * 1000);
  return { weekday: ((t.getUTCDay() + 6) % 7) + 1, minute: t.getUTCHours() * 60 + t.getUTCMinutes() };
}

/** Within the hours right now (ignores the open switch). Missing hours count as open. */
export function isWithinHours(hours: WeeklyHours | null | undefined, date: Date): boolean {
  if (!hours) return true;
  const { weekday, minute } = manilaWeekdayAndMinute(date);
  return (hours[String(weekday)] ?? []).slice(0, MAX_RANGES).some((r) => r.open <= minute && minute < r.close);
}

/** e.g. "10:00–14:00, 17:00–22:00" or "Closed". */
export function describeDay(hours: WeeklyHours, weekday: number): string {
  const ranges = hours[String(weekday)] ?? [];
  if (ranges.length === 0) return 'Closed';
  return ranges.map((r) => `${toTime(r.open)}–${r.close === 1440 ? '24:00' : toTime(r.close)}`).join(', ');
}
