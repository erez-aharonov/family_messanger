final _e164Digits = RegExp(r'^[1-9]\d{7,14}$');

String? normalizePhoneForMatching(String value) {
  final compact = value.trim().replaceAll(RegExp(r'[\s().-]'), '');
  if (compact.isEmpty) return null;

  if (compact.startsWith('+')) {
    final digits = compact.substring(1);
    return _e164Digits.hasMatch(digits) ? '+$digits' : null;
  }

  final digits = compact.replaceAll(RegExp(r'\D'), '');
  if (digits.startsWith('00')) {
    final internationalDigits = digits.substring(2);
    return _e164Digits.hasMatch(internationalDigits)
        ? '+$internationalDigits'
        : null;
  }

  if (digits.startsWith('0') && (digits.length == 9 || digits.length == 10)) {
    return '+972${digits.substring(1)}';
  }

  return null;
}
