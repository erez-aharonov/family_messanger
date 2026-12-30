import 'package:family_messenger/contact_matching.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('normalizes international and Israeli local phone numbers', () {
    expect(normalizePhoneForMatching('+972 50-123-4567'), '+972501234567');
    expect(normalizePhoneForMatching('00972 50 123 4567'), '+972501234567');
    expect(normalizePhoneForMatching('050-123-4567'), '+972501234567');
    expect(normalizePhoneForMatching('+1 (650) 555-3434'), '+16505553434');
  });

  test('rejects ambiguous or malformed phone numbers', () {
    expect(normalizePhoneForMatching('972501234567'), isNull);
    expect(normalizePhoneForMatching('12345'), isNull);
    expect(normalizePhoneForMatching('+972abc501234567'), isNull);
  });
}
