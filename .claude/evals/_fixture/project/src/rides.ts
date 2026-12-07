import { formatFare } from './lib/format.ts';

export type Ride = { id: string; fareCents: number; status: 'open' | 'saved' };

const db = new Map<string, Ride>();

export async function saveRide(ride: Ride): Promise<void> {
  await new Promise((resolve) => setTimeout(resolve, 5));
  db.set(ride.id, { ...ride, status: 'saved' });
}

export function getRide(id: string): Ride | undefined {
  return db.get(id);
}

export async function completeRide(ride: Ride): Promise<string> {
  await saveRide(ride);
  return `Saved ride ${ride.id} (${formatFare(ride.fareCents)})`;
}
