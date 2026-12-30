const assert = require('node:assert/strict');
const test = require('node:test');

const {
  MAX_PHONE_NUMBERS_PER_REQUEST,
  chunk,
  validatePhoneNumbers,
} = require('./contact_matching');

test('validates and deduplicates E.164 phone numbers', () => {
  assert.deepEqual(
    validatePhoneNumbers(['+972501234567', '+972501234567', '+16505553434']),
    ['+972501234567', '+16505553434'],
  );
});

test('rejects malformed or oversized phone lists', () => {
  assert.throws(() => validatePhoneNumbers([]), TypeError);
  assert.throws(() => validatePhoneNumbers(['0501234567']), TypeError);
  assert.throws(
    () =>
      validatePhoneNumbers(
        Array.from(
          { length: MAX_PHONE_NUMBERS_PER_REQUEST + 1 },
          (_, index) => `+972501234${String(index).padStart(3, '0')}`,
        ),
      ),
    RangeError,
  );
});

test('splits query inputs into Firestore-sized chunks', () => {
  assert.deepEqual(chunk([1, 2, 3, 4, 5], 2), [[1, 2], [3, 4], [5]]);
});
