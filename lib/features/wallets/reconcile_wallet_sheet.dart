import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/theme.dart';
import '../../core/utils/utils.dart';
import '../../data/models/wallet.dart';
import '../../providers/providers.dart';
import '../shared/display/app_icons.dart';
import '../shared/display/wallet_visual.dart';
import '../shared/widgets/private_amount.dart';
import '../shared/widgets/sheet_chrome.dart';

/// Result of the reconcile sheet.
enum ReconcileOutcome {
  /// Recorded balance already matched the actual balance — nothing written.
  unchanged,

  /// A balance adjustment transaction was recorded.
  adjusted,
}

/// Opens the "Sesuaikan Saldo" sheet for [wallet].
Future<ReconcileOutcome?> showReconcileWalletSheet(
  BuildContext context, {
  required Wallet wallet,
}) {
  return showArtaBottomSheet<ReconcileOutcome>(
    context,
    builder: (_) => ReconcileWalletSheet(wallet: wallet),
  );
}

/// Lets the user enter the physical/counted balance of a wallet and previews
/// the adjustment difference in real time before saving.
class ReconcileWalletSheet extends ConsumerStatefulWidget {
  const ReconcileWalletSheet({super.key, required this.wallet});

  final Wallet wallet;

  @override
  ConsumerState<ReconcileWalletSheet> createState() =>
      _ReconcileWalletSheetState();
}

class _ReconcileWalletSheetState extends ConsumerState<ReconcileWalletSheet> {
  final TextEditingController _actualController = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _actualController.dispose();
    super.dispose();
  }

  int? get _actual {
    final text = _actualController.text.trim();
    if (text.isEmpty) return null;
    return int.tryParse(text);
  }

  Future<void> _save() async {
    final wallet = widget.wallet;
    final walletId = wallet.id;
    final actual = _actual;
    if (walletId == null) return;
    if (actual == null || actual < 0) {
      setState(() => _error = 'Masukkan saldo aktual yang valid.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final transaction = await ref
          .read(transactionsProvider.notifier)
          .reconcileWallet(walletId, actual);
      if (!mounted) return;
      Navigator.of(context).pop(
        transaction == null
            ? ReconcileOutcome.unchanged
            : ReconcileOutcome.adjusted,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = friendlyErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final wallet = widget.wallet;
    final palette = walletPaletteForHex(wallet.colorHex);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final actual = _actual;
    final diff = actual == null ? null : actual - wallet.balance;
    final canSave = actual != null && actual >= 0 && !_saving;

    return AppSheetSurface(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetHandle(),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: palette.gradient,
                    borderRadius: AppRadii.iconBoxRadius,
                  ),
                  child: Icon(
                    walletIcon(wallet),
                    size: 20,
                    color: palette.foreground,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Sesuaikan Saldo',
                        style: AppTypography.headlineLargeMobile,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${wallet.name} • ${wallet.group.label}',
                        style: AppTypography.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                SheetIconButton(
                  icon: Icons.close_rounded,
                  tooltip: 'Tutup',
                  onTap: _saving ? () {} : () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.cardPad),
            Container(
              padding: const EdgeInsets.all(AppSpacing.cardPad),
              decoration: BoxDecoration(
                color: palette.tint,
                borderRadius: AppRadii.cardRadius,
                border: Border.all(
                  color: palette.accent.withValues(alpha: 0.22),
                ),
                boxShadow: AppShadows.ambient,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Saldo Tercatat',
                    style: AppTypography.labelSmall.copyWith(
                      color: palette.accent,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: PrivateRupiahText(
                      wallet.balance,
                      style: AppTypography.moneyLarge.copyWith(
                        color: palette.accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Text(
                'SALDO AKTUAL (FISIK)',
                style: AppTypography.labelSmall.copyWith(letterSpacing: 0.8),
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _actualController,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(12),
              ],
              style: AppTypography.moneyMedium,
              cursorColor: AppColors.primary,
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) {
                if (canSave) _save();
              },
              decoration: InputDecoration(
                hintText: '0',
                prefixText: 'Rp ',
                prefixStyle: AppTypography.bodyMedium.copyWith(
                  color: AppColors.mutedText,
                ),
                hintStyle: AppTypography.bodyMedium.copyWith(
                  color: AppColors.outline,
                ),
                filled: true,
                fillColor: AppColors.pureWhite,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: AppRadii.baseRadius,
                  borderSide: const BorderSide(color: AppColors.outlineVariant),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: AppRadii.baseRadius,
                  borderSide: const BorderSide(color: AppColors.outlineVariant),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: AppRadii.baseRadius,
                  borderSide: const BorderSide(
                    color: AppColors.primary,
                    width: 1.5,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _DifferencePreview(diff: diff),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Selisih akan dicatat otomatis sebagai transaksi Penyesuaian '
              'Saldo tanpa mengubah saldo dompet lain.',
              style: AppTypography.bodySmall,
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.expenseTint,
                  borderRadius: AppRadii.baseRadius,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 16,
                      color: AppColors.expenseText,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _error!,
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.expenseText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.cardPad),
            PrimaryPillButton(
              label: 'Simpan Penyesuaian',
              icon: Icons.check_rounded,
              busy: _saving,
              onTap: canSave ? _save : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _DifferencePreview extends StatelessWidget {
  const _DifferencePreview({required this.diff});

  /// Null while the user has not typed an actual balance yet.
  final int? diff;

  @override
  Widget build(BuildContext context) {
    final Color background;
    final Color foreground;
    final String heading;
    final String caption;
    final IconData icon;

    if (diff == null) {
      background = AppColors.softMint;
      foreground = AppColors.mutedText;
      heading = 'Selisih';
      caption = 'Masukkan saldo aktual untuk melihat selisih';
      icon = Icons.calculate_outlined;
    } else if (diff == 0) {
      background = AppColors.softMint;
      foreground = AppColors.incomeText;
      heading = 'Saldo sudah sesuai';
      caption = 'Tidak ada penyesuaian yang dicatat';
      icon = Icons.check_circle_rounded;
    } else if (diff! > 0) {
      background = AppColors.softMint;
      foreground = AppColors.incomeText;
      heading = 'Saldo bertambah';
      caption = '+${formatRupiah(diff!)}';
      icon = Icons.trending_up_rounded;
    } else {
      background = AppColors.expenseTint;
      foreground = AppColors.expenseText;
      heading = 'Saldo berkurang';
      caption = '-${formatRupiah(diff!.abs())}';
      icon = Icons.trending_down_rounded;
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadii.mdRadius,
      ),
      child: Row(
        children: [
          Icon(icon, size: 22, color: foreground),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  heading,
                  style: AppTypography.labelSmall.copyWith(
                    color: foreground,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 2),
                if (diff != null && diff != 0)
                  PrivateAmountText(
                    caption,
                    style: AppTypography.moneyMedium.copyWith(
                      color: foreground,
                    ),
                  )
                else
                  Text(
                    caption,
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.mutedText,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
