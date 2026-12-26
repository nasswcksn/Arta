import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/motion/motion.dart';
import '../../../core/utils/utils.dart';
import '../../../providers/providers.dart';

/// Placeholder shown for read-only amounts while amount privacy is enabled.
const String maskedRupiah = 'Rp****';

/// Shared read-only Rupiah text that follows [amountsHiddenProvider].
///
/// Editable inputs and nominal pickers stay visible so the user can still type;
/// balances, totals, ledger rows, and previews use this widget instead.
class PrivateAmountText extends ConsumerWidget {
  const PrivateAmountText(
    this.text, {
    super.key,
    required this.style,
    this.hiddenText = maskedRupiah,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  final String text;
  final TextStyle style;
  final String hiddenText;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(amountsHiddenProvider).value ?? false;
    return Text(
      hidden ? hiddenText : text,
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}

/// Formats an integer Rupiah amount for read-only display, masking when hidden.
class PrivateRupiahText extends ConsumerWidget {
  const PrivateRupiahText(
    this.amount, {
    super.key,
    required this.style,
    this.withSign = false,
    this.prefix = '',
    this.suffix = '',
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  final int amount;
  final TextStyle style;
  final bool withSign;
  final String prefix;
  final String suffix;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(amountsHiddenProvider).value ?? false;
    final value = hidden
        ? maskedRupiah
        : formatRupiah(amount, withSign: withSign);
    return Text(
      '$prefix$value$suffix',
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}

/// Animated balance display that follows the persisted amount privacy choice.
class PrivateAnimatedAmount extends ConsumerWidget {
  const PrivateAnimatedAmount({
    super.key,
    required this.value,
    required this.style,
    this.textAlign,
  });

  final int value;
  final TextStyle style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(amountsHiddenProvider).value ?? false;
    return ArtaAnimatedAmount(
      value: value,
      style: style,
      hidden: hidden,
      hiddenText: maskedRupiah,
      textAlign: textAlign,
    );
  }
}
