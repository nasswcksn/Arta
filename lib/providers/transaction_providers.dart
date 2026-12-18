import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/quick_preset.dart';
import '../data/models/transaction_item.dart';
import '../data/repositories/repositories.dart';
import 'database_providers.dart';
import 'wallet_providers.dart';

/// All ledger entries, newest first. Mutations go through this notifier so
/// wallet balances refresh automatically after every write.
final transactionsProvider =
    AsyncNotifierProvider<TransactionsNotifier, List<TransactionItem>>(
      TransactionsNotifier.new,
    );

class TransactionsNotifier extends AsyncNotifier<List<TransactionItem>> {
  TransactionRepository get _repo => ref.read(transactionRepositoryProvider);

  @override
  Future<List<TransactionItem>> build() => _repo.getAll();

  Future<void> reload() async {
    state = await AsyncValue.guard(_repo.getAll);
  }

  /// Refreshes the ledger and invalidates wallet balances. Analytics and
  /// pending-reimburse providers watch [transactionsProvider], so they rebuild
  /// automatically when the new list is emitted.
  Future<void> _afterWrite() async {
    await reload();
    ref.invalidate(walletsProvider);
  }

  Future<TransactionItem> addExpense({
    required int amount,
    required int walletId,
    int? categoryId,
    String? note,
    int adminFee = 0,
    DateTime? createdAt,
  }) async {
    final tx = await _repo.addExpense(
      amount: amount,
      walletId: walletId,
      categoryId: categoryId,
      note: note,
      adminFee: adminFee,
      createdAt: createdAt,
    );
    await _afterWrite();
    return tx;
  }

  Future<TransactionItem> addIncome({
    required int amount,
    required int walletId,
    int? categoryId,
    String? note,
    DateTime? createdAt,
  }) async {
    final tx = await _repo.addIncome(
      amount: amount,
      walletId: walletId,
      categoryId: categoryId,
      note: note,
      createdAt: createdAt,
    );
    await _afterWrite();
    return tx;
  }

  Future<TransactionItem> addTransfer({
    required int amount,
    required int walletId,
    required int toWalletId,
    int adminFee = 0,
    String? note,
    DateTime? createdAt,
  }) async {
    final tx = await _repo.addTransfer(
      amount: amount,
      walletId: walletId,
      toWalletId: toWalletId,
      adminFee: adminFee,
      note: note,
      createdAt: createdAt,
    );
    await _afterWrite();
    return tx;
  }

  Future<TransactionItem> addReimburseOut({
    required int amount,
    required int walletId,
    required String counterparty,
    int? categoryId,
    String? note,
    int adminFee = 0,
    DateTime? createdAt,
  }) async {
    final tx = await _repo.addReimburseOut(
      amount: amount,
      walletId: walletId,
      counterparty: counterparty,
      categoryId: categoryId,
      note: note,
      adminFee: adminFee,
      createdAt: createdAt,
    );
    await _afterWrite();
    return tx;
  }

  Future<TransactionItem> settleReimburse(
    int reimburseTxId,
    int targetWalletId, {
    String? note,
    DateTime? settledAt,
  }) async {
    final tx = await _repo.settleReimburse(
      reimburseTxId,
      targetWalletId,
      note: note,
      settledAt: settledAt,
    );
    await _afterWrite();
    return tx;
  }

  Future<TransactionItem?> reconcileWallet(
    int walletId,
    int actualBalance, {
    String? note,
    DateTime? createdAt,
  }) async {
    final tx = await _repo.reconcileWallet(
      walletId,
      actualBalance,
      note: note,
      createdAt: createdAt,
    );
    await _afterWrite();
    return tx;
  }

  Future<TransactionItem> updateTransaction(TransactionItem transaction) async {
    final updated = await _repo.updateTransaction(transaction);
    await _afterWrite();
    return updated;
  }

  Future<void> deleteTransaction(int id) async {
    await _repo.deleteTransaction(id);
    await _afterWrite();
  }

  /// Logs a quick preset as an expense (optionally overriding the wallet).
  Future<TransactionItem> logQuickPreset(
    QuickPreset preset, {
    int? walletId,
    DateTime? createdAt,
  }) {
    return addExpense(
      amount: preset.amount,
      walletId: walletId ?? preset.walletId,
      categoryId: preset.categoryId,
      note: preset.name,
      createdAt: createdAt,
    );
  }
}

/// Pending reimbursement entries derived from the live ledger.
final pendingReimbursementsProvider =
    Provider<AsyncValue<List<TransactionItem>>>((ref) {
      return ref
          .watch(transactionsProvider)
          .whenData(
            (items) => items
                .where((t) => t.isPendingReimburse)
                .toList(growable: false),
          );
    });

/// Total Rp still waiting to be reimbursed.
final pendingReimburseTotalProvider = Provider<AsyncValue<int>>((ref) {
  return ref
      .watch(pendingReimbursementsProvider)
      .whenData(
        (items) => items.fold<int>(0, (sum, item) => sum + item.amount),
      );
});
