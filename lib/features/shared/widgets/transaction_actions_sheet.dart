import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';
import '../../../core/utils/utils.dart';
import '../../../data/models/category.dart';
import '../../../data/models/transaction_item.dart';
import '../../../data/models/wallet.dart';
import '../../../providers/providers.dart';
import '../display/app_icons.dart';
import '../display/transaction_display.dart';
import '../../transactions/transaction_form_sheet.dart';
import 'feedback.dart';
import 'private_amount.dart';
import 'sheet_chrome.dart';

/// Result of the transaction action sheet.
enum TransactionAction { edit, deleted }

/// Shows Edit / Delete options for [transaction] and performs the chosen flow.
Future<void> openTransactionActions(
  BuildContext context, {
  required TransactionItem transaction,
  required Map<int, Wallet> wallets,
  required Map<int, Category> categories,
}) async {
  final action = await showArtaBottomSheet<TransactionAction>(
    context,
    builder: (sheetContext) => _TransactionActionsSheet(
      transaction: transaction,
      wallets: wallets,
      categories: categories,
    ),
  );
  if (!context.mounted || action == null) return;
  switch (action) {
    case TransactionAction.edit:
      await showTransactionFormSheet(context, editing: transaction);
    case TransactionAction.deleted:
      showArtaMessage(context, 'Transaksi dihapus.');
  }
}

class _TransactionActionsSheet extends ConsumerStatefulWidget {
  const _TransactionActionsSheet({
    required this.transaction,
    required this.wallets,
    required this.categories,
  });

  final TransactionItem transaction;
  final Map<int, Wallet> wallets;
  final Map<int, Category> categories;

  @override
  ConsumerState<_TransactionActionsSheet> createState() =>
      _TransactionActionsSheetState();
}

class _TransactionActionsSheetState
    extends ConsumerState<_TransactionActionsSheet> {
  bool _deleting = false;
  String? _error;

  TransactionItem get _tx => widget.transaction;

  Future<void> _delete() async {
    final id = _tx.id;
    if (id == null) return;
    final settledReimburse =
        _tx.type == TransactionType.reimburseOut && _tx.isSettledReimburse;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Hapus Transaksi?',
      message: settledReimburse
          ? 'Reimburse ini sudah lunas. Menghapusnya juga akan membatalkan '
                'pencatatan pelunasan dan mengembalikan saldo kedua dompet.'
          : 'Transaksi akan dihapus dan saldo dompet dikembalikan seperti '
                'semula.',
      confirmLabel: 'Hapus',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await ref.read(transactionsProvider.notifier).deleteTransaction(id);
      if (!mounted) return;
      Navigator.of(context).pop(TransactionAction.deleted);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _deleting = false;
        _error = friendlyErrorMessage(error);
      });
    }
  }

  String _metaLine() {
    final when = formatDateTime(_tx.createdAt);
    final source = walletNameOf(_tx, widget.wallets);
    switch (_tx.type) {
      case TransactionType.transfer:
        final destination = destinationWalletName(_tx, widget.wallets);
        return destination == null
            ? '$source • $when'
            : '$source → $destination • $when';
      case TransactionType.reimburseOut:
        final counterparty = _tx.counterparty?.trim();
        final name = counterparty == null || counterparty.isEmpty
            ? 'Tanpa nama'
            : 'Untuk $counterparty';
        return '$name • $source\n$when';
      case TransactionType.expense:
      case TransactionType.income:
      case TransactionType.reimburseIn:
      case TransactionType.adjustment:
        return '$source • $when';
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final category = widget.categories[_tx.categoryId];
    final title = transactionTitle(
      _tx,
      wallets: widget.wallets,
      categories: widget.categories,
    );
    final hidden = ref.watch(amountsHiddenProvider).value ?? false;
    final amountText = hidden ? maskedRupiah : transactionAmountText(_tx);
    final amountColor = transactionAmountColor(_tx);
    final editable = isEditableTransaction(_tx);
    final lockedReason = switch (_tx.type) {
      TransactionType.adjustment =>
        'Penyesuaian saldo tercatat otomatis. Hapus transaksi ini untuk '
            'mengembalikan saldo sebelumnya.',
      TransactionType.reimburseOut when _tx.isSettledReimburse =>
        'Reimburse yang sudah lunas tidak dapat diedit. Kamu masih bisa '
            'menghapusnya untuk membatalkan pelunasan.',
      TransactionType.reimburseIn =>
        'Pencatatan pelunasan mengikuti transaksi reimburse asalnya.',
      _ => null,
    };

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
                Expanded(
                  child: Text(
                    'Aksi Transaksi',
                    style: AppTypography.headlineLargeMobile,
                  ),
                ),
                SheetIconButton(
                  icon: Icons.close_rounded,
                  tooltip: 'Tutup',
                  onTap: _deleting ? () {} : () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            AppCard(
              padding: const EdgeInsets.all(AppSpacing.cardPad),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: AppColors.softMint,
                      borderRadius: AppRadii.iconBoxRadius,
                    ),
                    child: Icon(
                      transactionIcon(_tx, category),
                      size: 20,
                      color: AppColors.deepHeading,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: AppTypography.titleMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(_metaLine(), style: AppTypography.bodySmall),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    amountText,
                    style: AppTypography.moneySmall.copyWith(
                      color: amountColor,
                    ),
                  ),
                ],
              ),
            ),
            if (lockedReason != null) ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.softMint,
                  borderRadius: AppRadii.baseRadius,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: AppColors.mutedText,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(lockedReason, style: AppTypography.bodySmall),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            if (editable)
              _ActionTile(
                icon: Icons.edit_rounded,
                iconBackground: AppColors.softMint,
                iconColor: AppColors.deepHeading,
                title: 'Edit Transaksi',
                subtitle: _tx.type == TransactionType.transfer
                    ? 'Ubah nominal, dompet, biaya admin, atau catatan'
                    : 'Ubah nominal, dompet, kategori, atau catatan',
                onTap: _deleting
                    ? null
                    : () => Navigator.of(context).pop(TransactionAction.edit),
              ),
            if (editable) const SizedBox(height: AppSpacing.sm),
            _ActionTile(
              icon: Icons.delete_outline_rounded,
              iconBackground: AppColors.expenseTint,
              iconColor: AppColors.expenseText,
              title: _deleting ? 'Menghapus...' : 'Hapus Transaksi',
              subtitle: _tx.type == TransactionType.transfer
                  ? 'Kembalikan saldo kedua dompet seperti semula'
                  : 'Kembalikan saldo dompet seperti semula',
              titleColor: AppColors.expenseText,
              onTap: _deleting ? null : _delete,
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
                child: Text(
                  _error!,
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.expenseText,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.iconBackground,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.titleColor = AppColors.deepHeading,
  });

  final IconData icon;
  final Color iconBackground;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Color titleColor;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Material(
        color: AppColors.pureWhite,
        borderRadius: AppRadii.cardRadius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.cardPad),
            decoration: const BoxDecoration(
              borderRadius: AppRadii.cardRadius,
              boxShadow: AppShadows.ambient,
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: iconBackground,
                    borderRadius: AppRadii.iconBoxRadius,
                  ),
                  child: Icon(icon, size: 20, color: iconColor),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: AppTypography.titleMedium.copyWith(
                          color: titleColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(subtitle, style: AppTypography.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppColors.mutedText,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
