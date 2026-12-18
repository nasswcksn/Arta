/// Pure accounting classification helpers shared by UI summaries/charts.
///
/// These mirror `TransactionRepository` analytics rules so every screen agrees
/// on what counts as pure income or pure expense.
library;

import '../../data/models/transaction_item.dart';

/// Only `income` entries count as income.
int pureIncomeOf(TransactionItem tx) =>
    tx.type == TransactionType.income ? tx.amount : 0;

/// Expense amounts count in full; transfer/reimburse outflows contribute only
/// their admin fee; all other types contribute zero.
int pureExpenseOf(TransactionItem tx) {
  switch (tx.type) {
    case TransactionType.expense:
      return tx.amount + tx.adminFee;
    case TransactionType.transfer:
    case TransactionType.reimburseOut:
      return tx.adminFee;
    case TransactionType.income:
    case TransactionType.reimburseIn:
    case TransactionType.adjustment:
      return 0;
  }
}

/// Pure income minus pure expense across [transactions].
int pureNetOf(Iterable<TransactionItem> transactions) {
  var net = 0;
  for (final tx in transactions) {
    net += pureIncomeOf(tx) - pureExpenseOf(tx);
  }
  return net;
}
