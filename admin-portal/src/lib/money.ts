/** Philippine peso; keep in step with the app's AppConfig.currencyCode. */
export const CURRENCY = 'PHP';

const formatter = new Intl.NumberFormat('en-PH', { style: 'currency', currency: CURRENCY });

/** 4900 → "₱49.00", the same as the app shows, whatever the browser's language. */
export function formatMoney(minorUnits: number): string {
  return formatter.format(minorUnits / 100);
}

/** "12.99" → 1299, "5" → 500. Returns null for anything that isn't a non-negative amount with ≤ 2 decimals. */
export function parseMoney(text: string): number | null {
  const trimmed = text.trim();
  if (!/^\d+(\.\d{1,2})?$/.test(trimmed)) return null;
  const [whole, fraction = ''] = trimmed.split('.');
  return Number(whole) * 100 + Number(fraction.padEnd(2, '0'));
}

/** 1299 → "12.99", for editing in a text field. */
export function moneyInput(minorUnits: number): string {
  return (minorUnits / 100).toFixed(2);
}
