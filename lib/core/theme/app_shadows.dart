import 'package:material_ui/material_ui.dart';

/// Elevation tokens: soft ambient shadows instead of harsh borders.
abstract final class AppShadows {
  /// `0 8px 24px rgba(8, 46, 32, 0.05)` — white cards over the off-white sheet.
  static const List<BoxShadow> ambient = [
    BoxShadow(color: Color(0x0D082E20), blurRadius: 24, offset: Offset(0, 8)),
  ];

  /// Alias for card elevation.
  static const List<BoxShadow> card = ambient;

  /// Floating glass navigation bar shadow.
  static const List<BoxShadow> nav = [
    BoxShadow(color: Color(0x14082E20), blurRadius: 28, offset: Offset(0, 10)),
  ];

  /// Subtle emerald glow behind the primary `+` action button.
  static const List<BoxShadow> primaryGlow = [
    BoxShadow(color: Color(0x330E7C5B), blurRadius: 18, offset: Offset(0, 6)),
  ];
}
