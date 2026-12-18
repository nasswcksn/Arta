import 'package:material_ui/material_ui.dart';

import '../utils/currency_formatter.dart';
import 'app_motion.dart';

/// Smoothly tweens integer Rupiah amounts, preserving tabular figures.
///
/// The first build renders the value immediately; subsequent changes animate
/// over [AppMotion.amount] with [AppMotion.easeOutSmooth] (or jump instantly
/// when reduced motion is enabled).
class ArtaAnimatedAmount extends StatelessWidget {
  const ArtaAnimatedAmount({
    super.key,
    required this.value,
    required this.style,
    this.hidden = false,
    this.hiddenText = 'Rp••••••••',
    this.textAlign,
  });

  final int value;
  final TextStyle style;
  final bool hidden;
  final String hiddenText;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    if (hidden) {
      return Text(hiddenText, style: style, textAlign: textAlign);
    }
    final duration = AppMotion.resolve(context, AppMotion.amount);
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: value, end: value),
      duration: duration,
      curve: AppMotion.easeOutSmooth,
      builder: (context, animated, _) {
        return Text(formatRupiah(animated), style: style, textAlign: textAlign);
      },
    );
  }
}
