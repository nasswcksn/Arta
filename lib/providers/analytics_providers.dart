import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/date_ranges.dart';
import '../data/models/analytics_snapshot.dart';
import 'database_providers.dart';
import 'transaction_providers.dart';

/// All-time income / expense analytics computed by the accounting engine.
///
/// Watches [transactionsProvider] so every ledger write triggers a re-query.
final analyticsProvider = FutureProvider<AnalyticsSnapshot>((ref) {
  ref.watch(transactionsProvider);
  return ref.read(transactionRepositoryProvider).getAnalytics();
});

/// Analytics scoped to a half-open calendar [DateRange] (week/month/year).
///
/// Uses the same accounting rules as [analyticsProvider]: transfer principals
/// and reimbursements are excluded from expense/income totals while admin fees
/// count as expense. Re-queries whenever the ledger changes.
final analyticsForRangeProvider =
    FutureProvider.family<AnalyticsSnapshot, DateRange>((ref, range) {
      ref.watch(transactionsProvider);
      return ref
          .read(transactionRepositoryProvider)
          .getAnalytics(from: range.start, to: range.end);
    });
