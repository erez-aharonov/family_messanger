const MAX_PHONE_NUMBERS_PER_REQUEST = 100;
const PHONE_NUMBER_PATTERN = /^\+[1-9]\d{7,14}$/;

function validatePhoneNumbers(value) {
  if (!Array.isArray(value) || value.length === 0) {
    throw new TypeError('Provide at least one phone number.');
  }

  if (value.length > MAX_PHONE_NUMBERS_PER_REQUEST) {
    throw new RangeError(
      `At most ${MAX_PHONE_NUMBERS_PER_REQUEST} phone numbers can be checked at once.`,
    );
  }

  const phoneNumbers = [...new Set(value)];
  if (
    phoneNumbers.some(
      (number) =>
        typeof number !== 'string' || !PHONE_NUMBER_PATTERN.test(number),
    )
  ) {
    throw new TypeError('Phone numbers must be valid E.164 strings.');
  }

  return phoneNumbers;
}

function chunk(items, size) {
  const result = [];
  for (let index = 0; index < items.length; index += size) {
    result.push(items.slice(index, index + size));
  }
  return result;
}

module.exports = {
  MAX_PHONE_NUMBERS_PER_REQUEST,
  chunk,
  validatePhoneNumbers,
};
