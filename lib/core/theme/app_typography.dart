import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Typography tokens for Arta.
///
/// All text uses **Plus Jakarta Sans** (bundled in `assets/fonts`). Monetary
/// values should use one of the `money*` styles, or [tabular], so digits align
/// across wallet cards, quick-log chips, and transaction rows.
abstract final class AppTypography {
  static const String fontFamily = 'PlusJakartaSans';

  /// `font-variant-numeric: tabular-nums`.
  static const List<FontFeature> tabularFigures = [
    FontFeature.tabularFigures(),
  ];

  // ----------------------------------------------------------------- Display
  static const TextStyle displayLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 36,
    fontWeight: FontWeight.w700,
    height: 42 / 36,
    letterSpacing: -0.75,
    color: AppColors.deepHeading,
  );

  static const TextStyle displayLargeMobile = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 34 / 28,
    letterSpacing: -0.5,
    color: AppColors.deepHeading,
  );

  // ---------------------------------------------------------------- Headline
  static const TextStyle headlineLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 30 / 24,
    letterSpacing: -0.4,
    color: AppColors.deepHeading,
  );

  static const TextStyle headlineLargeMobile = TextStyle(
    fontFamily: fontFamily,
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 26 / 20,
    letterSpacing: -0.3,
    color: AppColors.deepHeading,
  );

  static const TextStyle headlineSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w700,
    height: 22 / 16,
    letterSpacing: -0.2,
    color: AppColors.deepHeading,
  );

  // ------------------------------------------------------------------- Title
  static const TextStyle titleMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 20 / 14,
    letterSpacing: -0.1,
    color: AppColors.deepHeading,
  );

  // -------------------------------------------------------------------- Body
  static const TextStyle bodyMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 20 / 14,
    letterSpacing: 0,
    color: AppColors.deepHeading,
  );

  static const TextStyle bodySmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 16 / 12,
    letterSpacing: 0,
    color: AppColors.mutedText,
  );

  // ------------------------------------------------------------------- Label
  static const TextStyle labelLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w600,
    height: 18 / 13,
    letterSpacing: 0,
    color: AppColors.deepHeading,
  );

  static const TextStyle labelSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: FontWeight.w600,
    height: 14 / 11,
    letterSpacing: 0.1,
    color: AppColors.deepHeading,
  );

  // ------------------------------------------------------------- Money styles
  /// 28px bold tabular numerals — hero balances on mobile headers.
  static const TextStyle moneyDisplay = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 34 / 28,
    letterSpacing: -0.5,
    color: AppColors.deepHeading,
    fontFeatures: tabularFigures,
  );

  /// 24px bold tabular numerals — large balances inside cards.
  static const TextStyle moneyLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 30 / 24,
    letterSpacing: -0.4,
    color: AppColors.deepHeading,
    fontFeatures: tabularFigures,
  );

  /// 16px bold tabular numerals — card titles / wallet balances.
  static const TextStyle moneyMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w700,
    height: 22 / 16,
    letterSpacing: -0.2,
    color: AppColors.deepHeading,
    fontFeatures: tabularFigures,
  );

  /// 14px semibold tabular numerals — transaction amounts.
  static const TextStyle moneySmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 20 / 14,
    letterSpacing: -0.1,
    color: AppColors.deepHeading,
    fontFeatures: tabularFigures,
  );

  /// Adds tabular figures to any existing [TextStyle].
  static TextStyle tabular(TextStyle style) =>
      style.copyWith(fontFeatures: tabularFigures);

  // ---------------------------------------------------------------- TextTheme
  static const TextTheme textTheme = TextTheme(
    displayLarge: displayLarge,
    displayMedium: displayLargeMobile,
    displaySmall: headlineLarge,
    headlineLarge: headlineLarge,
    headlineMedium: headlineLargeMobile,
    headlineSmall: headlineSmall,
    titleLarge: headlineSmall,
    titleMedium: titleMedium,
    titleSmall: labelLarge,
    bodyLarge: bodyMedium,
    bodyMedium: bodyMedium,
    bodySmall: bodySmall,
    labelLarge: labelLarge,
    labelMedium: bodySmall,
    labelSmall: labelSmall,
  );
}
