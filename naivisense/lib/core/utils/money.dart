/// Parse rupees to exact integer paise within the payment API's limits.
int? paymentPaise(String input) {
  final match = RegExp(r'^(\d{1,7})(?:\.(\d{1,2}))?$').firstMatch(input.trim());
  if (match == null) return null;
  final amount =
      int.parse(match[1]!) * 100 + int.parse((match[2] ?? '').padRight(2, '0'));
  return amount >= 1 && amount <= 100000000 ? amount : null;
}
