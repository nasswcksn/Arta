import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';
import '../../../data/models/wallet.dart';

/// Curated wallet color option shown in the add-wallet sheet.
class WalletColorOption {
  const WalletColorOption(this.hex, this.label);

  final String hex;
  final String label;
}

/// Preset swatches available for custom wallets.
const List<WalletColorOption> walletColorSwatches = [
  WalletColorOption('#00AED6', 'Biru Muda'),
  WalletColorOption('#118EEA', 'Biru'),
  WalletColorOption('#EE4D2D', 'Oranye'),
  WalletColorOption('#4C3494', 'Ungu'),
  WalletColorOption('#082E20', 'Hijau Tua'),
  WalletColorOption('#0D9488', 'Toska'),
  WalletColorOption('#4A6B61', 'Abu Hijau'),
  WalletColorOption('#E11D48', 'Merah'),
  WalletColorOption('#F59E0B', 'Kuning'),
  WalletColorOption('#DB2777', 'Pink'),
  WalletColorOption('#0EA5E9', 'Langit'),
  WalletColorOption('#4F46E5', 'Indigo'),
];

/// Suggested default color for a wallet group before the user picks a swatch.
String defaultWalletColorHex(WalletGroup group) {
  return switch (group) {
    WalletGroup.cash => '#082E20',
    WalletGroup.ewallet => '#118EEA',
    WalletGroup.bank => '#0EA5E9',
  };
}

/// Recognizes well-known wallet brands so the add form can suggest their color.
///
/// Exact names always match; variants such as `GoPay Saya` or `OVO Premier`
/// also match for brands whose names are unambiguous. `DANA` only matches the
/// exact brand name so common wallet names like `Dana Darurat` are not
/// miscolored.
String? walletBrandNameForName(String name) {
  final compact = name.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
  if (compact.isEmpty) return null;
  if (compact == 'dana') return 'DANA';
  if (compact.startsWith('gopay')) return 'GoPay';
  if (compact.startsWith('shopeepay') || compact.startsWith('shopee')) {
    return 'ShopeePay';
  }
  if (compact.startsWith('ovo')) return 'OVO';
  return null;
}

String? walletBrandColorForName(String name) {
  return switch (walletBrandNameForName(name)) {
    'GoPay' => '#00AED6',
    'DANA' => '#118EEA',
    'ShopeePay' => '#EE4D2D',
    'OVO' => '#4C3494',
    _ => null,
  };
}

/// Derived colors for rendering a wallet's identity consistently across cards,
/// picker tiles, and sheets. Text contrast stays accessible even for bright
/// brand colors such as GoPay cyan.
class WalletPalette {
  const WalletPalette({
    required this.base,
    required this.accent,
    required this.tint,
    required this.gradient,
    required this.foreground,
    required this.mutedForeground,
  });

  final Color base;

  /// High-contrast accent for icons, dots, borders, and text on [tint].
  final Color accent;

  /// Pale surface tint for icon boxes and secondary pills.
  final Color tint;

  /// Card gradient derived from [base].
  final LinearGradient gradient;

  /// Foreground for text placed on [gradient].
  final Color foreground;
  final Color mutedForeground;

  factory WalletPalette.fromHex(String hex) {
    final base = AppColors.fromHex(hex);
    final luminance = base.computeLuminance();
    final whiteContrast = _contrastRatio(base, AppColors.pureWhite);
    final darkContrast = _contrastRatio(base, AppColors.deepHeading);

    final Color foreground;
    if (luminance >= 0.32) {
      foreground = AppColors.deepHeading;
    } else if (whiteContrast >= darkContrast) {
      foreground = AppColors.pureWhite;
    } else {
      foreground = AppColors.deepHeading;
    }

    final Color first;
    final List<Color> colors;
    if (foreground == AppColors.pureWhite) {
      first = _adjustUntilContrast(
        base,
        AppColors.pureWhite,
        _minimumTextContrast,
        towardLight: false,
      );
      colors = [first, Color.lerp(first, const Color(0xFF000000), 0.22)!];
    } else {
      first = _adjustUntilContrast(
        base,
        AppColors.deepHeading,
        _minimumTextContrast,
        towardLight: true,
      );
      colors = [first, Color.lerp(first, AppColors.pureWhite, 0.14)!];
    }

    final tint = Color.lerp(AppColors.pureWhite, base, 0.12)!;
    final accent = _accentFor(base, tint);

    return WalletPalette(
      base: base,
      accent: accent,
      tint: tint,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
      ),
      foreground: foreground,
      mutedForeground: foreground.withValues(alpha: 0.88),
    );
  }
}

WalletPalette walletPaletteForHex(String hex) => WalletPalette.fromHex(hex);

const double _minimumTextContrast = 4.6;

/// Moves [color] toward black or white in small steps until it reaches
/// [minRatio] against [background], preserving the brand hue as much as
/// possible.
Color _adjustUntilContrast(
  Color color,
  Color background,
  double minRatio, {
  required bool towardLight,
}) {
  final target = towardLight ? AppColors.pureWhite : const Color(0xFF000000);
  for (var step = 0; step <= 20; step++) {
    final candidate = Color.lerp(color, target, step / 20)!;
    if (_contrastRatio(candidate, background) >= minRatio) return candidate;
  }
  return target;
}

/// Picks [base] or a darkened variant so labels and icons stay readable on
/// white cards and on the pale [tint] surface.
Color _accentFor(Color base, Color tint) {
  for (var step = 0; step <= 20; step++) {
    final candidate = step == 0
        ? base
        : Color.lerp(base, const Color(0xFF000000), step / 20)!;
    if (_contrastRatio(candidate, AppColors.pureWhite) >=
            _minimumTextContrast &&
        _contrastRatio(candidate, tint) >= _minimumTextContrast) {
      return candidate;
    }
  }
  return const Color(0xFF000000);
}

double _contrastRatio(Color a, Color b) {
  final lighter = a.computeLuminance() > b.computeLuminance()
      ? a.computeLuminance()
      : b.computeLuminance();
  final darker = a.computeLuminance() > b.computeLuminance()
      ? b.computeLuminance()
      : a.computeLuminance();
  return (lighter + 0.05) / (darker + 0.05);
}
