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
import 'private_amount.dart';

/// Where a [TransactionRow] is rendered.
enum TransactionRowVariant {
  /// Home feed: wallet + time on the left meta, short date under the amount.
  home,

  /// History: `via Dompet • 08:15` meta, amount only on the right.
  history,
}

/// Shared ledger row used by Home and History.
class TransactionRow extends ConsumerWidget {
  const TransactionRow({
    super.key,
    required this.transaction,
    required this.wallets,
    required this.categories,
    this.variant = TransactionRowVariant.home,
    this.onTap,
  });

  final TransactionItem transaction;
  final Map<int, Wallet> wallets;
  final Map<int, Category> categories;
  final TransactionRowVariant variant;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(amountsHiddenProvider).value ?? false;
    final category = categories[transaction.categoryId];
    final title = transactionTitle(
      transaction,
      wallets: wallets,
      categories: categories,
    );
    final amount = hidden ? maskedRupiah : transactionAmountText(transaction);
    final amountColor = transactionAmountColor(transaction);
    final walletName = walletNameOf(transaction, wallets);
    final time = formatTime(transaction.createdAt);
    final metaPrefix = variant == TransactionRowVariant.history
        ? 'via $walletName • $time'
        : '$walletName • $time';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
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
                  transactionIcon(transaction, category),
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (transaction.adminFee > 0)
                          _MetaPill(
                            label:
                                '+ Admin ${hidden ? maskedRupiah : formatRupiah(transaction.adminFee)}',
                            background: AppColors.expenseTint,
                            foreground: AppColors.expenseText,
                          ),
                        if (transaction.type == TransactionType.reimburseOut)
                          _MetaPill(
                            label:
                                transaction.reimburseStatus ==
                                    ReimburseStatus.settled
                                ? 'Reimburse Lunas'
                                : 'Reimburse Pending',
                            background:
                                transaction.reimburseStatus ==
                                    ReimburseStatus.settled
                                ? AppColors.incomeTint
                                : AppColors.reimburseTint,
                            foreground:
                                transaction.reimburseStatus ==
                                    ReimburseStatus.settled
                                ? AppColors.incomeText
                                : AppColors.reimburseText,
                          ),
                        Text(
                          metaPrefix,
                          style: AppTypography.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    amount,
                    style: AppTypography.moneySmall.copyWith(
                      color: amountColor,
                    ),
                  ),
                  if (variant == TransactionRowVariant.home) ...[
                    const SizedBox(height: 2),
                    Text(
                      formatDayMonth(transaction.createdAt),
                      style: AppTypography.bodySmall,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: AppTypography.labelSmall.copyWith(color: foreground),
      ),
    );
  }
}
