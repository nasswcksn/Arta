import 'package:arta/data/db/app_database.dart';
import 'package:arta/data/models/models.dart';
import 'package:arta/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('notifier transaksi menjaga sinkronisasi dompet, analitik, dan reimburse pending', () async {
    final db = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(db.close);

    final container = ProviderContainer.test(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    final walletSub = container.listen(walletsProvider, (_, _) {});
    final txSub = container.listen(transactionsProvider, (_, _) {});
    final analyticsSub = container.listen(analyticsProvider, (_, _) {});
    addTearDown(walletSub.close);
    addTearDown(txSub.close);
    addTearDown(analyticsSub.close);

    var wallets = await container.read(walletsProvider.future);
    await container.read(transactionsProvider.future);
    await container.read(analyticsProvider.future);

    expect(wallets, hasLength(6));
    expect(container.read(totalBalanceProvider).value, 0);
    expect(container.read(analyticsProvider).value!.totalExpense, 0);
    expect(container.read(walletsByGroupProvider).value!.keys.toList(), [
      WalletGroup.cash,
      WalletGroup.ewallet,
    ]);
    expect(
      container.read(walletsByGroupProvider).value![WalletGroup.cash],
      hasLength(2),
    );
    expect(
      container.read(walletsByGroupProvider).value![WalletGroup.ewallet],
      hasLength(4),
    );

    final dompet = wallets.firstWhere((w) => w.name == 'Dompet');
    final gopay = wallets.firstWhere((w) => w.name == 'GoPay');
    final categories = await container.read(categoriesProvider.future);
    final makan = categories.firstWhere(
      (c) => c.isExpense && c.name == 'Makan & Jajan',
    );
    final presets = await container.read(quickPresetsProvider.future);
    final parkir = presets.firstWhere((p) => p.name == 'Parkir 2k');
    expect(container.read(expenseCategoriesProvider).value, hasLength(8));
    expect(container.read(incomeCategoriesProvider).value, hasLength(4));

    final transactions = container.read(transactionsProvider.notifier);

    // Fund Dompet via reconciliation.
    await transactions.reconcileWallet(dompet.id!, 500000);
    wallets = await container.read(walletsProvider.future);
    expect(wallets.firstWhere((w) => w.id == dompet.id).balance, 500000);
    expect(container.read(totalBalanceProvider).value, 500000);

    // Expense.
    await transactions.addExpense(
      amount: 20000,
      walletId: dompet.id!,
      categoryId: makan.id,
    );
    wallets = await container.read(walletsProvider.future);
    expect(wallets.firstWhere((w) => w.id == dompet.id).balance, 480000);
    var snapshot = await container.read(analyticsProvider.future);
    expect(snapshot.totalExpense, 20000);
    expect(snapshot.totalIncome, 0);

    // Pending reimbursement is tracked but excluded from expenses/income.
    await transactions.addReimburseOut(
      amount: 30000,
      walletId: dompet.id!,
      counterparty: 'Budi',
    );
    snapshot = await container.read(analyticsProvider.future);
    expect(snapshot.totalExpense, 20000);
    expect(snapshot.totalIncome, 0);
    expect(snapshot.pendingReimburseCount, 1);
    expect(snapshot.pendingReimburseTotal, 30000);
    final pending = container.read(pendingReimbursementsProvider).value!;
    expect(pending, hasLength(1));
    expect(container.read(pendingReimburseTotalProvider).value, 30000);

    // Settle into a different wallet: GoPay receives Rp30.000, income stays 0.
    await transactions.settleReimburse(pending.single.id!, gopay.id!);
    snapshot = await container.read(analyticsProvider.future);
    expect(snapshot.totalExpense, 20000);
    expect(snapshot.totalIncome, 0);
    expect(snapshot.pendingReimburseCount, 0);
    expect(container.read(pendingReimbursementsProvider).value, isEmpty);
    expect(container.read(pendingReimburseTotalProvider).value, 0);
    wallets = await container.read(walletsProvider.future);
    expect(wallets.firstWhere((w) => w.id == dompet.id).balance, 450000);
    expect(wallets.firstWhere((w) => w.id == gopay.id).balance, 30000);
    expect(container.read(totalBalanceProvider).value, 480000);

    // Quick preset logs an expense from Dompet.
    await transactions.logQuickPreset(parkir);
    wallets = await container.read(walletsProvider.future);
    expect(wallets.firstWhere((w) => w.id == dompet.id).balance, 448000);
    snapshot = await container.read(analyticsProvider.future);
    expect(snapshot.totalExpense, 22000);

    // Editing and deleting through the notifier keep everything in sync.
    final beforeTransfer = await container.read(transactionsProvider.future);
    final transfer = await transactions.addTransfer(
      amount: 100000,
      walletId: dompet.id!,
      toWalletId: gopay.id!,
      adminFee: 1000,
    );
    expect(
      (await container.read(transactionsProvider.future)).length,
      beforeTransfer.length + 1,
    );
    snapshot = await container.read(analyticsProvider.future);
    expect(snapshot.totalExpense, 23000);
    expect(snapshot.totalIncome, 0);

    await transactions.deleteTransaction(transfer.id!);
    snapshot = await container.read(analyticsProvider.future);
    expect(snapshot.totalExpense, 22000);
    wallets = await container.read(walletsProvider.future);
    expect(wallets.firstWhere((w) => w.id == dompet.id).balance, 448000);
    expect(wallets.firstWhere((w) => w.id == gopay.id).balance, 30000);
    expect(
      (await container.read(transactionsProvider.future)).length,
      beforeTransfer.length,
    );

    // Quick preset editing through its notifier.
    final presetsNotifier = container.read(quickPresetsProvider.notifier);
    final edited = await presetsNotifier.updatePreset(
      parkir.copyWith(amount: 4000, name: 'Parkir 4k'),
    );
    expect(edited.amount, 4000);
    final updatedPresets = await container.read(quickPresetsProvider.future);
    expect(updatedPresets.firstWhere((p) => p.id == parkir.id).amount, 4000);

    // Deleting a wallet with transactions through the notifier surfaces the error.
    await expectLater(
      container.read(walletsProvider.notifier).deleteWallet(dompet.id!),
      throwsStateError,
    );
  });
}
