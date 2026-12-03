// Small helpers for showing customers' ratings.

/** e.g. 4 → "★★★★☆". */
export function starsText(stars: number): string {
  const n = Math.max(0, Math.min(5, Math.round(stars)));
  return '★'.repeat(n) + '☆'.repeat(5 - n);
}

/** The mean of 1–5 ratings, or null with none. */
export function averageStars(ratings: number[]): number | null {
  return ratings.length ? ratings.reduce((sum, r) => sum + r, 0) / ratings.length : null;
}
