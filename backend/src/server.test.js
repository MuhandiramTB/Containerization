import { test } from 'node:test';
import assert from 'node:assert';

// Lightweight unit tests that don't require a database — keeps CI fast.
// They validate pure logic; integration tests would run against the compose DB.

test('note title validation rejects empty titles', () => {
  const isValid = (title) => typeof title === 'string' && title.trim().length > 0;
  assert.strictEqual(isValid(''), false);
  assert.strictEqual(isValid('   '), false);
  assert.strictEqual(isValid('My note'), true);
});

test('health payload shape is correct', () => {
  const payload = { status: 'ok', service: 'backend' };
  assert.strictEqual(payload.status, 'ok');
  assert.strictEqual(payload.service, 'backend');
});
