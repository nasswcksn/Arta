import 'package:arta/data/db/app_database.dart';
import 'package:arta/data/models/models.dart';
import 'package:arta/data/repositories/repositories.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase db;
  late WalletRepository walletRepo;
  late CategoryRepository categoryRepo;
  late TransactionRepository txRepo;
  late QuickPresetRepository presetRepo;

  late Wallet dompet;
  late Wallet gopay;
  late Wallet dana;
  late Wallet ovo;

  late Category makan;
  late Category transportasi;
  late Category digital;
  late Category admin;
  late Category lainExpense;
  late Category uangSaku;
  late Category thr;
  late Category project;
  late Category lainIncome;

  Future<int> balanceOf(Wallet wallet) async =>
      (await walletRepo.getById(wallet.id!))!.balance;

  /// Sets a wallet's balance via reconciliation (records an adjustment that is
  /// excluded from income/expense analytics).
  Future<void> setBalance(Wallet wallet, int target) async {
    final current = await balanceOf(wallet);
    if (current == target) return;
    final adjustment = await txRepo.reconcileWallet(
      wallet.id!,
      target,
      note: 'Saldo awal pengujian',
    );
    expect(adjustment, isNotNull);
  }

  setUp(() async {
    db = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    walletRepo = WalletRepository(db);
    categoryRepo = CategoryRepository(db);
    txRepo = TransactionRepository(db);
    presetRepo = QuickPresetRepository(db);

    final wallets = await walletRepo.getAll();
    Wallet walletNamed(String name) =>
        wallets.firstWhere((w) => w.name == name);
    dompet = walletNamed('Dompet');
    gopay = walletNamed('GoPay');
    dana = walletNamed('DANA');
    ovo = walletNamed('OVO');

    final categories = await categoryRepo.getAll();
    Category categoryNamed(String name, CategoryType type) =>
        categories.firstWhere((c) => c.name == name && c.type == type);
    makan = categoryNamed('Makan & Jajan', CategoryType.expense);
    transportasi = categoryNamed('Transportasi', CategoryType.expense);
    digital = categoryNamed('Digital & Pulsa', CategoryType.expense);
    admin = categoryNamed('Biaya Admin', CategoryType.expense);
    lainExpense = categoryNamed('Lain-lain', CategoryType.expense);
    uangSaku = categoryNamed('Uang Saku', CategoryType.income);
    thr = categoryNamed('THR & Hadiah', CategoryType.income);
    project = categoryNamed('Project', CategoryType.income);
    lainIncome = categoryNamed('Lain-lain', CategoryType.income);
  });

  tearDown(() async {
    await db.close();
  });

  group('Seed data & skema', () {
    test('seed 6 dompet dalam 2 grup, 12 kategori, 3 quick preset, dan semua kolom uang INTEGER', () async {
      final wallets = await walletRepo.getAll();
      expect(wallets, hasLength(6));
      expect(
        wallets
            .where((w) => w.group == WalletGroup.cash)
            .map((w) => w.name)
            .toList(),
        ['Dompet', 'Dompet Cadangan'],
      );
      expect(
        wallets
            .where((w) => w.group == WalletGroup.ewallet)
            .map((w) => w.name)
            .toList(),
        ['GoPay', 'DANA', 'ShopeePay', 'OVO'],
      );
      expect(wallets.every((w) => w.balance == 0), isTrue);
      expect(wallets.every((w) => w.id != null), isTrue);

      final expenses = await categoryRepo.getByType(CategoryType.expense);
      expect(expenses.map((c) => c.name).toList(), [
        'Makan & Jajan',
        'Transportasi',
        'Servis & Kendaraan',
        'Digital & Pulsa',
        'Hobi & Lifestyle',
        'Sodaqoh & Sosial',
        'Biaya Admin',
        'Lain-lain',
      ]);
      final incomes = await categoryRepo.getByType(CategoryType.income);
      expect(incomes.map((c) => c.name).toList(), [
        'Uang Saku',
        'THR & Hadiah',
        'Project',
        'Lain-lain',
      ]);
      expect(admin.systemKey, Category.adminFeeSystemKey);
      expect(admin.isAdminFeeCategory, isTrue);
      // Expense and income "Lain-lain" are distinct rows.
      expect(lainExpense.id, isNot(lainIncome.id));
      expect(thr.isIncome, isTrue);
      expect(project.isIncome, isTrue);

      final presets = await presetRepo.getAll();
      expect(presets.map((p) => p.name).toList(), [
        'Parkir 2k',
        'Bensin 20k',
        'Sodaqoh 5k',
      ]);
      expect(presets.map((p) => p.amount).toList(), [2000, 20000, 5000]);
      expect(presets.every((p) => p.walletId == dompet.id), isTrue);
      expect(presets.every((p) => p.categoryId != null), isTrue);

      // Every currency column is INTEGER, never REAL.
      final raw = await db.database;
      const moneyColumns = <String, List<String>>{
        'wallets': ['balance'],
        'transactions': ['amount', 'admin_fee'],
        'quick_presets': ['amount'],
      };
      for (final entry in moneyColumns.entries) {
        final info = await raw.rawQuery('PRAGMA table_info(${entry.key})');
        for (final column in entry.value) {
          final row = info.firstWhere((r) => r['name'] == column);
          expect(
            row['type'],
            'INTEGER',
            reason: '${entry.key}.$column harus INTEGER',
          );
        }
      }
      for (final table in ['wallets', 'transactions', 'quick_presets']) {
        final info = await raw.rawQuery('PRAGMA table_info($table)');
        expect(
          info.where((r) => (r['type'] as String).contains('REAL')),
          isEmpty,
          reason: '$table tidak boleh punya kolom REAL',
        );
      }
    });
  });

  group('Expense & Income', () {
    test(
      'expense dan income memperbarui saldo dompet serta analitik dengan benar',
      () async {
        await setBalance(dompet, 1000000);
        expect(await balanceOf(dompet), 1000000);

        final expense = await txRepo.addExpense(
          amount: 45000,
          walletId: dompet.id!,
          categoryId: makan.id,
          note: 'Makan siang',
        );
        expect(expense.id, isNotNull);
        expect(expense.type, TransactionType.expense);
        expect(expense.adminFee, 0);
        expect(expense.reimburseStatus, isNull);
        expect(await balanceOf(dompet), 955000);

        final income = await txRepo.addIncome(
          amount: 150000,
          walletId: gopay.id!,
          categoryId: uangSaku.id,
          note: 'Uang saku mingguan',
        );
        expect(income.type, TransactionType.income);
        expect(await balanceOf(gopay), 150000);
        expect(await balanceOf(dompet), 955000);

        final snapshot = await txRepo.getAnalytics();
        // The 1.000.000 reconciliation adjustment is NOT income.
        expect(snapshot.totalIncome, 150000);
        expect(snapshot.totalExpense, 45000);
        expect(snapshot.netCashFlow, 105000);
        expect(snapshot.incomeByCategory, [
          CategoryTotal(
            categoryId: uangSaku.id,
            name: 'Uang Saku',
            type: CategoryType.income,
            total: 150000,
          ),
        ]);
        expect(snapshot.expenseByCategory, [
          CategoryTotal(
            categoryId: makan.id,
            name: 'Makan & Jajan',
            type: CategoryType.expense,
            total: 45000,
          ),
        ]);
        expect(await walletRepo.getTotalBalance(), 1105000);
      },
    );

    test(
      'expense dengan biaya admin memotong saldo sebesar amount + adminFee',
      () async {
        await setBalance(dompet, 100000);
        await txRepo.addExpense(
          amount: 40000,
          walletId: dompet.id!,
          categoryId: digital.id,
          adminFee: 2500,
        );
        expect(await balanceOf(dompet), 57500);

        final snapshot = await txRepo.getAnalytics();
        expect(snapshot.totalExpense, 42500);
        expect(snapshot.expenseByCategory, hasLength(2));
        expect(
          snapshot.expenseByCategory
              .firstWhere((c) => c.categoryId == admin.id)
              .total,
          2500,
        );
      },
    );
  });

  group('Transfer', () {
    test('transfer dengan biaya admin Rp1.000 memotong sumber, menambah tujuan, dan dihitung sebagai beban Biaya Admin', () async {
      await setBalance(dompet, 1000000);
      await setBalance(gopay, 50000);
      await txRepo.addExpense(
        amount: 20000,
        walletId: dompet.id!,
        categoryId: makan.id,
        note: 'Jajan',
      );

      final transfer = await txRepo.addTransfer(
        amount: 200000,
        walletId: dompet.id!,
        toWalletId: gopay.id!,
        adminFee: 1000,
        note: 'Isi saldo GoPay',
      );
      expect(transfer.type, TransactionType.transfer);
      expect(transfer.adminFee, 1000);
      expect(transfer.totalOutflow, 201000);

      // Source: 1.000.000 - 20.000 - 200.000 - 1.000 = 779.000
      expect(await balanceOf(dompet), 779000);
      // Destination receives the full 200.000 (fee stays on the source).
      expect(await balanceOf(gopay), 250000);
      expect(await balanceOf(dana), 0);

      var snapshot = await txRepo.getAnalytics();
      expect(snapshot.totalIncome, 0);
      // Only the 20.000 expense + 1.000 fee; 200.000 transfer is excluded.
      expect(snapshot.totalExpense, 21000);
      expect(snapshot.expenseByCategory, [
        CategoryTotal(
          categoryId: makan.id,
          name: 'Makan & Jajan',
          type: CategoryType.expense,
          total: 20000,
        ),
        CategoryTotal(
          categoryId: admin.id,
          name: 'Biaya Admin',
          type: CategoryType.expense,
          total: 1000,
        ),
      ]);
      expect(
        snapshot.expenseByCategory.any((c) => c.name == 'Transfer'),
        isFalse,
      );
      expect(snapshot.incomeByCategory, isEmpty);

      // A fee-free transfer never counts as expense or income either.
      final freeTransfer = await txRepo.addTransfer(
        amount: 50000,
        walletId: dompet.id!,
        toWalletId: dana.id!,
        note: 'Pindah dana',
      );
      expect(freeTransfer.adminFee, 0);
      expect(await balanceOf(dompet), 729000);
      expect(await balanceOf(dana), 50000);

      snapshot = await txRepo.getAnalytics();
      expect(snapshot.totalExpense, 21000);
      expect(snapshot.totalIncome, 0);
    });

    test('transfer ke dompet yang sama ditolak tanpa mengubah saldo', () async {
      await setBalance(dompet, 100000);
      await expectLater(
        txRepo.addTransfer(
          amount: 50000,
          walletId: dompet.id!,
          toWalletId: dompet.id!,
        ),
        throwsArgumentError,
      );
      expect(await balanceOf(dompet), 100000);
    });
  });

  group('Reimburse', () {
    test('reimburse keluar lalu settle ke dompet berbeda memulihkan kas tanpa menggelembungkan pemasukan', () async {
      await setBalance(dompet, 500000);
      await setBalance(gopay, 100000);
      await txRepo.addExpense(
        amount: 25000,
        walletId: dompet.id!,
        categoryId: makan.id,
        note: 'Kopi',
      );

      final reimburse = await txRepo.addReimburseOut(
        amount: 75000,
        walletId: dompet.id!,
        counterparty: 'Budi',
        categoryId: makan.id,
        note: 'Titip beli buku',
      );
      expect(reimburse.type, TransactionType.reimburseOut);
      expect(reimburse.reimburseStatus, ReimburseStatus.pending);
      expect(reimburse.linkedTransactionId, isNull);
      // 500.000 - 25.000 (kopi) - 75.000 (reimburse) = 400.000
      expect(await balanceOf(dompet), 400000);
      expect(await balanceOf(gopay), 100000);

      var snapshot = await txRepo.getAnalytics();
      expect(snapshot.totalExpense, 25000); // reimburse bukan beban pribadi
      expect(snapshot.totalIncome, 0);
      expect(snapshot.pendingReimburseCount, 1);
      expect(snapshot.pendingReimburseTotal, 75000);
      expect(
        (await txRepo.getPendingReimbursements()).map((t) => t.id).toList(),
        [reimburse.id],
      );

      final settlement = await txRepo.settleReimburse(
        reimburse.id!,
        gopay.id!,
        settledAt: DateTime(2026, 12, 17, 10, 30),
      );
      expect(settlement.type, TransactionType.reimburseIn);
      expect(settlement.amount, 75000);
      expect(settlement.adminFee, 0);
      expect(settlement.walletId, gopay.id);
      expect(settlement.linkedTransactionId, reimburse.id);
      expect(settlement.counterparty, 'Budi');
      expect(settlement.reimburseStatus, ReimburseStatus.settled);
      expect(settlement.createdAt, DateTime(2026, 12, 17, 10, 30));

      // Source is NOT credited; the different target wallet receives the Rp75.000.
      expect(await balanceOf(dompet), 400000);
      expect(await balanceOf(gopay), 175000);
      // Net cash restored to 500.000 + 100.000 - 25.000 (kopi expense).
      expect(await walletRepo.getTotalBalance(), 575000);

      final reloadedOriginal = await txRepo.getById(reimburse.id!);
      expect(reloadedOriginal!.reimburseStatus, ReimburseStatus.settled);
      expect(reloadedOriginal.linkedTransactionId, isNull);

      // Settled reimbursement never inflates income or expense.
      snapshot = await txRepo.getAnalytics();
      expect(snapshot.totalIncome, 0);
      expect(snapshot.totalExpense, 25000);
      expect(snapshot.incomeByCategory, isEmpty);
      expect(snapshot.pendingReimburseCount, 0);
      expect(snapshot.pendingReimburseTotal, 0);
      expect(await txRepo.getPendingReimbursements(), isEmpty);
      expect(await txRepo.getTotalIncome(), 0);

      // Double settlement is rejected and changes nothing.
      await expectLater(
        txRepo.settleReimburse(reimburse.id!, gopay.id!),
        throwsStateError,
      );
      expect(await balanceOf(gopay), 175000);
      expect(
        await txRepo.getAll(type: TransactionType.reimburseIn),
        hasLength(1),
      );
    });

    test(
      'reimburse yang di-settle ke dompet sumber mengembalikan saldo sumber',
      () async {
        await setBalance(dompet, 300000);
        final reimburse = await txRepo.addReimburseOut(
          amount: 40000,
          walletId: dompet.id!,
          counterparty: 'Sari',
        );
        expect(await balanceOf(dompet), 260000);

        final settlement = await txRepo.settleReimburse(
          reimburse.id!,
          dompet.id!,
        );
        expect(settlement.walletId, dompet.id);
        expect(await balanceOf(dompet), 300000);

        final snapshot = await txRepo.getAnalytics();
        expect(snapshot.totalIncome, 0);
        expect(snapshot.totalExpense, 0);
      },
    );

    test(
      'settle reimburse yang tidak ada atau bukan reimburse_out ditolak',
      () async {
        await setBalance(dompet, 100000);
        final expense = await txRepo.addExpense(
          amount: 10000,
          walletId: dompet.id!,
          categoryId: makan.id,
        );
        await expectLater(
          txRepo.settleReimburse(9999, dompet.id!),
          throwsStateError,
        );
        await expectLater(
          txRepo.settleReimburse(expense.id!, dompet.id!),
          throwsStateError,
        );
        expect(await balanceOf(dompet), 90000);
      },
    );
  });

  group('Rekonsiliasi', () {
    test(
      'rekonsiliasi menyesuaikan saldo dan mencatat transaksi adjustment',
      () async {
        await setBalance(dompet, 1000000);
        await txRepo.addExpense(
          amount: 30000,
          walletId: dompet.id!,
          categoryId: makan.id,
        );
        expect(await balanceOf(dompet), 970000);

        final down = await txRepo.reconcileWallet(
          dompet.id!,
          950000,
          note: 'Hitung uang tunai',
        );
        expect(down, isNotNull);
        expect(down!.type, TransactionType.adjustment);
        expect(down.amount, -20000);
        expect(down.note, 'Hitung uang tunai');
        expect(down.adminFee, 0);
        expect(await balanceOf(dompet), 950000);

        var snapshot = await txRepo.getAnalytics();
        expect(snapshot.totalExpense, 30000); // adjustment bukan beban
        expect(snapshot.totalIncome, 0);

        final up = await txRepo.reconcileWallet(dompet.id!, 1000000);
        expect(up, isNotNull);
        expect(up!.type, TransactionType.adjustment);
        expect(up.amount, 50000);
        expect(up.note, 'Penyesuaian saldo');
        expect(await balanceOf(dompet), 1000000);

        final countBefore = (await txRepo.getAll()).length;
        final noChange = await txRepo.reconcileWallet(dompet.id!, 1000000);
        expect(noChange, isNull);
        expect((await txRepo.getAll()).length, countBefore);

        snapshot = await txRepo.getAnalytics();
        expect(snapshot.totalExpense, 30000);
        expect(snapshot.totalIncome, 0);

        await expectLater(
          txRepo.reconcileWallet(dompet.id!, -1),
          throwsArgumentError,
        );
        await expectLater(txRepo.reconcileWallet(9999, 1000), throwsStateError);
      },
    );

    test('adjustment signed amount tersimpan apa adanya di database', () async {
      final down = await txRepo.reconcileWallet(dompet.id!, 0);
      expect(down, isNull); // already 0
      await txRepo.addIncome(
        amount: 50000,
        walletId: ovo.id!,
        categoryId: project.id,
      );
      final adjustment = await txRepo.reconcileWallet(ovo.id!, 20000);
      expect(adjustment!.amount, -30000);
      expect(await balanceOf(ovo), 20000);
      final fetched = await txRepo.getById(adjustment.id!);
      expect(fetched!.amount, -30000);
      expect(fetched.type, TransactionType.adjustment);
    });
  });

  group('Hapus transaksi & reversal', () {
    test(
      'hapus transfer membalikkan nominal dan biaya admin secara tepat',
      () async {
        await setBalance(dompet, 1000000);
        await setBalance(gopay, 100000);
        final expense = await txRepo.addExpense(
          amount: 10000,
          walletId: dompet.id!,
          categoryId: makan.id,
        );

        final transfer = await txRepo.addTransfer(
          amount: 250000,
          walletId: dompet.id!,
          toWalletId: gopay.id!,
          adminFee: 2000,
          note: 'Top up',
        );
        expect(await balanceOf(dompet), 738000);
        expect(await balanceOf(gopay), 350000);
        expect((await txRepo.getAnalytics()).totalExpense, 12000);

        await txRepo.deleteTransaction(transfer.id!);

        expect(await balanceOf(dompet), 990000); // +252.000 (amount + fee)
        expect(await balanceOf(gopay), 100000); // -250.000
        expect(await txRepo.getById(transfer.id!), isNull);
        expect(await txRepo.getById(expense.id!), isNotNull);

        final snapshot = await txRepo.getAnalytics();
        expect(snapshot.totalExpense, 10000); // biaya admin transfer hilang
        expect(snapshot.expenseByCategory, [
          CategoryTotal(
            categoryId: makan.id,
            name: 'Makan & Jajan',
            type: CategoryType.expense,
            total: 10000,
          ),
        ]);
        expect(await walletRepo.getTotalBalance(), 1090000);
      },
    );

    test(
      'hapus expense, income, dan pasangan reimburse membalikkan saldo',
      () async {
        await setBalance(dompet, 200000);
        final baselineCount = (await txRepo.getAll()).length;

        final income = await txRepo.addIncome(
          amount: 80000,
          walletId: gopay.id!,
          categoryId: uangSaku.id,
        );
        expect(await balanceOf(gopay), 80000);
        await txRepo.deleteTransaction(income.id!);
        expect(await balanceOf(gopay), 0);

        final expense = await txRepo.addExpense(
          amount: 15000,
          walletId: dompet.id!,
          categoryId: makan.id,
          adminFee: 500,
        );
        expect(await balanceOf(dompet), 184500);
        await txRepo.deleteTransaction(expense.id!);
        expect(await balanceOf(dompet), 200000);

        // Delete the reimburse_out: its linked reimburse_in is removed too.
        final first = await txRepo.addReimburseOut(
          amount: 60000,
          walletId: dompet.id!,
          counterparty: 'Ani',
        );
        final firstSettlement = await txRepo.settleReimburse(
          first.id!,
          gopay.id!,
        );
        expect(await balanceOf(dompet), 140000);
        expect(await balanceOf(gopay), 60000);

        await txRepo.deleteTransaction(first.id!);
        expect(await balanceOf(dompet), 200000);
        expect(await balanceOf(gopay), 0);
        expect(await txRepo.getById(first.id!), isNull);
        expect(await txRepo.getById(firstSettlement.id!), isNull);

        // Delete the reimburse_in: the original reimburse_out is removed too.
        final second = await txRepo.addReimburseOut(
          amount: 45000,
          walletId: dompet.id!,
          counterparty: 'Cici',
        );
        final secondSettlement = await txRepo.settleReimburse(
          second.id!,
          gopay.id!,
        );
        expect(await balanceOf(dompet), 155000);
        expect(await balanceOf(gopay), 45000);

        await txRepo.deleteTransaction(secondSettlement.id!);
        expect(await balanceOf(dompet), 200000);
        expect(await balanceOf(gopay), 0);
        expect(await txRepo.getById(second.id!), isNull);
        expect(await txRepo.getById(secondSettlement.id!), isNull);

        // Only the opening adjustment remains.
        expect((await txRepo.getAll()).length, baselineCount);
        final snapshot = await txRepo.getAnalytics();
        expect(snapshot.totalExpense, 0);
        expect(snapshot.totalIncome, 0);
        expect(snapshot.pendingReimburseCount, 0);
      },
    );

    test('hapus transaksi yang tidak ada ditolak', () async {
      await expectLater(txRepo.deleteTransaction(9999), throwsStateError);
    });
  });

  group('Update transaksi & reversal', () {
    test('update membalikkan efek lama lalu menerapkan efek baru (nominal, dompet, tipe) secara atomik', () async {
      await setBalance(dompet, 500000);
      await setBalance(gopay, 100000);

      final expense = await txRepo.addExpense(
        amount: 50000,
        walletId: dompet.id!,
        categoryId: makan.id,
        note: 'Awal',
      );
      expect(await balanceOf(dompet), 450000);
      final expenseId = expense.id!;

      // 1. Change amount and category.
      var updated = await txRepo.updateTransaction(
        expense.copyWith(
          amount: 80000,
          categoryId: transportasi.id,
          note: 'Diubah',
        ),
      );
      expect(updated.id, expenseId);
      expect(await balanceOf(dompet), 420000);
      expect(await balanceOf(gopay), 100000);
      var snapshot = await txRepo.getAnalytics();
      expect(snapshot.totalExpense, 80000);
      expect(snapshot.expenseByCategory.single.categoryId, transportasi.id);

      // 2. Move the expense to another wallet: old wallet is refunded.
      updated = await txRepo.updateTransaction(
        updated.copyWith(walletId: gopay.id!),
      );
      expect(await balanceOf(dompet), 500000);
      expect(await balanceOf(gopay), 20000);
      expect(await txRepo.getById(expenseId), updated);
      snapshot = await txRepo.getAnalytics();
      expect(snapshot.totalExpense, 80000);

      // 3. Convert the expense into a transfer with Rp1.000 admin fee.
      updated = await txRepo.updateTransaction(
        updated.copyWith(
          type: TransactionType.transfer,
          walletId: dompet.id!,
          toWalletId: gopay.id!,
          adminFee: 1000,
          categoryId: null,
          note: 'Jadi transfer',
        ),
      );
      expect(updated.type, TransactionType.transfer);
      expect(await balanceOf(dompet), 419000); // 500.000 - 80.000 - 1.000
      expect(await balanceOf(gopay), 180000); // 100.000 + 80.000
      snapshot = await txRepo.getAnalytics();
      expect(snapshot.totalExpense, 1000);
      expect(snapshot.totalIncome, 0);
      expect(snapshot.expenseByCategory.single.name, 'Biaya Admin');

      // 4. Convert the transfer into income (category + status normalized).
      updated = await txRepo.updateTransaction(
        updated.copyWith(
          type: TransactionType.income,
          amount: 100000,
          walletId: dompet.id!,
          toWalletId: null,
          adminFee: 0,
          categoryId: uangSaku.id,
          note: 'Jadi pemasukan',
        ),
      );
      expect(updated.type, TransactionType.income);
      expect(updated.toWalletId, isNull);
      expect(await balanceOf(dompet), 600000); // 419.000 + 81.000 + 100.000
      expect(await balanceOf(gopay), 100000); // 180.000 - 80.000
      snapshot = await txRepo.getAnalytics();
      expect(snapshot.totalExpense, 0);
      expect(snapshot.totalIncome, 100000);
      expect(snapshot.incomeByCategory.single.categoryId, uangSaku.id);
      expect(await walletRepo.getTotalBalance(), 700000);

      // 5. Pending reimbursement can be edited and stays pending.
      final pending = await txRepo.addReimburseOut(
        amount: 30000,
        walletId: dompet.id!,
        counterparty: 'Dewi',
      );
      expect(await balanceOf(dompet), 570000);
      final editedPending = await txRepo.updateTransaction(
        pending.copyWith(amount: 40000, note: 'Diubah'),
      );
      expect(editedPending.type, TransactionType.reimburseOut);
      expect(editedPending.reimburseStatus, ReimburseStatus.pending);
      expect(await balanceOf(dompet), 560000);
      expect(await balanceOf(gopay), 100000);
      snapshot = await txRepo.getAnalytics();
      expect(snapshot.totalExpense, 0);
      expect(snapshot.totalIncome, 100000);
      expect(snapshot.pendingReimburseCount, 1);
      expect(snapshot.pendingReimburseTotal, 40000);

      // 6. Settled reimbursements and reimburse_in entries are immutable.
      final settled = await txRepo.settleReimburse(
        editedPending.id!,
        gopay.id!,
      );
      expect(await balanceOf(dompet), 560000);
      expect(await balanceOf(gopay), 140000);

      await expectLater(
        txRepo.updateTransaction(editedPending.copyWith(amount: 50000)),
        throwsStateError,
      );
      await expectLater(
        txRepo.updateTransaction(settled.copyWith(amount: 1)),
        throwsStateError,
      );

      expect(await balanceOf(dompet), 560000);
      expect(await balanceOf(gopay), 140000);
      final persisted = await txRepo.getById(editedPending.id!);
      expect(persisted!.amount, 40000);
      expect(persisted.reimburseStatus, ReimburseStatus.settled);
      expect(persisted.note, 'Diubah');
    });
  });

  group('Validasi & atomisitas', () {
    test('operasi tulis dengan referensi/nilai tidak valid tidak mengubah saldo maupun meninggalkan transaksi', () async {
      await setBalance(dompet, 100000);
      final baseline = (await txRepo.getAll()).length;

      await expectLater(
        txRepo.addTransfer(
          amount: 50000,
          walletId: dompet.id!,
          toWalletId: 9999,
        ),
        throwsStateError,
      );
      await expectLater(
        txRepo.addTransfer(
          amount: 50000,
          walletId: dompet.id!,
          toWalletId: dompet.id!,
        ),
        throwsArgumentError,
      );
      await expectLater(
        txRepo.addTransfer(
          amount: 50000,
          walletId: dompet.id!,
          toWalletId: gopay.id!,
          adminFee: -1,
        ),
        throwsArgumentError,
      );
      await expectLater(
        txRepo.addExpense(amount: 50000, walletId: 9999, categoryId: makan.id),
        throwsStateError,
      );
      await expectLater(
        txRepo.addExpense(
          amount: 50000,
          walletId: dompet.id!,
          categoryId: uangSaku.id,
        ),
        throwsArgumentError,
      );
      await expectLater(
        txRepo.addExpense(
          amount: 50000,
          walletId: dompet.id!,
          categoryId: 9999,
        ),
        throwsStateError,
      );
      await expectLater(
        txRepo.addExpense(
          amount: 0,
          walletId: dompet.id!,
          categoryId: makan.id,
        ),
        throwsArgumentError,
      );
      await expectLater(
        txRepo.addExpense(
          amount: -5000,
          walletId: dompet.id!,
          categoryId: makan.id,
        ),
        throwsArgumentError,
      );
      await expectLater(
        txRepo.addExpense(
          amount: 5000,
          walletId: dompet.id!,
          categoryId: makan.id,
          adminFee: -1,
        ),
        throwsArgumentError,
      );
      await expectLater(
        txRepo.addIncome(
          amount: 5000,
          walletId: dompet.id!,
          categoryId: makan.id,
        ),
        throwsArgumentError,
      );
      await expectLater(
        txRepo.addReimburseOut(
          amount: 5000,
          walletId: dompet.id!,
          counterparty: '   ',
        ),
        throwsArgumentError,
      );
      await expectLater(
        txRepo.addTransaction(
          TransactionItem(
            type: TransactionType.reimburseIn,
            amount: 5000,
            walletId: dompet.id!,
            createdAt: DateTime.now(),
          ),
        ),
        throwsArgumentError,
      );

      expect(await balanceOf(dompet), 100000);
      expect(await balanceOf(gopay), 0);
      expect((await txRepo.getAll()).length, baseline);

      // A failing edit rolls back completely — no half-applied balance change.
      final expense = await txRepo.addExpense(
        amount: 20000,
        walletId: dompet.id!,
        categoryId: makan.id,
      );
      await expectLater(
        txRepo.updateTransaction(
          expense.copyWith(walletId: gopay.id!, categoryId: uangSaku.id),
        ),
        throwsArgumentError,
      );
      expect(await balanceOf(dompet), 80000);
      expect(await balanceOf(gopay), 0);
      expect((await txRepo.getById(expense.id!))!.walletId, dompet.id);

      await expectLater(
        txRepo.updateTransaction(
          expense.copyWith(id: 9999, walletId: gopay.id!),
        ),
        throwsStateError,
      );
      expect(await balanceOf(dompet), 80000);
      expect(await balanceOf(gopay), 0);
      expect((await txRepo.getById(expense.id!))!.walletId, dompet.id);
    });
  });

  group('Quick preset & kategori', () {
    test('quick preset bawaan dapat diedit, ditambah, dan dihapus', () async {
      final presets = await presetRepo.getAll();
      expect(presets, hasLength(3));
      final parkir = presets.firstWhere((p) => p.name == 'Parkir 2k');
      expect(parkir.amount, 2000);
      expect(parkir.walletId, dompet.id);

      final edited = await presetRepo.update(
        parkir.copyWith(
          name: 'Parkir Motor',
          amount: 3000,
          walletId: gopay.id!,
        ),
      );
      expect(edited.name, 'Parkir Motor');
      expect(edited.amount, 3000);
      expect(edited.walletId, gopay.id);
      expect(edited.categoryId, parkir.categoryId);
      final persisted = await presetRepo.getById(parkir.id!);
      expect(persisted!.name, 'Parkir Motor');
      expect(persisted.amount, 3000);
      expect(persisted.walletId, gopay.id);

      final added = await presetRepo.create(
        name: 'Kopi 15k',
        amount: 15000,
        walletId: dompet.id!,
        categoryId: makan.id,
      );
      expect(added.id, isNotNull);
      expect(await presetRepo.getAll(), hasLength(4));

      await presetRepo.delete(added.id!);
      expect(await presetRepo.getAll(), hasLength(3));
      await expectLater(presetRepo.delete(added.id!), throwsStateError);

      await expectLater(
        presetRepo.create(name: 'Nol', amount: 0, walletId: dompet.id!),
        throwsArgumentError,
      );
      await expectLater(
        presetRepo.create(name: 'Tanpa dompet', amount: 1000, walletId: 9999),
        throwsStateError,
      );
      await expectLater(
        presetRepo.create(
          name: 'Salah kategori',
          amount: 1000,
          walletId: dompet.id!,
          categoryId: uangSaku.id,
        ),
        throwsArgumentError,
      );
    });

    test('kategori sistem Biaya Admin terlindungi dan tetap menerima biaya admin meski diganti nama', () async {
      await expectLater(categoryRepo.delete(admin.id!), throwsStateError);

      final renamed = await categoryRepo.update(
        admin.copyWith(name: 'Admin & Layanan'),
      );
      expect(renamed.name, 'Admin & Layanan');

      await setBalance(dompet, 500000);
      await txRepo.addTransfer(
        amount: 100000,
        walletId: dompet.id!,
        toWalletId: gopay.id!,
        adminFee: 2500,
      );

      final snapshot = await txRepo.getAnalytics();
      expect(snapshot.totalExpense, 2500);
      expect(snapshot.expenseByCategory, [
        CategoryTotal(
          categoryId: admin.id,
          name: 'Admin & Layanan',
          type: CategoryType.expense,
          total: 2500,
        ),
      ]);

      final custom = await categoryRepo.create(
        name: 'Kopi',
        type: CategoryType.expense,
      );
      expect(custom.id, isNotNull);
      expect(custom.isAdminFeeCategory, isFalse);
      await expectLater(
        categoryRepo.create(name: 'kopi', type: CategoryType.expense),
        throwsArgumentError,
      );
      // Same name is allowed for the other type.
      final customIncome = await categoryRepo.create(
        name: 'Kopi',
        type: CategoryType.income,
      );
      expect(customIncome.type, CategoryType.income);

      await categoryRepo.delete(custom.id!);
      expect(await categoryRepo.getById(custom.id!), isNull);

      // A category referenced by a transaction cannot be deleted.
      final used = await categoryRepo.create(
        name: 'Parkir',
        type: CategoryType.expense,
      );
      await txRepo.addExpense(
        amount: 2000,
        walletId: dompet.id!,
        categoryId: used.id,
      );
      await expectLater(categoryRepo.delete(used.id!), throwsStateError);
      expect(await categoryRepo.getById(used.id!), isNotNull);
    });

    test('wallet CRUD: buat, ubah metadata tanpa mengubah saldo, hapus hanya jika tanpa transaksi', () async {
      final jago = await walletRepo.create(
        name: 'Bank Jago',
        group: WalletGroup.ewallet,
        colorHex: '#0EA5E9',
      );
      expect(jago.id, isNotNull);
      expect(jago.balance, 0);
      expect(await walletRepo.getAll(), hasLength(7));

      await expectLater(
        walletRepo.create(name: '   ', group: WalletGroup.cash),
        throwsArgumentError,
      );
      await expectLater(
        walletRepo.create(name: 'bank jago', group: WalletGroup.cash),
        throwsArgumentError,
      );

      await setBalance(jago, 250000);
      final funded = (await walletRepo.getById(jago.id!))!;
      final renamed = await walletRepo.update(
        funded.copyWith(name: 'Jago Syariah', balance: 1),
      );
      expect(renamed.name, 'Jago Syariah');
      expect(renamed.balance, 250000); // balance cannot be changed via update
      expect((await walletRepo.getById(jago.id!))!.balance, 250000);

      // A wallet that has transactions cannot be deleted.
      await expectLater(walletRepo.delete(jago.id!), throwsStateError);
      expect(await walletRepo.getById(jago.id!), isNotNull);

      // An unused wallet can be deleted; its quick presets cascade.
      final unused = await walletRepo.create(
        name: 'Tunai Lain',
        group: WalletGroup.cash,
      );
      final preset = await presetRepo.create(
        name: 'Parkir 5k',
        amount: 5000,
        walletId: unused.id!,
      );
      expect(await presetRepo.getById(preset.id!), isNotNull);
      await walletRepo.delete(unused.id!);
      expect(await walletRepo.getById(unused.id!), isNull);
      expect(await presetRepo.getById(preset.id!), isNull);
      expect(await walletRepo.getAll(), hasLength(7));
    });
  });

  group('Filter & rentang tanggal', () {
    test(
      'filter tanggal, dompet, dan tipe pada daftar transaksi serta analitik',
      () async {
        final opening = await txRepo.reconcileWallet(
          dompet.id!,
          500000,
          note: 'Saldo awal',
          createdAt: DateTime(2026, 1, 1, 8),
        );
        expect(opening, isNotNull);
        final jan = DateTime(2026, 1, 10, 9);
        final feb = DateTime(2026, 2, 10, 9);

        await txRepo.addExpense(
          amount: 10000,
          walletId: dompet.id!,
          categoryId: makan.id,
          createdAt: jan,
          note: 'Januari',
        );
        await txRepo.addExpense(
          amount: 20000,
          walletId: dompet.id!,
          categoryId: makan.id,
          createdAt: feb,
          note: 'Februari',
        );
        final transfer = await txRepo.addTransfer(
          amount: 50000,
          walletId: dompet.id!,
          toWalletId: gopay.id!,
          adminFee: 500,
          createdAt: feb,
          note: 'Transfer Februari',
        );

        final all = await txRepo.getAll();
        expect(all.map((t) => t.note).toList(), [
          'Transfer Februari',
          'Februari',
          'Januari',
          'Saldo awal',
        ]);

        final febOnly = await txRepo.getAll(
          from: DateTime(2026, 2, 1),
          to: DateTime(2026, 3, 1),
        );
        expect(febOnly.map((t) => t.note).toList(), [
          'Transfer Februari',
          'Februari',
        ]);

        // `to` is exclusive: entries before Feb 1 exclude February entries.
        final beforeFeb = await txRepo.getAll(to: DateTime(2026, 2, 1));
        expect(beforeFeb.map((t) => t.note).toList(), [
          'Januari',
          'Saldo awal',
        ]);

        // Transfers appear in both the source and destination wallet histories.
        final gopayHistory = await txRepo.getAll(walletId: gopay.id!);
        expect(gopayHistory.map((t) => t.id).toList(), [transfer.id]);
        final dompetFeb = await txRepo.getAll(
          walletId: dompet.id!,
          from: DateTime(2026, 2, 1),
          to: DateTime(2026, 3, 1),
        );
        expect(dompetFeb.map((t) => t.note).toList(), [
          'Transfer Februari',
          'Februari',
        ]);

        expect(
          (await txRepo.getAll(type: TransactionType.transfer))
              .map((t) => t.id),
          [transfer.id],
        );
        expect((await txRepo.getAll(limit: 1)).map((t) => t.note), [
          'Transfer Februari',
        ]);

        final febSnapshot = await txRepo.getAnalytics(
          from: DateTime(2026, 2, 1),
          to: DateTime(2026, 3, 1),
        );
        expect(febSnapshot.totalExpense, 20500); // 20.000 + 500 biaya admin
        expect(febSnapshot.totalIncome, 0);
        expect(febSnapshot.expenseByCategory, hasLength(2));

        final janSnapshot = await txRepo.getAnalytics(
          from: DateTime(2026, 1, 1),
          to: DateTime(2026, 2, 1),
        );
        expect(janSnapshot.totalExpense, 10000);
        expect(
          await txRepo.getTotalExpense(
            from: DateTime(2026, 2, 1),
            to: DateTime(2026, 3, 1),
          ),
          20500,
        );
        expect(await txRepo.getTotalIncome(), 0);
      },
    );
  });
}
