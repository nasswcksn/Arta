import 'package:material_ui/material_ui.dart';

/// Arta color tokens — Minimalist Bright Clean with Deep Forest Emerald.
///
/// The brand gradient (Deep Forest → Emerald) anchors headers, while the
/// off-white sheet, pure white cards, and soft mint tiles keep the rest of the
/// UI airy and bright.
abstract final class AppColors {
  // ------------------------------------------------------------------ Brand
  /// Top of the primary forest gradient.
  static const Color primaryGradientStart = Color(0xFF063F2A);

  /// Bottom of the primary forest gradient.
  static const Color primaryGradientEnd = Color(0xFF0B6E4A);

  /// Primary Emerald used for buttons, links, and active states.
  static const Color primary = Color(0xFF0B6E4A);

  /// Fresh emerald accent.
  static const Color primaryAccent = Color(0xFF148F64);

  // --------------------------------------------------------------- Surfaces
  /// Deep heading / primary ink.
  static const Color deepHeading = Color(0xFF082E20);

  /// Off-white sheet surface.
  static const Color offWhiteSheet = Color(0xFFF5F8F7);

  /// Pure white elevated cards and sheets.
  static const Color pureWhite = Color(0xFFFFFFFF);

  /// Soft mint tint for icon tiles and secondary containers.
  static const Color softMint = Color(0xFFE4F2EC);

  /// Subtle secondary surface.
  static const Color pearl = Color(0xFFF2F6F4);

  /// Secondary / supporting text.
  static const Color mutedText = Color(0xFF4A6B61);

  /// Strong outline.
  static const Color outline = Color(0xFF6B8B80);

  /// Hairline outline / borders.
  static const Color outlineVariant = Color(0xFFDCECE5);

  /// Frosted glass surface used by the floating navigation bar (white @ 78%).
  static const Color glassSurface = Color(0xC7FFFFFF);

  // ---------------------------------------------------------------- Semantic
  /// Income accent.
  static const Color income = Color(0xFF10B981);

  /// Expense accent.
  static const Color expense = Color(0xFFF43F5E);

  /// Transfer accent.
  static const Color transfer = Color(0xFF0EA5E9);

  /// Reimburse accent (pending or settled).
  static const Color reimburse = Color(0xFFF59E0B);

  // ------------------------------------------------- Semantic tints & text
  static const Color incomeTint = Color(0xFFE4F2EC);
  static const Color incomeText = Color(0xFF0B6E4A);
  static const Color expenseTint = Color(0xFFFFF1F3);
  static const Color expenseText = Color(0xFFBC0B3B);
  static const Color transferTint = Color(0xFFE6F6FE);
  static const Color transferText = Color(0xFF075985);
  static const Color reimburseTint = Color(0xFFFFF7EB);
  static const Color reimburseText = Color(0xFF855300);
  static const Color reimburseBorder = Color(0xFFFDE6C4);

  // ----------------------------------------------------------- Wallet accents
  static const Color walletCash = Color(0xFF082E20);
  static const Color walletReserve = Color(0xFF4A6B61);
  static const Color walletGoPay = Color(0xFF148F64);
  static const Color walletDana = Color(0xFF0B6E4A);
  static const Color walletShopeePay = Color(0xFFEE4D2D);
  static const Color walletOvo = Color(0xFF063F2A);

  // ---------------------------------------------------------------- Gradients
  /// Diagonal brand gradient for hero cards and prominent surfaces.
  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primaryGradientStart, primaryGradientEnd],
  );

  /// Vertical header gradient.
  static const LinearGradient headerGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [primaryGradientStart, primaryGradientEnd],
  );

  /// Parses a `#RRGGBB` or `#AARRGGBB` hex string, falling back to [fallback].
  static Color fromHex(String hex, {Color fallback = primaryAccent}) {
    var value = hex.trim().replaceFirst('#', '');
    if (value.length == 6) value = 'FF$value';
    if (value.length != 8) return fallback;
    final parsed = int.tryParse(value, radix: 16);
    return parsed == null ? fallback : Color(parsed);
  }
}
