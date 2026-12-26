import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';
import '../../../data/models/wallet.dart';
import '../display/app_icons.dart';
import '../display/wallet_visual.dart';
import 'private_amount.dart';
import 'sheet_chrome.dart';

/// Lets the user pick one of [wallets]; resolves to the chosen wallet or null.
Future<Wallet?> showWalletPickerSheet(
  BuildContext context, {
  required List<Wallet> wallets,
  required String title,
  String? subtitle,
  int? selectedWalletId,
  int? excludedWalletId,
}) {
  return showArtaBottomSheet<Wallet>(
    context,
    builder: (sheetContext) {
      final bottomInset = MediaQuery.paddingOf(sheetContext).bottom;
      return AppSheetSurface(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottomInset),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.72,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SheetHandle(),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: AppTypography.headlineSmall),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(subtitle, style: AppTypography.bodySmall),
                        ],
                      ],
                    ),
                  ),
                  SheetIconButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Tutup',
                    onTap: () => Navigator.of(sheetContext).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (var i = 0; i < wallets.length; i++) ...[
                        if (i > 0) const SizedBox(height: AppSpacing.sm),
                        _WalletOptionTile(
                          wallet: wallets[i],
                          selected: wallets[i].id == selectedWalletId,
                          disabled: wallets[i].id == excludedWalletId,
                          onTap: () =>
                              Navigator.of(sheetContext).pop(wallets[i]),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _WalletOptionTile extends StatelessWidget {
  const _WalletOptionTile({
    required this.wallet,
    required this.selected,
    required this.disabled,
    required this.onTap,
  });

  final Wallet wallet;
  final bool selected;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = walletPaletteForHex(wallet.colorHex);
    final foreground = palette.foreground;
    final muted = palette.mutedForeground;
    return Opacity(
      opacity: disabled ? 0.4 : 1,
      child: Container(
        decoration: BoxDecoration(
          gradient: palette.gradient,
          borderRadius: AppRadii.cardRadius,
          border: Border.all(
            color: selected ? foreground : foreground.withValues(alpha: 0.18),
            width: selected ? 2 : 1,
          ),
          boxShadow: AppShadows.ambient,
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: disabled ? null : onTap,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: foreground.withValues(alpha: 0.16),
                      borderRadius: AppRadii.iconBoxRadius,
                    ),
                    child: Icon(
                      walletIcon(wallet),
                      size: 20,
                      color: foreground,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          wallet.name,
                          style: AppTypography.titleMedium.copyWith(
                            color: foreground,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          wallet.group.label,
                          style: AppTypography.bodySmall.copyWith(color: muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  PrivateRupiahText(
                    wallet.balance,
                    style: AppTypography.moneySmall.copyWith(color: foreground),
                  ),
                  if (selected) ...[
                    const SizedBox(width: AppSpacing.sm),
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: foreground.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.check_circle_rounded,
                        size: 20,
                        color: foreground,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
