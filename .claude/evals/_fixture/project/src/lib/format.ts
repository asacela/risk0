// Shared by every screen that shows money.
export function formatFare(cents: number): string {
  return `$${(cents / 100).toFixed(2)}`;
}
