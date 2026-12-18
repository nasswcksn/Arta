import 'category.dart';

/// Aggregated expense or income for one category.
class CategoryTotal {
  const CategoryTotal({
    this.categoryId,
    required this.name,
    required this.type,
    required this.total,
  });

  final int? categoryId;
  final String name;
  final CategoryType type;

  /// Total in whole Rupiah.
  final int total;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CategoryTotal &&
        other.categoryId == categoryId &&
        other.name == name &&
        other.type == type &&
        other.total == total;
  }

  @override
  int get hashCode => Object.hash(categoryId, name, type, total);

  @override
  String toString() => 'CategoryTotal($name: $total)';
}

/// A recurring spending habit detected from `expense` entries.
///
/// Entries are grouped by their note when present, otherwise by category
/// name. `average` is the integer Rupiah mean per occurrence.
class MicroSpendingHabit {
  const MicroSpendingHabit({
    required this.label,
    required this.categoryName,
    required this.iconKey,
    required this.count,
    required this.total,
  });

  final String label;
  final String categoryName;
  final String iconKey;
  final int count;
  final int total;

  int get average => count == 0 ? 0 : total ~/ count;

  @override
  String toString() => 'MicroSpendingHabit($label: ${count}x, $total)';
}

/// Read-only analytics snapshot computed by `TransactionRepository`.
///
/// `totalExpense` includes expense amounts plus every admin fee (counted under
/// "Biaya Admin"); transfer amounts, reimbursement amounts, and balance
/// adjustments are excluded. `totalIncome` counts only `income` entries, so
/// settled reimbursements and reconciliations never inflate income.
class AnalyticsSnapshot {
  const AnalyticsSnapshot({
    required this.totalIncome,
    required this.totalExpense,
    required this.expenseByCategory,
    required this.incomeByCategory,
    this.microSpending = const [],
    this.pendingReimburseCount = 0,
    this.pendingReimburseTotal = 0,
  });

  static const AnalyticsSnapshot empty = AnalyticsSnapshot(
    totalIncome: 0,
    totalExpense: 0,
    expenseByCategory: [],
    incomeByCategory: [],
  );

  final int totalIncome;
  final int totalExpense;
  final List<CategoryTotal> expenseByCategory;
  final List<CategoryTotal> incomeByCategory;

  /// Frequent direct expenses (notes/categories), most frequent first.
  final List<MicroSpendingHabit> microSpending;

  /// Number and total of `reimburse_out` entries still awaiting settlement.
  final int pendingReimburseCount;
  final int pendingReimburseTotal;

  /// Pure income minus pure expense (admin fees included in expense).
  int get netCashFlow => totalIncome - totalExpense;

  @override
  String toString() =>
      'AnalyticsSnapshot(income: $totalIncome, expense: $totalExpense, '
      'pendingReimburse: $pendingReimburseCount/$pendingReimburseTotal)';
}
