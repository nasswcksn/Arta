import 'dart:convert';
import 'dart:io';

import 'package:arta/core/utils/csv_exporter.dart';
import 'package:arta/data/db/app_database.dart';
import 'package:arta/data/models/models.dart';
import 'package:arta/data/repositories/repositories.dart';
import 'package:arta/data/services/migration_import_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase db;
  late WalletRepository walletRepo;
  late CategoryRepository categoryRepo;
  late TransactionRepository txRepo;
  late MigrationImportService service;

  setUp(() async {
    db = AppDatabase(
      factory: databaseFactoryFfiNoIsolate,
      databasePath: inMemoryDatabasePath,
    );
    walletRepo = WalletRepository(db);
    categoryRepo = CategoryRepository(db);
    txRepo = TransactionRepository(db);
    service = MigrationImportService(db);
  });

  tearDown(() async {
    await db.close();
  });

  Future<ImportPreview> previewOf(String raw) async {
    return service.parseAndPreview(
      raw,
      existingWallets: await walletRepo.getAll(),
      existingCategories: await categoryRepo.getAll(),
      existingTransactions: await txRepo.getAll(),
    );
  }

  Future<Wallet> walletNamed(String name) async {
    final wallets = await walletRepo.getAll();
    return wallets.firstWhere(
      (wallet) => wallet.name.toLowerCase() == name.toLowerCase(),
    );
  }

  Future<Map<String, int>> balances() async {
    final wallets = await walletRepo.getAll();
    return {for (final wallet in wallets) wallet.name: wallet.balance};
  }

  test(
    'JSON dalam pagar markdown multi-tipe, auto-create bank, alias Cash',
    () async {
      const raw = '''
Berikut hasil konversinya:

```json
{
  "format": "arta_import_v1",
  "wallets": [
    {"name": "DOMpet", "group": "cash", "opening_balance": 500000},
    {"name": "BCA", "group": "bank", "opening_balance": 1000000}
  ],
  "categories": [
    {"name": "Makan & Minum", "type": "expense"},
    {"name": "Gaji", "type": "income"}
  ],
  "transactions": [
    {"date": "2026-01-01T12:00:00", "type": "expense", "amount": 25000, "admin_fee": 0, "wallet": "Cash", "category": "Makan & Minum", "note": "Makan siang"},
    {"date": "2026-01-02T09:00:00", "type": "transfer", "amount": 100000, "admin_fee": 2500, "wallet": "BCA", "to_wallet": "Dompet", "note": "Tarik tunai"},
    {"date": "2026-01-03T10:00:00", "type": "reimburse_out", "amount": 50000, "admin_fee": 0, "wallet": "Dompet", "category": "Makan & Minum", "counterparty": "Raka", "reimburse_status": "pending", "note": "Taksi bersama"},
    {"date": "2026-01-04T08:00:00", "type": "income", "amount": 500000, "admin_fee": 0, "wallet": "BCA", "category": "Gaji", "note": "Gaji Januari"}
  ]
}
```
''';

      final preview = await previewOf(raw);
      expect(preview.format, ImportFormat.artaImportJson);
      expect(preview.errors, isEmpty);
      expect(preview.validCount, 4);
      expect(preview.duplicateCount, 0);
      expect(preview.wallets.any((w) => w.name == 'BCA' && w.isNew), isTrue);
      expect(
        preview.wallets.any(
          (w) => w.name == 'BCA' && w.group == WalletGroup.bank,
        ),
        isTrue,
      );
      expect(
        preview.wallets.any(
          (w) =>
              w.name.toLowerCase() == 'cash' || w.name.toLowerCase() == 'tunai',
        ),
        isFalse,
      );
      final dompetDraft = preview.wallets.firstWhere(
        (w) => w.name.toLowerCase() == 'dompet',
      );
      expect(dompetDraft.isNew, isFalse);
      expect(dompetDraft.existingWalletId, isNotNull);
      final makanDraft = preview.categories.firstWhere(
        (c) => c.name == 'Makan & Minum',
      );
      expect(makanDraft.isNew, isTrue);
      expect(makanDraft.type, CategoryType.expense);

      final result = await service.executeImport(
        preview: preview,
        balanceMode: ImportBalanceMode.recalculateFromHistory,
        skipDuplicates: true,
      );
      expect(result.insertedCount, 4);
      expect(result.createdWallets, contains('BCA'));
      expect(result.createdCategories, containsAll(['Makan & Minum', 'Gaji']));
      expect(result.batchId, isNotNull);

      final bca = await walletNamed('BCA');
      expect(bca.group, WalletGroup.bank);
      expect(bca.balance, 1397500); // 1.000.000 - 102.500 + 500.000
      expect((await walletNamed('Dompet')).balance, 525000);
      // 500.000 - 25.000 + 100.000 - 50.000

      final all = await txRepo.getAll();
      expect(all, hasLength(4));
      expect(all.every((tx) => tx.importBatchId == result.batchId), isTrue);
      final reimburse = all.firstWhere(
        (tx) => tx.type == TransactionType.reimburseOut,
      );
      expect(reimburse.reimburseStatus, ReimburseStatus.pending);
      final transfer = all.firstWhere(
        (tx) => tx.type == TransactionType.transfer,
      );
      expect(transfer.adminFee, 2500);
      expect(transfer.toWalletId, (await walletNamed('Dompet')).id);

      // Accounting analytics rules remain intact for imported rows.
      expect(await txRepo.getTotalIncome(), 500000);
      expect(await txRepo.getTotalExpense(), 27500); // 25.000 + admin 2.500
    },
  );

  test('deteksi duplikat melewati baris yang sudah pernah diimpor', () async {
    const raw = '''
{
  "format": "arta_import_v1",
  "wallets": [{"name": "Dompet", "opening_balance": 100000}],
  "transactions": [
    {"date": "2026-02-01T08:00:00", "type": "expense", "amount": 15000, "wallet": "Dompet", "note": "Kopi Pagi"},
    {"date": "2026-02-02T08:00:00", "type": "expense", "amount": 20000, "wallet": "Dompet", "note": "Roti"}
  ]
}
''';
    final first = await previewOf(raw);
    await service.executeImport(
      preview: first,
      balanceMode: ImportBalanceMode.recalculateFromHistory,
    );
    final balanceAfterFirst = await balances();
    expect(await txRepo.getAll(), hasLength(2));

    final second = await previewOf(raw);
    expect(second.duplicateCount, 2);
    final result = await service.executeImport(
      preview: second,
      balanceMode: ImportBalanceMode.recalculateFromHistory,
      skipDuplicates: true,
    );
    expect(result.insertedCount, 0);
    expect(result.skippedDuplicateCount, 2);
    expect(result.batchId, isNull);
    expect(await txRepo.getAll(), hasLength(2));
    expect(await balances(), balanceAfterFirst);

    // Also catches duplicates inside the same file.
    const repeated = '''
{
  "format": "arta_import_v1",
  "transactions": [
    {"date": "2026-03-01", "type": "income", "amount": 10000, "wallet": "Dompet", "note": "Hadiah"},
    {"date": "2026-03-01", "type": "income", "amount": 10000, "wallet": "Dompet", "note": "  hadiah "}
  ]
}
''';
    final repeatedPreview = await previewOf(repeated);
    expect(repeatedPreview.validCount, 2);
    expect(repeatedPreview.duplicateCount, 2);
  });

  test(
    'isolasi baris rusak: baris valid tetap masuk dan error dilaporkan',
    () async {
      const raw = '''
{
  "format": "arta_import_v1",
  "transactions": [
    {"date": "2026-04-01", "type": "expense", "amount": 12000, "wallet": "Dompet", "category": "Makan & Jajan", "note": "Bakso"},
    {"date": "2026-04-02", "type": "expense", "amount": "dua belas ribu", "wallet": "Dompet"},
    {"date": "bukan-tanggal", "type": "expense", "amount": 10000, "wallet": "Dompet"},
    {"date": "2026-04-03", "type": "beli", "amount": 5000, "wallet": "Dompet"},
    {"date": "2026-04-04", "type": "expense", "amount": -5000, "wallet": "Dompet"},
    "baris ngawur"
  ]
}
''';
      final preview = await previewOf(raw);
      expect(preview.validCount, 1);
      expect(preview.errors, hasLength(5));
      expect(preview.transactions.single.note, 'Bakso');
      expect(preview.errors.first.label, contains('Baris'));

      final result = await service.executeImport(
        preview: preview,
        balanceMode: ImportBalanceMode.recalculateFromHistory,
      );
      expect(result.insertedCount, 1);
      expect(result.skippedErrorCount, 5);
      expect(await txRepo.getAll(), hasLength(1));
      expect((await walletNamed('Dompet')).balance, -12000);
    },
  );

  test('dua mode saldo: hitung dari riwayat vs cocokkan saldo akhir', () async {
    const raw = '''
{
  "format": "arta_import_v1",
  "wallets": [
    {"name": "Dompet", "group": "cash", "opening_balance": 100000, "current_balance": 75000}
  ],
  "transactions": [
    {"date": "2026-05-01", "type": "expense", "amount": 20000, "wallet": "Dompet", "note": "Belanja"}
  ]
}
''';

    // Mode 1: opening_balance + replay only.
    final modeOnePreview = await previewOf(raw);
    final modeOne = await service.executeImport(
      preview: modeOnePreview,
      balanceMode: ImportBalanceMode.recalculateFromHistory,
    );
    expect(modeOne.adjustmentCount, 0);
    expect((await walletNamed('Dompet')).balance, 80000);
    expect(await txRepo.getAll(), hasLength(1));

    await service.undoImportBatch();

    // Mode 2: replay, then adjustment to current_balance.
    final modeTwoPreview = await previewOf(raw);
    final modeTwo = await service.executeImport(
      preview: modeTwoPreview,
      balanceMode: ImportBalanceMode.syncToCurrentBalance,
    );
    expect(modeTwo.insertedCount, 1);
    expect(modeTwo.adjustmentCount, 1);
    expect((await walletNamed('Dompet')).balance, 75000);
    final all = await txRepo.getAll();
    expect(all, hasLength(2));
    final adjustment = all.firstWhere(
      (tx) => tx.type == TransactionType.adjustment,
    );
    expect(adjustment.amount, -5000);
    expect(adjustment.importBatchId, modeTwo.batchId);
    expect(adjustment.categoryId, isNull);
    // Adjustment never counts as income or expense.
    expect(await txRepo.getTotalExpense(), 20000);
    expect(await txRepo.getTotalIncome(), 0);

    await service.undoImportBatch();

    // Mode 2 can also take a user-entered final balance override.
    final overridePreview = await previewOf(raw);
    final overrideResult = await service.executeImport(
      preview: overridePreview,
      balanceMode: ImportBalanceMode.syncToCurrentBalance,
      currentBalanceOverrides: const {'Dompet': 70000},
    );
    expect(overrideResult.adjustmentCount, 1);
    expect((await walletNamed('Dompet')).balance, 70000);
    final adjustmentTwo = (await txRepo.getAll()).firstWhere(
      (tx) => tx.type == TransactionType.adjustment,
    );
    expect(adjustmentTwo.amount, -10000);
  });

  test('undoImportBatch memulihkan saldo persis sebelum impor', () async {
    final dompet = await walletNamed('Dompet');
    await txRepo.addExpense(
      amount: 30000,
      walletId: dompet.id!,
      note: 'Transaksi lama',
      createdAt: DateTime(2025, 12, 1, 10),
    );
    final beforeBalances = await balances();
    final beforeTransactions = await txRepo.getAll();
    final beforeWalletCount = (await walletRepo.getAll()).length;
    final beforeCategoryCount = (await categoryRepo.getAll()).length;

    const raw = '''
{
  "format": "arta_import_v1",
  "wallets": [
    {"name": "Dompet", "opening_balance": 400000, "current_balance": 350000},
    {"name": "SeaBank", "group": "bank", "opening_balance": 900000, "current_balance": 880000}
  ],
  "categories": [
    {"name": "Liburan", "type": "expense"}
  ],
  "transactions": [
    {"date": "2026-01-05", "type": "expense", "amount": 45000, "wallet": "Dompet", "category": "Liburan", "note": "Tiket"},
    {"date": "2026-01-06", "type": "transfer", "amount": 20000, "admin_fee": 1000, "wallet": "SeaBank", "to_wallet": "Dompet"},
    {"date": "2026-01-07", "type": "income", "amount": 100000, "wallet": "SeaBank", "note": "Bonus"}
  ]
}
''';
    final preview = await previewOf(raw);
    final result = await service.executeImport(
      preview: preview,
      balanceMode: ImportBalanceMode.syncToCurrentBalance,
    );
    expect(result.insertedCount, 3);
    expect(result.adjustmentCount, 2);
    expect((await walletNamed('SeaBank')).balance, 880000);
    expect((await walletNamed('Dompet')).balance, 350000);
    expect((await walletRepo.getAll()).length, beforeWalletCount + 1);
    expect((await categoryRepo.getAll()).length, beforeCategoryCount + 1);

    final undone = await service.undoImportBatch();
    expect(undone.batchId, result.batchId);
    expect(undone.removedCount, 5); // 3 transaksi + 2 adjustment
    expect(await balances(), beforeBalances);
    expect(await txRepo.getAll(), beforeTransactions);
    expect((await walletRepo.getAll()).length, beforeWalletCount);
    expect((await categoryRepo.getAll()).length, beforeCategoryCount);
    expect(await service.latestBatchId(), isNull);
  });

  test('undo menolak bila saldo berubah setelah impor', () async {
    const raw = '''
{
  "format": "arta_import_v1",
  "transactions": [
    {"date": "2026-06-01", "type": "income", "amount": 100000, "wallet": "Dompet", "note": "Masuk"}
  ]
}
''';
    final preview = await previewOf(raw);
    await service.executeImport(
      preview: preview,
      balanceMode: ImportBalanceMode.recalculateFromHistory,
    );
    final dompet = await walletNamed('Dompet');
    await txRepo.addExpense(
      amount: 25000,
      walletId: dompet.id!,
      note: 'Belanja setelah impor',
    );
    await expectLater(service.undoImportBatch(), throwsA(isA<StateError>()));
    // Batch remains intact after the guarded failure.
    expect((await txRepo.getAll()).length, 2);
    expect(await service.latestBatchId(), isNotNull);
  });

  test(
    'CSV hasil ekspor Arta dapat dipratinjau dan dideteksi duplikatnya',
    () async {
      final dompet = await walletNamed('Dompet');
      final categories = await categoryRepo.getAll();
      final makan = categories.firstWhere((c) => c.name == 'Makan & Jajan');
      await txRepo.addExpense(
        amount: 25000,
        walletId: dompet.id!,
        categoryId: makan.id!,
        note: 'Nasi goreng, "pedas"',
        createdAt: DateTime(2026, 7, 1, 12, 30, 5),
      );
      final wallets = await walletRepo.getAll();
      final csv = transactionsToCsv(
        transactions: await txRepo.getAll(),
        wallets: wallets,
        categories: categories,
      );

      final preview = await previewOf('\uFEFF$csv');
      expect(preview.format, ImportFormat.artaCsv);
      expect(preview.validCount, 1);
      expect(preview.duplicateCount, 1);
      expect(preview.transactions.single.note, 'Nasi goreng, "pedas"');

      // A CSV row with a malformed amount is isolated, not fatal.
      final csvWithError =
          '${backupCsvHeader.join(',')}\r\n'
          '2026-07-02 10:00:00,expense,Dompet,,Makan & Jajan,abc,0,Kopi,\r\n'
          '2026-07-03 10:00:00,expense,Dompet,,Makan & Jajan,15000,0,Teh,\r\n';
      final previewTwo = await previewOf(csvWithError);
      expect(previewTwo.validCount, 1);
      expect(previewTwo.errors, hasLength(1));
      expect(previewTwo.transactions.single.note, 'Teh');

      final result = await service.executeImport(
        preview: previewTwo,
        balanceMode: ImportBalanceMode.recalculateFromHistory,
      );
      expect(result.insertedCount, 1);
      expect(result.skippedErrorCount, 1);
      expect((await walletNamed('Dompet')).balance, -40000);
    },
  );

  test(
    'wallets dan categories dapat dipetakan ke data yang sudah ada',
    () async {
      final dompet = await walletNamed('Dompet');
      final categories = await categoryRepo.getAll();
      final transport = categories.firstWhere((c) => c.name == 'Transportasi');

      const raw = '''
{
  "format": "arta_import_v1",
  "wallets": [{"name": "Rekening Lama", "group": "bank", "opening_balance": 500000}],
  "transactions": [
    {"date": "2026-08-01", "type": "expense", "amount": 30000, "wallet": "Rekening Lama", "category": "Ongkos Jalan", "note": "Bensin"}
  ]
}
''';
      final preview = await previewOf(raw);
      final draftWallet = preview.wallets.firstWhere(
        (w) => w.name == 'Rekening Lama',
      );
      expect(draftWallet.isNew, isTrue);
      final categoryKey = importCategoryKey(
        CategoryType.expense,
        'Ongkos Jalan',
      );
      final result = await service.executeImport(
        preview: preview,
        balanceMode: ImportBalanceMode.recalculateFromHistory,
        walletTargets: {'Rekening Lama': dompet.id},
        categoryTargets: {categoryKey: transport.id},
      );
      expect(result.createdWallets, isEmpty);
      expect(result.createdCategories, isEmpty);
      expect((await walletRepo.getAll()).length, 6);
      expect((await categoryRepo.getAll()).length, categories.length);
      final imported = (await txRepo.getAll()).single;
      expect(imported.walletId, dompet.id);
      expect(imported.categoryId, transport.id);
      expect(imported.importFingerprint, isNotNull);
      expect(
        jsonDecode(jsonEncode(imported.toMap()))['import_batch_id'],
        result.batchId,
      );
    },
  );

  test(
    'upgrade skema v2 ke v3 mempertahankan data dan mengizinkan bank',
    () async {
      final dir = await Directory.systemTemp.createTemp('arta_mig_v3_');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}${Platform.pathSeparator}arta.db';

      final legacy = await databaseFactoryFfiNoIsolate.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 2,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE wallets (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL,
                group_name TEXT NOT NULL CHECK (group_name IN ('cash', 'ewallet')),
                balance INTEGER NOT NULL DEFAULT 0,
                color_hex TEXT NOT NULL DEFAULT '#148F64',
                icon_key TEXT NOT NULL DEFAULT 'wallet',
                sort_order INTEGER NOT NULL DEFAULT 0,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
              )
            ''');
            await db.execute('''
              CREATE TABLE categories (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL,
                type TEXT NOT NULL CHECK (type IN ('expense', 'income')),
                icon_key TEXT NOT NULL DEFAULT 'category',
                sort_order INTEGER NOT NULL DEFAULT 0,
                system_key TEXT UNIQUE,
                UNIQUE (name, type)
              )
            ''');
            await db.execute('''
              CREATE TABLE transactions (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                type TEXT NOT NULL CHECK (type IN (
                  'expense', 'income', 'transfer',
                  'reimburse_out', 'reimburse_in', 'adjustment'
                )),
                amount INTEGER NOT NULL,
                admin_fee INTEGER NOT NULL DEFAULT 0 CHECK (admin_fee >= 0),
                wallet_id INTEGER NOT NULL REFERENCES wallets(id) ON DELETE RESTRICT,
                to_wallet_id INTEGER REFERENCES wallets(id) ON DELETE RESTRICT,
                category_id INTEGER REFERENCES categories(id) ON DELETE RESTRICT,
                note TEXT,
                counterparty TEXT,
                reimburse_status TEXT CHECK (
                  reimburse_status IS NULL OR reimburse_status IN ('pending', 'settled')
                ),
                linked_transaction_id INTEGER REFERENCES transactions(id) ON DELETE SET NULL,
                created_at TEXT NOT NULL,
                CHECK (type = 'adjustment' OR amount > 0),
                CHECK (type <> 'adjustment' OR amount <> 0),
                CHECK (type <> 'transfer' OR (to_wallet_id IS NOT NULL AND to_wallet_id <> wallet_id))
              )
            ''');
            await db.execute('''
              CREATE TABLE quick_presets (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL,
                amount INTEGER NOT NULL CHECK (amount > 0),
                wallet_id INTEGER NOT NULL REFERENCES wallets(id) ON DELETE CASCADE,
                category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL,
                sort_order INTEGER NOT NULL DEFAULT 0
              )
            ''');
            await db.execute('''
              CREATE TABLE settings (
                key TEXT PRIMARY KEY,
                value TEXT NOT NULL
              )
            ''');
            await db.execute(
              'CREATE INDEX idx_transactions_created_at ON transactions(created_at)',
            );
            await db.insert('wallets', {
              'id': 1,
              'name': 'Dompet',
              'group_name': 'cash',
              'balance': 50000,
              'created_at': '2025-01-01T00:00:00.000Z',
              'updated_at': '2025-01-01T00:00:00.000Z',
            });
            await db.insert('categories', {
              'id': 1,
              'name': 'Makan & Jajan',
              'type': 'expense',
            });
            await db.insert('transactions', {
              'id': 1,
              'type': 'expense',
              'amount': 20000,
              'wallet_id': 1,
              'category_id': 1,
              'note': 'Lama',
              'created_at': '2025-01-02T00:00:00.000Z',
            });
            await db.insert('quick_presets', {
              'id': 1,
              'name': 'Makan siang',
              'amount': 20000,
              'wallet_id': 1,
              'category_id': 1,
            });
          },
        ),
      );
      await legacy.close();

      final migratedDb = AppDatabase(
        factory: databaseFactoryFfiNoIsolate,
        databasePath: path,
      );
      addTearDown(migratedDb.close);
      final db = await migratedDb.database;

      final versionRow = await db.rawQuery('PRAGMA user_version');
      expect(versionRow.first.values.first, 3);
      final fkRow = await db.rawQuery('PRAGMA foreign_keys');
      expect(fkRow.first.values.first, 1);
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      expect(
        tables.map((row) => row['name']),
        containsAll([
          'wallets',
          'categories',
          'transactions',
          'import_batches',
        ]),
      );

      final migratedWalletRepo = WalletRepository(migratedDb);
      final migratedTxRepo = TransactionRepository(migratedDb);

      final migratedWallets = await migratedWalletRepo.getAll();
      expect(migratedWallets, hasLength(1));
      expect(migratedWallets.single.name, 'Dompet');
      expect(migratedWallets.single.balance, 50000);
      expect(migratedWallets.single.group, WalletGroup.cash);

      final migratedTxs = await migratedTxRepo.getAll();
      expect(migratedTxs, hasLength(1));
      expect(migratedTxs.single.note, 'Lama');
      expect(migratedTxs.single.importBatchId, isNull);
      expect(migratedTxs.single.importFingerprint, isNull);

      // The rebuilt wallets table accepts the new bank group.
      final bank = await migratedWalletRepo.create(
        name: 'BCA',
        group: WalletGroup.bank,
      );
      expect(bank.group, WalletGroup.bank);
      expect(bank.id, greaterThan(1));

      // Foreign keys are enforced again after the migration.
      await expectLater(
        db.insert('transactions', {
          'type': 'expense',
          'amount': 1000,
          'wallet_id': 9999,
          'created_at': '2025-02-01T00:00:00.000Z',
        }),
        throwsA(isA<DatabaseException>()),
      );
    },
  );
}
