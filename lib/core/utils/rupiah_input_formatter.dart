import 'package:flutter/services.dart';

import 'currency_formatter.dart';

/// Formats digits as a Rupiah amount with `.` thousand separators while typing.
class RupiahInputFormatter extends TextInputFormatter {
  const RupiahInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue();
    final normalized = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (normalized.length > 12) return oldValue;
    final value = int.tryParse(normalized);
    if (value == null) return oldValue;
    final formatted = formatRupiah(value).replaceFirst('Rp', '');
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
