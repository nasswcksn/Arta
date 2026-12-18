/// Indonesian Rupiah formatting helpers.
///
/// All money in Arta is stored and calculated as integer Rupiah (`int`), never
/// floating point. These helpers turn integers into the familiar
/// `Rp1.360.000` / `-Rp2.000` display format used across the app.
library;

/// Formats [amount] as Rupiah with `.` thousand separators.
///
/// ```dart
/// formatRupiah(1360000);            // 'Rp1.360.000'
/// formatRupiah(-2000);              // '-Rp2.000'
/// formatRupiah(50000, withSign: true); // '+Rp50.000'
/// ```
String formatRupiah(int amount, {bool withSign = false}) {
  final digits = amount.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(digits[i]);
  }

  final String prefix;
  if (amount < 0) {
    prefix = '-';
  } else if (withSign && amount > 0) {
    prefix = '+';
  } else {
    prefix = '';
  }

  return '${prefix}Rp$buffer';
}

/// Parses free-form Rupiah input (for example `Rp1.360.000`, `1.360.000`,
/// `-Rp2.000`, or `15000`) into an integer amount.
///
/// Returns `0` when no digits are present.
int parseRupiah(String input) {
  final normalized = input.trim().replaceAll(RegExp(r'[Rr][Pp]'), '');
  final negative = normalized.startsWith('-');
  final digits = normalized.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return 0;
  final value = int.parse(digits);
  return negative ? -value : value;
}
