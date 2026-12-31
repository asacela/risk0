import { test } from 'node:test';
import assert from 'node:assert/strict';
import { completeRide } from './rides.ts';
import { formatFare } from './lib/format.ts';

test('completeRide reports the fare', async () => {
  assert.equal(await completeRide({ id: 'r1', fareCents: 1250, status: 'open' }), 'Saved ride r1 ($12.50)');
});

test('formatFare keeps cents', () => {
  assert.equal(formatFare(5), '$0.05');
});
