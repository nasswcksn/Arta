import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';
import '../../../core/utils/utils.dart';
import '../../../data/models/category.dart';
import '../../../data/models/transaction_item.dart';
import '../../../data/models/wallet.dart';

/// Filter options for the "Transaksi Terakhir" list on Home.
enum HomeTxFilter {
  all('Semua'),
  masuk('Masuk'),
  keluar('Keluar'),
  transfer('Transfer');

  const HomeTxFilter(this.label);

  final String label;

  /// Semantic dot shown before the label (`Semua` has no dot).
  Color? get dotColor => switch (this) {
    HomeTxFilter.all => null,
    HomeTxFilter.masuk => AppColors.income,
    HomeTxFilter.keluar => AppColors.expense,
    HomeTxFilter.transfer => AppColors.transfer,
  };
}

/// Feed lists hide internal `reimburse_in` settlement rows so a settled
/// reimbursement appears once (as its original `reimburse_out` entry).
bool isFeedTransaction(TransactionItem tx) =>
    tx.type != TransactionType.reimburseIn;

bool matchesHomeFilter(TransactionItem tx, HomeTxFilter filter) {
  switch (filter) {
    case HomeTxFilter.all:
      return true;
    case HomeTxFilter.masuk:
      return tx.type == TransactionType.income;
    case HomeTxFilter.keluar:
      return tx.type == TransactionType.expense ||
          tx.type == TransactionType.reimburseOut;
    case HomeTxFilter.transfer:
      return tx.type == TransactionType.transfer;
  }
}

Map<int, Wallet> indexWallets(Iterable<Wallet> wallets) {
  return {
    for (final wallet in wallets)
      if (wallet.id != null) wallet.id!: wallet,
  };
}

Map<int, Category> indexCategories(Iterable<Category> categories) {
  return {
    for (final category in categories)
      if (category.id != null) category.id!: category,
  };
}

/// Primary title shown for [tx] in feed rows.
String transactionTitle(
  TransactionItem tx, {
  required Map<int, Wallet> wallets,
  required Map<int, Category> categories,
}) {
  final note = tx.note?.trim();
  final hasNote = note != null && note.isNotEmpty;
  switch (tx.type) {
    case TransactionType.expense:
      if (hasNote) return note;
      return categories[tx.categoryId]?.name ?? 'Pengeluaran';
    case TransactionType.income:
      if (hasNote) return note;
      return categories[tx.categoryId]?.name ?? 'Pemasukan';
    case TransactionType.transfer:
      if (hasNote) return note;
      final destination = wallets[tx.toWalletId];
      return destination == null
          ? 'Transfer'
          : 'Transfer ke ${destination.name}';
    case TransactionType.reimburseOut:
      if (hasNote) return note;
      final counterparty = tx.counterparty?.trim();
      if (counterparty != null && counterparty.isNotEmpty) {
        return 'Reimburse $counterparty';
      }
      return 'Reimburse';
    case TransactionType.reimburseIn:
      return hasNote ? note : 'Reimburse Masuk';
    case TransactionType.adjustment:
      return hasNote ? note : 'Penyesuaian Saldo';
  }
}

/// Source wallet name for a transaction.
String walletNameOf(TransactionItem tx, Map<int, Wallet> wallets) {
  return wallets[tx.walletId]?.name ?? 'Dompet';
}

/// Destination wallet name for a transfer (null for other types).
String? destinationWalletName(TransactionItem tx, Map<int, Wallet> wallets) {
  if (tx.type != TransactionType.transfer) return null;
  return wallets[tx.toWalletId]?.name;
}

/// Signed amount text for the right side of a transaction row.
String transactionAmountText(TransactionItem tx) {
  final amount = formatRupiah(tx.amount.abs());
  switch (tx.type) {
    case TransactionType.expense:
      return '-$amount';
    case TransactionType.income:
    case TransactionType.reimburseIn:
      return '+$amount';
    case TransactionType.transfer:
      // Transfer principals are internal moves, shown as a positive move.
      return amount;
    case TransactionType.reimburseOut:
      return '-$amount';
    case TransactionType.adjustment:
      return formatRupiah(tx.amount, withSign: true);
  }
}

/// Amount color following the semantic palette.
Color transactionAmountColor(TransactionItem tx) {
  switch (tx.type) {
    case TransactionType.expense:
      return AppColors.expenseText;
    case TransactionType.income:
    case TransactionType.transfer:
      return AppColors.incomeText;
    case TransactionType.reimburseOut:
    case TransactionType.reimburseIn:
      return AppColors.reimburseText;
    case TransactionType.adjustment:
      return tx.amount < 0 ? AppColors.expenseText : AppColors.incomeText;
  }
}

/// Whether [tx] can be edited in the transaction form.
bool isEditableTransaction(TransactionItem tx) {
  if (tx.type == TransactionType.reimburseIn) return false;
  if (tx.type == TransactionType.reimburseOut &&
      tx.reimburseStatus == ReimburseStatus.settled) {
    return false;
  }
  if (tx.type == TransactionType.adjustment) return false;
  return true;
}
