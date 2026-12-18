import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../db/database_schema.dart';
import '../db/db_timestamp.dart';
import '../models/category.dart';
import '../models/transaction_item.dart';
import '../models/wallet.dart';

/// Ready-to-copy Indonesian prompt that asks an AI chat to convert any
/// financial notes into the `arta_import_v1` JSON schema below.
///
/// The same prompt is documented in `README.md`.
const String artaImportAiPrompt = '''
Kamu adalah asisten konversi data keuangan pribadi.
Ubah catatan keuangan berikut menjadi JSON valid dengan format "arta_import_v1".

Aturan:
- Keluarkan HANYA JSON valid (boleh dibungkus ```json ... ```), tanpa penjelasan lain.
- Semua nominal adalah bilangan bulat Rupiah tanpa titik/koma/desimal, contoh 25000.
- Tanggal memakai ISO 8601: YYYY-MM-DD atau YYYY-MM-DDTHH:MM:SS.
- Tipe transaksi: expense, income, transfer, reimburse_out, reimburse_in, adjustment.
- expense = pengeluaran, income = pemasukan, transfer = pindah antar dompet.
- transfer wajib memiliki to_wallet dan tidak memakai category.
- admin_fee berisi biaya admin (0 jika tidak ada); hanya untuk expense, transfer, reimburse_out.
- reimburse_out wajib memiliki counterparty dan reimburse_status ("pending" atau "settled"); amount tidak dihitung sebagai pengeluaran.
- reimburse_in hanya untuk penerimaan penggantian reimburse (amount positif, admin_fee 0).
- adjustment hanya untuk penyesuaian saldo (amount boleh negatif, admin_fee 0, tanpa category).
- Kategori pemasukan memakai type "income"; kategori pengeluaran memakai type "expense".
- Nama dompet "Cash" atau "Tunai" boleh dipetakan ke "Dompet".
- wallets, categories, opening_balance, current_balance, dan ai_warnings bersifat opsional.
- opening_balance = saldo sebelum transaksi pertama; current_balance = saldo nyata saat ini.
- Jika ada data yang meragukan, tetap sertakan transaksi yang jelas dan catat asumsinya di ai_warnings.

Contoh skema:
{
  "format": "arta_import_v1",
  "wallets": [
    {"name": "Dompet", "group": "cash", "opening_balance": 500000, "current_balance": 750000},
    {"name": "BCA", "group": "bank", "opening_balance": 2000000, "current_balance": 1850000}
  ],
  "categories": [
    {"name": "Makan & Minum", "type": "expense"},
    {"name": "Gaji", "type": "income"}
  ],
  "transactions": [
    {"date": "2025-01-05T12:30:00", "type": "expense", "amount": 25000, "admin_fee": 0, "wallet": "Dompet", "category": "Makan & Minum", "note": "Makan siang"},
    {"date": "2025-01-06T09:00:00", "type": "transfer", "amount": 100000, "admin_fee": 2500, "wallet": "BCA", "to_wallet": "Dompet", "note": "Tarik tunai"},
    {"date": "2025-01-07T10:00:00", "type": "reimburse_out", "amount": 50000, "admin_fee": 0, "wallet": "Dompet", "category": "Transportasi", "counterparty": "Raka", "reimburse_status": "pending", "note": "Taksi bersama"},
    {"date": "2025-01-10T08:00:00", "type": "income", "amount": 5000000, "admin_fee": 0, "wallet": "BCA", "category": "Gaji", "note": "Gaji Januari"}
  ],
  "ai_warnings": ["Contoh: satu baris tidak mencantumkan tahun sehingga diasumsikan 2025."]
}

Data yang perlu dikonversi:
"""
<tempel catatan keuanganmu di sini>
"""
''';

/// Supported file formats for the universal migration engine.
enum ImportFormat { artaImportJson, artaCsv }

/// How imported rows affect wallet balances.
enum ImportBalanceMode {
  /// Apply optional `opening_balance` and replay transactions chronologically.
  recalculateFromHistory,

  /// Replay transactions, then insert a final adjustment per wallet so the
  /// recorded balance matches `current_balance` from the import or user.
  syncToCurrentBalance,
}

extension ImportBalanceModeLabel on ImportBalanceMode {
  String get label => switch (this) {
    ImportBalanceMode.recalculateFromHistory => 'Hitung dari Riwayat',
    ImportBalanceMode.syncToCurrentBalance => 'Cocokkan Saldo Fisik Akhir',
  };

  String get description => switch (this) {
    ImportBalanceMode.recalculateFromHistory =>
      'Saldo dompet dihitung dari saldo awal (opsional) ditambah seluruh '
          'transaksi yang diimpor.',
    ImportBalanceMode.syncToCurrentBalance =>
      'Riwayat tetap diimpor, lalu selisihnya dicatat sebagai satu transaksi '
          'penyesuaian agar saldo akhir sama dengan saldo nyata.',
  };
}

String importCategoryKey(CategoryType type, String name) =>
    '${type.name}:${name.trim().toLowerCase()}';

/// A wallet referenced or declared by the import file.
class ImportWalletDraft {
  const ImportWalletDraft({
    required this.name,
    required this.group,
    this.openingBalance,
    this.currentBalance,
    this.existingWalletId,
  });

  final String name;
  final WalletGroup group;
  final int? openingBalance;
  final int? currentBalance;
  final int? existingWalletId;

  bool get isNew => existingWalletId == null;
}

/// A category referenced or declared by the import file.
class ImportCategoryDraft {
  const ImportCategoryDraft({
    required this.name,
    required this.type,
    this.existingCategoryId,
  });

  final String name;
  final CategoryType type;
  final int? existingCategoryId;

  bool get isNew => existingCategoryId == null;
}

/// One validated transaction row ready to be imported.
class ImportTransactionDraft {
  const ImportTransactionDraft({
    required this.rowNumber,
    required this.date,
    required this.type,
    required this.amount,
    required this.adminFee,
    required this.walletName,
    this.toWalletName,
    this.categoryName,
    this.note,
    this.counterparty,
    this.reimburseStatus,
    required this.fingerprint,
  });

  final int rowNumber;
  final DateTime date;
  final TransactionType type;
  final int amount;
  final int adminFee;
  final String walletName;
  final String? toWalletName;
  final String? categoryName;
  final String? note;
  final String? counterparty;
  final ReimburseStatus? reimburseStatus;
  final String fingerprint;
}

/// A malformed row that was isolated instead of failing the whole import.
class ImportRowError {
  const ImportRowError({this.rowNumber, required this.message});

  final int? rowNumber;
  final String message;

  String get label =>
      rowNumber == null ? message : 'Baris $rowNumber: $message';
}

/// Dry-run result returned by [MigrationImportService.parseAndPreview].
class ImportPreview {
  const ImportPreview({
    required this.format,
    required this.transactions,
    required this.wallets,
    required this.categories,
    required this.errors,
    required this.duplicateFingerprints,
    required this.aiWarnings,
  });

  final ImportFormat format;
  final List<ImportTransactionDraft> transactions;
  final List<ImportWalletDraft> wallets;
  final List<ImportCategoryDraft> categories;
  final List<ImportRowError> errors;

  /// Fingerprints (existing DB rows or earlier rows in this file) that look
  /// like duplicates of a preview transaction.
  final Set<String> duplicateFingerprints;
  final List<String> aiWarnings;

  int get validCount => transactions.length;
  int get errorCount => errors.length;

  int get duplicateCount => transactions
      .where((tx) => duplicateFingerprints.contains(tx.fingerprint))
      .length;

  int get uniqueCount => validCount - duplicateCount;

  DateTime? get earliest {
    if (transactions.isEmpty) return null;
    var value = transactions.first.date;
    for (final tx in transactions) {
      if (tx.date.isBefore(value)) value = tx.date;
    }
    return value;
  }

  DateTime? get latest {
    if (transactions.isEmpty) return null;
    var value = transactions.first.date;
    for (final tx in transactions) {
      if (tx.date.isAfter(value)) value = tx.date;
    }
    return value;
  }

  List<ImportWalletDraft> get newWallets =>
      wallets.where((wallet) => wallet.isNew).toList(growable: false);

  List<ImportCategoryDraft> get newCategories =>
      categories.where((category) => category.isNew).toList(growable: false);

  bool get hasWarnings => aiWarnings.isNotEmpty;
}

/// Summary of one atomic import execution.
class ImportResult {
  const ImportResult({
    required this.batchId,
    required this.insertedCount,
    required this.skippedDuplicateCount,
    required this.createdWalletCount,
    required this.createdCategoryCount,
    required this.adjustmentCount,
    required this.createdWallets,
    required this.createdCategories,
    required this.skippedErrorCount,
  });

  final String? batchId;
  final int insertedCount;
  final int skippedDuplicateCount;
  final int createdWalletCount;
  final int createdCategoryCount;
  final int adjustmentCount;
  final List<String> createdWallets;
  final List<String> createdCategories;
  final int skippedErrorCount;

  bool get didWrite => insertedCount > 0;
}

/// Summary of an undone import batch.
class UndoImportResult {
  const UndoImportResult({required this.batchId, required this.removedCount});

  final String batchId;
  final int removedCount;
}

/// Deterministic duplicate-detection fingerprint.
///
/// Uses date, type, integer amount, admin fee, wallet name, and normalized
/// note — exactly the fields Arta stores as `import_fingerprint`.
String computeImportFingerprint({
  required DateTime date,
  required TransactionType type,
  required int amount,
  required int adminFee,
  required String walletName,
  String? note,
}) {
  final normalizedNote = (note ?? '').trim().toLowerCase().replaceAll(
    RegExp(r'\s+'),
    ' ',
  );
  final wallet = walletName.trim().toLowerCase();
  // Second precision keeps JSON and Arta CSV exports comparable.
  final stamp = toDbTimestamp(date).substring(0, 19);
  return '$stamp|${type.dbValue}|$amount|$adminFee|$wallet|$normalizedNote';
}

/// Universal historical data migration engine.
///
/// Accepts `arta_import_v1` JSON (including responses copied from an AI chat
/// with markdown fences) and Arta's own backup CSV. Parsing and validation are
/// side-effect free; [executeImport] writes everything inside a single SQLite
/// transaction and tags rows with a shared batch id for [undoImportBatch].
class MigrationImportService {
  MigrationImportService(this._db);

  final AppDatabase _db;

  // ---------------------------------------------------------------------------
  // Dry-run parser
  // ---------------------------------------------------------------------------

  Future<ImportPreview> parseAndPreview(
    String raw, {
    required List<Wallet> existingWallets,
    required List<Category> existingCategories,
    required List<TransactionItem> existingTransactions,
  }) async {
    final text = _stripBom(raw).trim();
    if (text.isEmpty) {
      throw const FormatException('Data impor kosong.');
    }

    final builder = _PreviewBuilder(
      wallets: existingWallets,
      categories: existingCategories,
      transactions: existingTransactions,
    );

    final unfenced = _stripMarkdownFence(text).trim();
    final looksLikeJson = unfenced.startsWith('{') || unfenced.startsWith('[');
    if (looksLikeJson) {
      return builder.buildJson(unfenced);
    }
    return builder.buildCsv(text);
  }

  // ---------------------------------------------------------------------------
  // Atomic execution
  // ---------------------------------------------------------------------------

  Future<ImportResult> executeImport({
    required ImportPreview preview,
    required ImportBalanceMode balanceMode,
    Map<String, int?> walletTargets = const {},
    Map<String, int?> categoryTargets = const {},
    Map<String, int?> currentBalanceOverrides = const {},
    bool skipDuplicates = true,
  }) {
    return _db.transaction((txn) async {
      final existingWallets = await _loadWallets(txn);
      final existingCategories = await _loadCategories(txn);
      final existingTransactions = await _loadTransactions(txn);
      final preBalances = <int, int>{
        for (final wallet in existingWallets)
          if (wallet.id != null) wallet.id!: wallet.balance,
      };

      final existingFingerprints = _existingFingerprints(
        existingTransactions,
        existingWallets,
      );
      final rowsToInsert =
          <ImportTransactionDraft>[
            for (final row in preview.transactions)
              if (!(skipDuplicates &&
                  (preview.duplicateFingerprints.contains(row.fingerprint) ||
                      existingFingerprints.contains(row.fingerprint))))
                row,
          ]..sort((a, b) {
            final byDate = a.date.compareTo(b.date);
            if (byDate != 0) return byDate;
            return a.rowNumber.compareTo(b.rowNumber);
          });

      final skippedDuplicates = skipDuplicates
          ? preview.transactions.length - rowsToInsert.length
          : 0;

      // Nothing new to write: leave wallets/categories untouched so re-importing
      // the same file cannot reset balances.
      if (rowsToInsert.isEmpty) {
        return ImportResult(
          batchId: null,
          insertedCount: 0,
          skippedDuplicateCount: skippedDuplicates,
          createdWalletCount: 0,
          createdCategoryCount: 0,
          adjustmentCount: 0,
          createdWallets: const [],
          createdCategories: const [],
          skippedErrorCount: preview.errorCount,
        );
      }

      final walletsByLower = <String, Wallet>{
        for (final wallet in existingWallets) wallet.name.toLowerCase(): wallet,
      };
      final walletIdBySource = <String, int>{};
      final createdWallets = <String>[];
      final createdWalletIds = <int>[];
      final createdCategoryIds = <int>[];
      final touchedWalletIds = <int>{};
      final now = truncateToMillis(DateTime.now());
      final nowDb = toDbTimestamp(now);

      Future<int> resolveWallet(ImportWalletDraft draft) async {
        final key = draft.name.trim().toLowerCase();
        final mapped = walletTargets[draft.name];
        if (mapped != null) {
          final found = existingWallets.where((w) => w.id == mapped);
          if (found.isEmpty) {
            throw StateError(
              'Dompet tujuan mapping "${draft.name}" tidak ada.',
            );
          }
          return found.first.id!;
        }
        final existing = existingWallets.where(
          (w) => w.name.toLowerCase() == key,
        );
        if (existing.isNotEmpty) return existing.first.id!;
        final created = await _createWallet(
          txn,
          name: draft.name,
          group: draft.group,
          nowDb: nowDb,
        );
        createdWallets.add(draft.name);
        createdWalletIds.add(created.id!);
        existingWallets.add(created);
        walletsByLower[key] = created;
        return created.id!;
      }

      for (final draft in preview.wallets) {
        final id = await resolveWallet(draft);
        walletIdBySource[draft.name.toLowerCase()] = id;
      }

      // Any wallet referenced by a row but missing from the plan (defensive).
      for (final row in rowsToInsert) {
        if (!walletIdBySource.containsKey(row.walletName.toLowerCase())) {
          final draft = preview.wallets.firstWhere(
            (w) => w.name.toLowerCase() == row.walletName.toLowerCase(),
            orElse: () => ImportWalletDraft(
              name: row.walletName,
              group: _inferWalletGroup(row.walletName),
            ),
          );
          walletIdBySource[row.walletName.toLowerCase()] = await resolveWallet(
            draft,
          );
        }
        final to = row.toWalletName;
        if (to != null && !walletIdBySource.containsKey(to.toLowerCase())) {
          final draft = preview.wallets.firstWhere(
            (w) => w.name.toLowerCase() == to.toLowerCase(),
            orElse: () =>
                ImportWalletDraft(name: to, group: _inferWalletGroup(to)),
          );
          walletIdBySource[to.toLowerCase()] = await resolveWallet(draft);
        }
      }

      final categoryIdByKey = <String, int>{};
      final createdCategories = <String>[];
      for (final draft in preview.categories) {
        final key = importCategoryKey(draft.type, draft.name);
        final mapped = categoryTargets[key] ?? categoryTargets[draft.name];
        if (mapped != null) {
          final found = existingCategories.where((c) => c.id == mapped);
          if (found.isEmpty) {
            throw StateError(
              'Kategori tujuan mapping "${draft.name}" tidak ada.',
            );
          }
          if (found.first.type != draft.type) {
            throw ArgumentError(
              'Kategori "${found.first.name}" tidak sesuai tipe '
              '${draft.type.label.toLowerCase()}.',
            );
          }
          categoryIdByKey[key] = mapped;
          continue;
        }
        final existing = existingCategories.where(
          (c) =>
              c.type == draft.type &&
              c.name.toLowerCase() == draft.name.trim().toLowerCase(),
        );
        if (existing.isNotEmpty) {
          categoryIdByKey[key] = existing.first.id!;
          continue;
        }
        final created = await _createCategory(
          txn,
          name: draft.name,
          type: draft.type,
        );
        createdCategories.add(draft.name);
        createdCategoryIds.add(created.id!);
        existingCategories.add(created);
        categoryIdByKey[key] = created.id!;
      }

      // Opening balances are applied before replaying rows in both modes.
      for (final draft in preview.wallets) {
        final opening = draft.openingBalance;
        if (opening == null) continue;
        final walletId = walletIdBySource[draft.name.toLowerCase()];
        if (walletId == null) continue;
        touchedWalletIds.add(walletId);
        await txn.update(
          DatabaseSchema.walletsTable,
          {'balance': opening, 'updated_at': nowDb},
          where: 'id = ?',
          whereArgs: [walletId],
        );
      }

      final batchId = 'arta-${now.microsecondsSinceEpoch}';
      for (final row in rowsToInsert) {
        final walletId = walletIdBySource[row.walletName.toLowerCase()]!;
        final toWalletId = row.toWalletName == null
            ? null
            : walletIdBySource[row.toWalletName!.toLowerCase()]!;
        final categoryId = _categoryIdForRow(row, categoryIdByKey);
        touchedWalletIds.add(walletId);
        if (toWalletId != null) touchedWalletIds.add(toWalletId);

        await _applyTransactionDelta(
          txn,
          type: row.type,
          amount: row.amount,
          adminFee: row.adminFee,
          walletId: walletId,
          toWalletId: toWalletId,
          direction: 1,
          nowDb: nowDb,
        );

        await txn.insert(DatabaseSchema.transactionsTable, {
          'type': row.type.dbValue,
          'amount': row.amount,
          'admin_fee': row.adminFee,
          'wallet_id': walletId,
          'to_wallet_id': toWalletId,
          'category_id': categoryId,
          'note': row.note,
          'counterparty': row.counterparty,
          'reimburse_status': row.reimburseStatus?.name,
          'linked_transaction_id': null,
          'import_batch_id': batchId,
          'import_fingerprint': row.fingerprint,
          'created_at': toDbTimestamp(row.date),
        });
      }

      var adjustmentCount = 0;
      if (balanceMode == ImportBalanceMode.syncToCurrentBalance) {
        for (final draft in preview.wallets) {
          final target = currentBalanceOverrides.containsKey(draft.name)
              ? currentBalanceOverrides[draft.name]
              : draft.currentBalance;
          if (target == null) continue;
          if (target < 0) {
            throw ArgumentError(
              'Saldo akhir ${draft.name} tidak boleh negatif.',
            );
          }
          final walletId = walletIdBySource[draft.name.toLowerCase()];
          if (walletId == null) continue;
          final current = await _walletBalance(txn, walletId);
          final diff = target - current;
          if (diff == 0) continue;
          touchedWalletIds.add(walletId);

          await _applyTransactionDelta(
            txn,
            type: TransactionType.adjustment,
            amount: diff,
            adminFee: 0,
            walletId: walletId,
            toWalletId: null,
            direction: 1,
            nowDb: nowDb,
          );
          final adjustmentDate = truncateToMillis(DateTime.now());
          final note = 'Penyesuaian saldo akhir impor';
          await txn.insert(DatabaseSchema.transactionsTable, {
            'type': TransactionType.adjustment.dbValue,
            'amount': diff,
            'admin_fee': 0,
            'wallet_id': walletId,
            'to_wallet_id': null,
            'category_id': null,
            'note': note,
            'counterparty': null,
            'reimburse_status': null,
            'linked_transaction_id': null,
            'import_batch_id': batchId,
            'import_fingerprint': computeImportFingerprint(
              date: adjustmentDate,
              type: TransactionType.adjustment,
              amount: diff,
              adminFee: 0,
              walletName: draft.name,
              note: note,
            ),
            'created_at': toDbTimestamp(adjustmentDate),
          });
          adjustmentCount += 1;
        }
      }

      touchedWalletIds.addAll(createdWalletIds);
      final preTouched = <String, int>{
        for (final id in touchedWalletIds)
          if (preBalances.containsKey(id)) '$id': preBalances[id]!,
      };
      final postBalances = <String, int>{
        for (final id in touchedWalletIds) '$id': await _walletBalance(txn, id),
      };
      await txn.insert(DatabaseSchema.importBatchesTable, {
        'batch_id': batchId,
        'pre_balances': jsonEncode(preTouched),
        'post_balances': jsonEncode(postBalances),
        'created_wallet_ids': jsonEncode(createdWalletIds),
        'created_category_ids': jsonEncode(createdCategoryIds),
        'created_at': nowDb,
      });

      return ImportResult(
        batchId: batchId,
        insertedCount: rowsToInsert.length,
        skippedDuplicateCount: skippedDuplicates,
        createdWalletCount: createdWallets.length,
        createdCategoryCount: createdCategories.length,
        adjustmentCount: adjustmentCount,
        createdWallets: List.unmodifiable(createdWallets),
        createdCategories: List.unmodifiable(createdCategories),
        skippedErrorCount: preview.errorCount,
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Undo latest batch
  // ---------------------------------------------------------------------------

  /// Returns the most recently inserted import batch id, if any.
  Future<String?> latestBatchId() async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT import_batch_id FROM ${DatabaseSchema.transactionsTable} '
      'WHERE import_batch_id IS NOT NULL '
      'ORDER BY id DESC LIMIT 1',
    );
    if (rows.isEmpty) return null;
    return rows.first['import_batch_id'] as String?;
  }

  /// Reverses balance effects and deletes every row of the latest import batch
  /// (or [batchId]) atomically.
  Future<UndoImportResult> undoImportBatch({String? batchId}) {
    return _db.transaction((txn) async {
      var targetBatch = batchId;
      if (targetBatch == null) {
        final rows = await txn.rawQuery(
          'SELECT import_batch_id FROM ${DatabaseSchema.transactionsTable} '
          'WHERE import_batch_id IS NOT NULL '
          'ORDER BY id DESC LIMIT 1',
        );
        if (rows.isEmpty) {
          throw StateError('Tidak ada impor yang dapat dibatalkan.');
        }
        targetBatch = rows.first['import_batch_id'] as String?;
      }
      if (targetBatch == null) {
        throw StateError('Tidak ada impor yang dapat dibatalkan.');
      }

      final rows = await txn.query(
        DatabaseSchema.transactionsTable,
        where: 'import_batch_id = ?',
        whereArgs: [targetBatch],
        orderBy: 'id DESC',
      );
      if (rows.isEmpty) {
        throw StateError('Batch impor tidak ditemukan.');
      }

      // If an imported reimburse_out was settled later outside this batch,
      // deleting it would orphan the linked reimburse_in. Refuse cleanly.
      final externalLinks = await txn.rawQuery(
        'SELECT COUNT(*) AS count FROM ${DatabaseSchema.transactionsTable} '
        'WHERE linked_transaction_id IN ('
        '  SELECT id FROM ${DatabaseSchema.transactionsTable} '
        '  WHERE import_batch_id = ?'
        ') AND (import_batch_id IS NULL OR import_batch_id <> ?)',
        [targetBatch, targetBatch],
      );
      if ((externalLinks.first['count'] as int? ?? 0) > 0) {
        throw StateError(
          'Impor terakhir tidak dapat dibatalkan karena ada reimburse yang '
          'sudah diselesaikan setelah impor.',
        );
      }

      final transactions = rows.map(TransactionItem.fromMap).toList();
      final nowDb = toDbTimestamp(truncateToMillis(DateTime.now()));

      final metaRows = await txn.query(
        DatabaseSchema.importBatchesTable,
        where: 'batch_id = ?',
        whereArgs: [targetBatch],
        limit: 1,
      );
      final meta = metaRows.isEmpty ? null : metaRows.first;

      if (meta != null) {
        final post = _decodeBalanceMap(meta['post_balances'] as String?);
        for (final entry in post.entries) {
          final walletId = int.tryParse(entry.key);
          if (walletId == null) continue;
          final rows = await txn.query(
            DatabaseSchema.walletsTable,
            columns: ['balance'],
            where: 'id = ?',
            whereArgs: [walletId],
            limit: 1,
          );
          if (rows.isEmpty) {
            throw StateError(
              'Impor tidak dapat dibatalkan karena dompet sudah dihapus.',
            );
          }
          final current = rows.first['balance'] as int? ?? 0;
          if (current != entry.value) {
            throw StateError(
              'Impor tidak dapat dibatalkan karena saldo dompet sudah '
              'berubah setelah impor.',
            );
          }
        }
      } else {
        for (final tx in transactions) {
          await _applyTransactionDelta(
            txn,
            type: tx.type,
            amount: tx.amount,
            adminFee: tx.adminFee,
            walletId: tx.walletId,
            toWalletId: tx.toWalletId,
            direction: -1,
            nowDb: nowDb,
          );
        }
      }

      // Delete linked `reimburse_in` rows before their originals.
      final ordered = [...transactions]
        ..sort((a, b) {
          final aPriority = a.type == TransactionType.reimburseIn ? 0 : 1;
          final bPriority = b.type == TransactionType.reimburseIn ? 0 : 1;
          return aPriority.compareTo(bPriority);
        });
      for (final tx in ordered) {
        final id = tx.id;
        if (id == null) continue;
        await txn.delete(
          DatabaseSchema.transactionsTable,
          where: 'id = ?',
          whereArgs: [id],
        );
      }

      if (meta != null) {
        final pre = _decodeBalanceMap(meta['pre_balances'] as String?);
        for (final entry in pre.entries) {
          final walletId = int.tryParse(entry.key);
          if (walletId == null) continue;
          await txn.update(
            DatabaseSchema.walletsTable,
            {'balance': entry.value, 'updated_at': nowDb},
            where: 'id = ?',
            whereArgs: [walletId],
          );
        }
        await _deleteUnusedCreatedRows(
          txn,
          meta['created_wallet_ids'] as String?,
          meta['created_category_ids'] as String?,
        );
        await txn.delete(
          DatabaseSchema.importBatchesTable,
          where: 'batch_id = ?',
          whereArgs: [targetBatch],
        );
      }

      return UndoImportResult(
        batchId: targetBatch,
        removedCount: transactions.length,
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Internal DB helpers
  // ---------------------------------------------------------------------------

  Future<List<Wallet>> _loadWallets(DatabaseExecutor txn) async {
    final rows = await txn.query(
      DatabaseSchema.walletsTable,
      orderBy: 'sort_order ASC, id ASC',
    );
    return rows.map(Wallet.fromMap).toList();
  }

  Future<List<Category>> _loadCategories(DatabaseExecutor txn) async {
    final rows = await txn.query(DatabaseSchema.categoriesTable);
    return rows.map(Category.fromMap).toList();
  }

  Future<List<TransactionItem>> _loadTransactions(DatabaseExecutor txn) async {
    final rows = await txn.query(DatabaseSchema.transactionsTable);
    return rows.map(TransactionItem.fromMap).toList();
  }

  Map<String, int> _decodeBalanceMap(String? raw) {
    if (raw == null || raw.isEmpty) return const {};
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return const {};
    return {
      for (final entry in decoded.entries)
        entry.key.toString(): (entry.value as num).toInt(),
    };
  }

  Future<void> _deleteUnusedCreatedRows(
    Transaction txn,
    String? createdWalletIds,
    String? createdCategoryIds,
  ) async {
    List<int> parseIds(String? raw) {
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is num) item.toInt(),
      ];
    }

    for (final id in parseIds(createdWalletIds)) {
      final refs = await txn.rawQuery(
        'SELECT COUNT(*) AS count FROM ${DatabaseSchema.transactionsTable} '
        'WHERE wallet_id = ? OR to_wallet_id = ?',
        [id, id],
      );
      if ((refs.first['count'] as int? ?? 0) > 0) continue;
      final presetRefs = await txn.rawQuery(
        'SELECT COUNT(*) AS count FROM ${DatabaseSchema.quickPresetsTable} '
        'WHERE wallet_id = ?',
        [id],
      );
      if ((presetRefs.first['count'] as int? ?? 0) > 0) continue;
      await txn.delete(
        DatabaseSchema.walletsTable,
        where: 'id = ?',
        whereArgs: [id],
      );
    }
    for (final id in parseIds(createdCategoryIds)) {
      final refs = await txn.rawQuery(
        'SELECT COUNT(*) AS count FROM ${DatabaseSchema.transactionsTable} '
        'WHERE category_id = ?',
        [id],
      );
      if ((refs.first['count'] as int? ?? 0) > 0) continue;
      final presetRefs = await txn.rawQuery(
        'SELECT COUNT(*) AS count FROM ${DatabaseSchema.quickPresetsTable} '
        'WHERE category_id = ?',
        [id],
      );
      if ((presetRefs.first['count'] as int? ?? 0) > 0) continue;
      await txn.delete(
        DatabaseSchema.categoriesTable,
        where: 'id = ?',
        whereArgs: [id],
      );
    }
  }

  Set<String> _existingFingerprints(
    List<TransactionItem> transactions,
    List<Wallet> wallets,
  ) {
    final walletNames = <int, String>{
      for (final wallet in wallets)
        if (wallet.id != null) wallet.id!: wallet.name,
    };
    final fingerprints = <String>{};
    for (final tx in transactions) {
      final stored = tx.importFingerprint;
      if (stored != null) fingerprints.add(stored);
      fingerprints.add(
        computeImportFingerprint(
          date: tx.createdAt,
          type: tx.type,
          amount: tx.amount,
          adminFee: tx.adminFee,
          walletName: walletNames[tx.walletId] ?? '${tx.walletId}',
          note: tx.note,
        ),
      );
    }
    return fingerprints;
  }

  Future<Wallet> _createWallet(
    Transaction txn, {
    required String name,
    required WalletGroup group,
    required String nowDb,
  }) async {
    final orderRows = await txn.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) AS max_sort '
      'FROM ${DatabaseSchema.walletsTable}',
    );
    final order = (orderRows.first['max_sort'] as int? ?? -1) + 1;
    final wallet = Wallet(
      name: name,
      group: group,
      balance: 0,
      colorHex: switch (group) {
        WalletGroup.cash => '#082E20',
        WalletGroup.ewallet => '#148F64',
        WalletGroup.bank => '#0EA5E9',
      },
      iconKey: switch (group) {
        WalletGroup.bank => 'account_balance',
        WalletGroup.ewallet => 'wallet',
        WalletGroup.cash => 'account_balance_wallet',
      },
      sortOrder: order,
      createdAt: fromDbTimestamp(nowDb),
      updatedAt: fromDbTimestamp(nowDb),
    );
    final id = await txn.insert(DatabaseSchema.walletsTable, wallet.toMap());
    return wallet.copyWith(id: id);
  }

  Future<Category> _createCategory(
    Transaction txn, {
    required String name,
    required CategoryType type,
  }) async {
    final orderRows = await txn.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) AS max_sort '
      'FROM ${DatabaseSchema.categoriesTable} WHERE type = ?',
      [type.name],
    );
    final order = (orderRows.first['max_sort'] as int? ?? -1) + 1;
    final category = Category(
      name: name,
      type: type,
      iconKey: type == CategoryType.income ? 'payments' : 'receipt_long',
      sortOrder: order,
    );
    final id = await txn.insert(
      DatabaseSchema.categoriesTable,
      category.toMap(),
    );
    return category.copyWith(id: id);
  }

  int? _categoryIdForRow(
    ImportTransactionDraft row,
    Map<String, int> categoryIdByKey,
  ) {
    final name = row.categoryName;
    if (name == null) return null;
    final type = switch (row.type) {
      TransactionType.income ||
      TransactionType.reimburseIn => CategoryType.income,
      TransactionType.expense ||
      TransactionType.transfer ||
      TransactionType.reimburseOut ||
      TransactionType.adjustment => CategoryType.expense,
    };
    return categoryIdByKey[importCategoryKey(type, name)];
  }

  Future<int> _walletBalance(Transaction txn, int walletId) async {
    final rows = await txn.query(
      DatabaseSchema.walletsTable,
      columns: ['balance'],
      where: 'id = ?',
      whereArgs: [walletId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw StateError('Dompet dengan id $walletId tidak ditemukan.');
    }
    return rows.first['balance'] as int? ?? 0;
  }

  Future<void> _applyTransactionDelta(
    Transaction txn, {
    required TransactionType type,
    required int amount,
    required int adminFee,
    required int walletId,
    required int? toWalletId,
    required int direction,
    required String nowDb,
  }) async {
    Future<void> add(int id, int delta) async {
      final signed = direction == 1 ? delta : -delta;
      if (signed == 0) return;
      final updated = await txn.rawUpdate(
        'UPDATE ${DatabaseSchema.walletsTable} '
        'SET balance = balance + ?, updated_at = ? WHERE id = ?',
        [signed, nowDb, id],
      );
      if (updated == 0) {
        throw StateError('Dompet dengan id $id tidak ditemukan.');
      }
    }

    switch (type) {
      case TransactionType.expense:
      case TransactionType.reimburseOut:
        await add(walletId, -(amount + adminFee));
      case TransactionType.income:
      case TransactionType.reimburseIn:
        await add(walletId, amount);
      case TransactionType.transfer:
        if (toWalletId == null) {
          throw ArgumentError('Dompet tujuan transfer wajib diisi.');
        }
        await add(walletId, -(amount + adminFee));
        await add(toWalletId, amount);
      case TransactionType.adjustment:
        await add(walletId, amount);
    }
  }
}

// -----------------------------------------------------------------------------
// Parsing helpers
// -----------------------------------------------------------------------------

String _stripBom(String value) =>
    value.startsWith('\uFEFF') ? value.substring(1) : value;

/// Removes a surrounding ```json ... ``` (or plain ``` ... ```) fence copied
/// from an AI chat response.
String _stripMarkdownFence(String text) {
  // Pulls the first fenced code block (```json ... ``` or ``` ... ```) even
  // when an AI response wraps it in explanatory prose.
  final match = RegExp(r'```[a-zA-Z0-9_-]*\s*([\s\S]*?)```').firstMatch(text);
  if (match != null) return (match.group(1) ?? '').trim();
  return text;
}

WalletGroup _inferWalletGroup(String name) {
  final lower = name.trim().toLowerCase();
  const bankHints = [
    'bank',
    'bca',
    'mandiri',
    'bni',
    'bri',
    'bsi',
    'cimb',
    'permata',
    'danamon',
    'mega',
    'jago',
    'seabank',
    'sea bank',
    'blu',
    'btn',
    'ocbc',
    'panin',
    'maybank',
    'jenius',
    'rekening',
    'tabungan',
  ];
  if (bankHints.any(lower.contains)) return WalletGroup.bank;
  const ewalletHints = [
    'gopay',
    'go-pay',
    'dana',
    'ovo',
    'shopeepay',
    'shopee pay',
    'linkaja',
    'link aja',
  ];
  if (ewalletHints.any(lower.contains)) return WalletGroup.ewallet;
  return WalletGroup.cash;
}

TransactionType _parseTransactionType(Object? raw) {
  final value = (raw?.toString() ?? '').trim().toLowerCase().replaceAll(
    RegExp(r'[\s-]+'),
    '_',
  );
  switch (value) {
    case 'expense':
    case 'pengeluaran':
    case 'keluar':
      return TransactionType.expense;
    case 'income':
    case 'pemasukan':
    case 'masuk':
      return TransactionType.income;
    case 'transfer':
      return TransactionType.transfer;
    case 'reimburse_out':
    case 'reimburse':
    case 'reimburse_keluar':
      return TransactionType.reimburseOut;
    case 'reimburse_in':
    case 'reimburse_masuk':
    case 'penggantian':
      return TransactionType.reimburseIn;
    case 'adjustment':
    case 'penyesuaian':
    case 'penyesuaian_saldo':
      return TransactionType.adjustment;
    default:
      throw FormatException('Tipe transaksi "${raw ?? ''}" tidak dikenal.');
  }
}

int _parseRupiahInteger(
  Object? raw, {
  required String field,
  bool requiredField = true,
}) {
  if (raw == null || (raw is String && raw.trim().isEmpty)) {
    if (requiredField) throw FormatException('$field wajib diisi.');
    return 0;
  }
  if (raw is int) return raw;
  if (raw is double) {
    if (!raw.isFinite || raw != raw.roundToDouble()) {
      throw FormatException('$field harus bilangan bulat Rupiah.');
    }
    return raw.toInt();
  }
  if (raw is! String) {
    throw FormatException('$field harus berupa angka bulat.');
  }
  var text = raw.trim();
  text = text.replaceAll(RegExp(r'^rp\.?\s*', caseSensitive: false), '');
  text = text.replaceAll(RegExp(r'\s+'), '');
  if (text.isEmpty) throw FormatException('$field wajib diisi.');
  if (text.endsWith(',00')) text = text.substring(0, text.length - 3);
  final negative = text.startsWith('-');
  final unsigned = negative || text.startsWith('+') ? text.substring(1) : text;
  final String digits;
  if (RegExp(r'^\d+$').hasMatch(unsigned)) {
    digits = unsigned;
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(unsigned)) {
    digits = unsigned.replaceAll('.', '');
  } else {
    throw FormatException(
      '$field harus berupa angka bulat Rupiah tanpa desimal.',
    );
  }
  final parsed = int.tryParse(digits);
  if (parsed == null) throw FormatException('$field tidak valid.');
  return negative ? -parsed : parsed;
}

DateTime _parseImportDate(Object? raw) {
  if (raw is DateTime) return truncateToMillis(raw);
  final text = (raw?.toString() ?? '').trim();
  if (text.isEmpty) throw const FormatException('Tanggal wajib diisi.');

  final dmy = RegExp(
    r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})'
    r'(?:[ T](\d{1,2}):(\d{2})(?::(\d{2}))?)?$',
  ).firstMatch(text);
  if (dmy != null) {
    final day = int.parse(dmy.group(1)!);
    final month = int.parse(dmy.group(2)!);
    final year = int.parse(dmy.group(3)!);
    final hour = int.tryParse(dmy.group(4) ?? '') ?? 0;
    final minute = int.tryParse(dmy.group(5) ?? '') ?? 0;
    final second = int.tryParse(dmy.group(6) ?? '') ?? 0;
    final value = DateTime(year, month, day, hour, minute, second);
    if (value.year != year ||
        value.month != month ||
        value.day != day ||
        value.hour != hour ||
        value.minute != minute ||
        value.second != second) {
      throw FormatException('Tanggal "$text" tidak valid.');
    }
    return value;
  }

  final normalized = text.replaceFirst(
    RegExp(r'^(\d{4})/(\d{1,2})/(\d{1,2})'),
    r'$1-$2-$3',
  );
  final parsed = DateTime.tryParse(normalized);
  if (parsed == null) {
    throw FormatException('Tanggal "$text" tidak valid.');
  }
  return truncateToMillis(parsed);
}

ReimburseStatus? _parseReimburseStatus(Object? raw, TransactionType type) {
  final value = (raw?.toString() ?? '').trim().toLowerCase();
  if (type == TransactionType.reimburseOut) {
    if (value.isEmpty) return ReimburseStatus.pending;
    if (value == 'pending' || value == 'menunggu') {
      return ReimburseStatus.pending;
    }
    if (value == 'settled' || value == 'lunas' || value == 'selesai') {
      return ReimburseStatus.settled;
    }
    throw FormatException('Status reimburse "$raw" tidak dikenal.');
  }
  if (type == TransactionType.reimburseIn) {
    return ReimburseStatus.settled;
  }
  return null;
}

CategoryType _parseCategoryType(Object? raw) {
  final value = (raw?.toString() ?? 'expense').trim().toLowerCase();
  if (value == 'income' || value == 'pemasukan' || value == 'masuk') {
    return CategoryType.income;
  }
  return CategoryType.expense;
}

String? _cleanOptional(Object? raw) {
  if (raw == null) return null;
  final value = raw.toString().trim();
  return value.isEmpty ? null : value;
}

Object? _pick(Map<String, Object?> map, List<String> keys) {
  for (final key in keys) {
    if (map.containsKey(key) && map[key] != null) return map[key];
  }
  // Case-insensitive fallback.
  for (final entry in map.entries) {
    final lower = entry.key.toLowerCase();
    if (keys.any((key) => key.toLowerCase() == lower) && entry.value != null) {
      return entry.value;
    }
  }
  return null;
}

class _PreviewBuilder {
  _PreviewBuilder({
    required List<Wallet> wallets,
    required List<Category> categories,
    required List<TransactionItem> transactions,
  }) : _walletsByLower = {
         for (final wallet in wallets) wallet.name.trim().toLowerCase(): wallet,
       } {
    for (final category in categories) {
      _categoriesByKey[importCategoryKey(category.type, category.name)] =
          category;
    }
    final walletNames = <int, String>{
      for (final wallet in wallets)
        if (wallet.id != null) wallet.id!: wallet.name,
    };
    for (final tx in transactions) {
      final stored = tx.importFingerprint;
      if (stored != null) _existingFingerprints.add(stored);
      _existingFingerprints.add(
        computeImportFingerprint(
          date: tx.createdAt,
          type: tx.type,
          amount: tx.amount,
          adminFee: tx.adminFee,
          walletName: walletNames[tx.walletId] ?? '${tx.walletId}',
          note: tx.note,
        ),
      );
    }
  }

  final Map<String, Wallet> _walletsByLower;
  final Map<String, Category> _categoriesByKey = {};
  final Set<String> _existingFingerprints = {};
  final Map<String, ImportWalletDraft> _walletDrafts = {};
  final Map<String, ImportCategoryDraft> _categoryDrafts = {};
  final List<ImportTransactionDraft> _rows = [];
  final List<ImportRowError> _errors = [];
  final Set<String> _duplicates = {};
  final Set<String> _seenInFile = {};
  final List<String> _aiWarnings = [];

  // ------------------------------------------------------------------ JSON

  ImportPreview buildJson(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException catch (error) {
      throw FormatException('JSON tidak valid: ${error.message}');
    }

    final Map<String, Object?> root;
    if (decoded is Map<String, Object?>) {
      root = decoded;
    } else if (decoded is Map) {
      root = decoded.map((key, value) => MapEntry(key.toString(), value));
    } else {
      throw const FormatException(
        'Format JSON harus berupa objek dengan kunci "transactions".',
      );
    }

    final format = root['format']?.toString().trim();
    if (format != null && format.isNotEmpty && format != 'arta_import_v1') {
      throw FormatException(
        'Format "$format" tidak didukung. Gunakan "arta_import_v1".',
      );
    }
    final rawTransactions = root['transactions'];
    if (rawTransactions is! List) {
      throw const FormatException(
        'Skema arta_import_v1 membutuhkan daftar "transactions".',
      );
    }

    _parseDeclaredWallets(root['wallets']);
    _parseDeclaredCategories(root['categories']);
    final rawWarnings = root['ai_warnings'];
    if (rawWarnings is List) {
      for (final warning in rawWarnings) {
        final text = _cleanOptional(warning);
        if (text != null) _aiWarnings.add(text);
      }
    } else if (rawWarnings is String) {
      final text = _cleanOptional(rawWarnings);
      if (text != null) _aiWarnings.add(text);
    }

    for (var i = 0; i < rawTransactions.length; i++) {
      final rowNumber = i + 1;
      final raw = rawTransactions[i];
      if (raw is! Map) {
        _errors.add(
          ImportRowError(
            rowNumber: rowNumber,
            message: 'Baris transaksi harus berupa objek JSON.',
          ),
        );
        continue;
      }
      final map = raw.map(
        (key, value) => MapEntry(key.toString(), value as Object?),
      );
      try {
        _parseTransactionRow(map, rowNumber);
      } on FormatException catch (error) {
        _errors.add(
          ImportRowError(rowNumber: rowNumber, message: error.message),
        );
      } on ArgumentError catch (error) {
        _errors.add(
          ImportRowError(
            rowNumber: rowNumber,
            message: error.message?.toString() ?? 'Data tidak valid.',
          ),
        );
      }
    }

    return _snapshot(ImportFormat.artaImportJson);
  }

  void _parseDeclaredWallets(Object? raw) {
    if (raw == null) return;
    if (raw is! List) {
      throw const FormatException('"wallets" harus berupa daftar.');
    }
    for (final item in raw) {
      if (item is String) {
        final name = _canonicalWalletName(item);
        _recordWallet(name);
        continue;
      }
      if (item is! Map) {
        throw const FormatException('Setiap dompet harus berupa nama/objek.');
      }
      final map = item.map(
        (key, value) => MapEntry(key.toString(), value as Object?),
      );
      final rawName = _cleanOptional(_pick(map, ['name', 'nama', 'wallet']));
      if (rawName == null) {
        throw const FormatException('Dompet pada "wallets" tanpa nama.');
      }
      final name = _canonicalWalletName(rawName);
      final groupRaw = _pick(map, ['group', 'group_name', 'grup', 'jenis']);
      final opening = _parseRupiahInteger(
        _pick(map, [
          'opening_balance',
          'openingBalance',
          'saldo_awal',
          'balance',
        ]),
        field: 'Saldo awal $name',
        requiredField: false,
      );
      final hasOpening =
          _pick(map, [
            'opening_balance',
            'openingBalance',
            'saldo_awal',
            'balance',
          ]) !=
          null;
      final currentRaw = _pick(map, [
        'current_balance',
        'currentBalance',
        'saldo_akhir',
        'saldo_sekarang',
        'saldo_saat_ini',
      ]);
      final current = currentRaw == null
          ? null
          : _parseRupiahInteger(currentRaw, field: 'Saldo akhir $name');
      if (current != null && current < 0) {
        throw FormatException('Saldo akhir $name tidak boleh negatif.');
      }
      _recordWallet(
        name,
        group: groupRaw == null ? null : WalletGroup.parse(groupRaw.toString()),
        openingBalance: hasOpening ? opening : null,
        currentBalance: current,
      );
    }
  }

  void _parseDeclaredCategories(Object? raw) {
    if (raw == null) return;
    if (raw is! List) {
      throw const FormatException('"categories" harus berupa daftar.');
    }
    for (final item in raw) {
      if (item is String) {
        final name = _canonicalCategoryName(item, CategoryType.expense);
        _recordCategory(name, CategoryType.expense);
        continue;
      }
      if (item is! Map) {
        throw const FormatException('Setiap kategori harus berupa nama/objek.');
      }
      final map = item.map(
        (key, value) => MapEntry(key.toString(), value as Object?),
      );
      final rawName = _cleanOptional(_pick(map, ['name', 'nama', 'category']));
      if (rawName == null) {
        throw const FormatException('Kategori pada "categories" tanpa nama.');
      }
      final type = _parseCategoryType(_pick(map, ['type', 'tipe']));
      final name = _canonicalCategoryName(rawName, type);
      _recordCategory(name, type);
    }
  }

  // ------------------------------------------------------------------- CSV

  ImportPreview buildCsv(String source) {
    final table = _parseCsvTable(source);
    if (table.isEmpty) {
      throw const FormatException('CSV kosong.');
    }
    final header = table.first
        .map((cell) => _stripBom(cell).trim().toLowerCase())
        .toList();
    int? column(List<String> names) {
      for (final name in names) {
        final index = header.indexOf(name.toLowerCase());
        if (index >= 0) return index;
      }
      return null;
    }

    final dateCol = column(['tanggal', 'date']);
    final typeCol = column(['tipe', 'type']);
    final walletCol = column(['dompet', 'wallet']);
    final amountCol = column(['jumlah', 'amount']);
    if (dateCol == null || typeCol == null || walletCol == null) {
      throw const FormatException(
        'CSV tidak dikenali. Gunakan format ekspor Arta (Tanggal, Tipe, '
        'Dompet, Jumlah, ...).',
      );
    }
    if (amountCol == null) {
      throw const FormatException('Kolom "Jumlah" tidak ditemukan di CSV.');
    }
    final toWalletCol = column(['dompet tujuan', 'to_wallet', 'to wallet']);
    final categoryCol = column(['kategori', 'category']);
    final feeCol = column(['biaya admin', 'admin_fee', 'admin fee']);
    final noteCol = column(['catatan', 'note']);
    final statusCol = column([
      'status reimburse',
      'reimburse_status',
      'status',
    ]);
    final counterpartyCol = column(['pihak', 'counterparty', 'nama']);

    for (var i = 1; i < table.length; i++) {
      final cells = table[i];
      if (cells.every((cell) => cell.trim().isEmpty)) continue;
      final rowNumber = i + 1;
      if (cells.length < header.length) {
        _errors.add(
          ImportRowError(
            rowNumber: rowNumber,
            message:
                'Jumlah kolom (${cells.length}) kurang dari header '
                '(${header.length}).',
          ),
        );
        continue;
      }
      String? cell(int? index) {
        if (index == null || index >= cells.length) return null;
        return cells[index];
      }

      final map = <String, Object?>{
        'date': cell(dateCol),
        'type': cell(typeCol),
        'wallet': cell(walletCol),
        'to_wallet': cell(toWalletCol),
        'category': cell(categoryCol),
        'amount': cell(amountCol),
        'admin_fee': cell(feeCol),
        'note': cell(noteCol),
        'reimburse_status': cell(statusCol),
        'counterparty': cell(counterpartyCol),
      };
      try {
        _parseTransactionRow(map, rowNumber);
      } on FormatException catch (error) {
        _errors.add(
          ImportRowError(rowNumber: rowNumber, message: error.message),
        );
      } on ArgumentError catch (error) {
        _errors.add(
          ImportRowError(
            rowNumber: rowNumber,
            message: error.message?.toString() ?? 'Data tidak valid.',
          ),
        );
      }
    }

    return _snapshot(ImportFormat.artaCsv);
  }

  List<List<String>> _parseCsvTable(String source) {
    final rows = <List<String>>[];
    var row = <String>[];
    final field = StringBuffer();
    var inQuotes = false;
    var i = 0;
    while (i < source.length) {
      final char = source[i];
      if (inQuotes) {
        if (char == '"') {
          if (i + 1 < source.length && source[i + 1] == '"') {
            field.write('"');
            i += 2;
            continue;
          }
          inQuotes = false;
          i += 1;
          continue;
        }
        field.write(char);
        i += 1;
        continue;
      }
      if (char == '"') {
        inQuotes = true;
        i += 1;
        continue;
      }
      if (char == ',') {
        row.add(field.toString());
        field.clear();
        i += 1;
        continue;
      }
      if (char == '\r' || char == '\n') {
        row.add(field.toString());
        field.clear();
        rows.add(row);
        row = <String>[];
        if (char == '\r' && i + 1 < source.length && source[i + 1] == '\n') {
          i += 2;
        } else {
          i += 1;
        }
        continue;
      }
      field.write(char);
      i += 1;
    }
    if (field.isNotEmpty || row.isNotEmpty) {
      row.add(field.toString());
      rows.add(row);
    }
    return rows;
  }

  // ------------------------------------------------------------- Row logic

  void _parseTransactionRow(Map<String, Object?> map, int rowNumber) {
    final rawWallet = _cleanOptional(
      _pick(map, ['wallet', 'dompet', 'wallet_name']),
    );
    if (rawWallet == null) throw const FormatException('Dompet wajib diisi.');
    final walletName = _canonicalWalletName(rawWallet);

    final type = _parseTransactionType(_pick(map, ['type', 'tipe']));
    final date = _parseImportDate(_pick(map, ['date', 'tanggal', 'waktu']));
    final amount = _parseRupiahInteger(
      _pick(map, ['amount', 'jumlah', 'nominal']),
      field: 'Nominal',
    );
    final rawFee = _pick(map, [
      'admin_fee',
      'adminFee',
      'biaya_admin',
      'biaya admin',
    ]);
    final adminFee = _parseRupiahInteger(
      rawFee,
      field: 'Biaya admin',
      requiredField: false,
    );

    if (adminFee < 0) {
      throw const FormatException('Biaya admin tidak boleh negatif.');
    }
    if (type == TransactionType.adjustment) {
      if (amount == 0) {
        throw const FormatException('Nominal penyesuaian tidak boleh 0.');
      }
      if (adminFee != 0) {
        throw const FormatException(
          'Biaya admin tidak berlaku untuk penyesuaian saldo.',
        );
      }
    } else if (amount <= 0) {
      throw const FormatException('Nominal harus lebih dari Rp0.');
    }
    if (type == TransactionType.income && adminFee != 0) {
      throw const FormatException('Biaya admin tidak berlaku untuk pemasukan.');
    }
    if (type == TransactionType.reimburseIn && adminFee != 0) {
      throw const FormatException(
        'Biaya admin tidak berlaku untuk reimburse masuk.',
      );
    }

    final rawTo = _cleanOptional(
      _pick(map, ['to_wallet', 'toWallet', 'dompet_tujuan']),
    );
    final toWalletName = rawTo == null ? null : _canonicalWalletName(rawTo);
    if (type == TransactionType.transfer) {
      if (toWalletName == null) {
        throw const FormatException('Dompet tujuan transfer wajib diisi.');
      }
      if (toWalletName.toLowerCase() == walletName.toLowerCase()) {
        throw const FormatException(
          'Dompet sumber dan tujuan transfer tidak boleh sama.',
        );
      }
    } else if (toWalletName != null) {
      throw const FormatException(
        'Dompet tujuan hanya berlaku untuk transaksi transfer.',
      );
    }

    final rawCategory = _cleanOptional(
      _pick(map, ['category', 'kategori', 'category_name']),
    );
    CategoryType? categoryType;
    if (rawCategory != null) {
      switch (type) {
        case TransactionType.income:
        case TransactionType.reimburseIn:
          categoryType = CategoryType.income;
        case TransactionType.expense:
        case TransactionType.reimburseOut:
          categoryType = CategoryType.expense;
        case TransactionType.transfer:
        case TransactionType.adjustment:
          throw const FormatException(
            'Transfer dan penyesuaian saldo tidak menggunakan kategori.',
          );
      }
    }
    final categoryName = rawCategory == null
        ? null
        : _canonicalCategoryName(rawCategory, categoryType!);

    final reimburseStatus = _parseReimburseStatus(
      _pick(map, ['reimburse_status', 'status_reimburse', 'status']),
      type,
    );

    final note = _cleanOptional(_pick(map, ['note', 'catatan', 'keterangan']));
    final counterparty = _cleanOptional(
      _pick(map, ['counterparty', 'pihak', 'nama_pihak']),
    );

    _recordWallet(walletName);
    if (toWalletName != null) _recordWallet(toWalletName);
    if (categoryName != null) _recordCategory(categoryName, categoryType!);

    final fingerprint = computeImportFingerprint(
      date: date,
      type: type,
      amount: amount,
      adminFee: adminFee,
      walletName: walletName,
      note: note,
    );
    if (_existingFingerprints.contains(fingerprint) ||
        _seenInFile.contains(fingerprint)) {
      _duplicates.add(fingerprint);
    }
    _seenInFile.add(fingerprint);

    _rows.add(
      ImportTransactionDraft(
        rowNumber: rowNumber,
        date: date,
        type: type,
        amount: amount,
        adminFee: adminFee,
        walletName: walletName,
        toWalletName: toWalletName,
        categoryName: categoryName,
        note: note,
        counterparty: counterparty,
        reimburseStatus: reimburseStatus,
        fingerprint: fingerprint,
      ),
    );
  }

  // --------------------------------------------------------- Name aliases

  String _canonicalWalletName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) throw const FormatException('Nama dompet kosong.');
    final lower = trimmed.toLowerCase();
    final existing = _walletsByLower[lower];
    if (existing != null) return existing.name;
    const cashAliases = {
      'cash',
      'tunai',
      'uang tunai',
      'dompet tunai',
      'cash wallet',
      'dompet',
    };
    if (cashAliases.contains(lower)) {
      final dompet = _walletsByLower['dompet'];
      if (dompet != null) return dompet.name;
      // Use the first seeded cash wallet when "Dompet" was renamed.
      final cashDraft = _walletDrafts.values
          .where((w) => w.group == WalletGroup.cash)
          .firstOrNull;
      if (cashDraft != null) return cashDraft.name;
    }
    return trimmed;
  }

  String _canonicalCategoryName(String raw, CategoryType type) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) throw const FormatException('Nama kategori kosong.');
    final existing = _categoriesByKey[importCategoryKey(type, trimmed)];
    if (existing != null) return existing.name;
    return trimmed;
  }

  // ----------------------------------------------------------- Draft stores

  void _recordWallet(
    String name, {
    WalletGroup? group,
    int? openingBalance,
    int? currentBalance,
  }) {
    final key = name.toLowerCase();
    final existing = _walletsByLower[key];
    final previous = _walletDrafts[key];
    final resolvedGroup =
        group ?? previous?.group ?? existing?.group ?? _inferWalletGroup(name);
    _walletDrafts[key] = ImportWalletDraft(
      name: existing?.name ?? previous?.name ?? name,
      group: resolvedGroup,
      openingBalance: openingBalance ?? previous?.openingBalance,
      currentBalance: currentBalance ?? previous?.currentBalance,
      existingWalletId: existing?.id ?? previous?.existingWalletId,
    );
  }

  void _recordCategory(String name, CategoryType type) {
    final key = importCategoryKey(type, name);
    final existing = _categoriesByKey[key];
    final previous = _categoryDrafts[key];
    _categoryDrafts[key] = ImportCategoryDraft(
      name: existing?.name ?? previous?.name ?? name,
      type: type,
      existingCategoryId: existing?.id ?? previous?.existingCategoryId,
    );
  }

  ImportPreview _snapshot(ImportFormat format) {
    return ImportPreview(
      format: format,
      transactions: List.unmodifiable(_rows),
      wallets: List.unmodifiable(_walletDrafts.values),
      categories: List.unmodifiable(_categoryDrafts.values),
      errors: List.unmodifiable(_errors),
      duplicateFingerprints: Set.unmodifiable(_duplicates),
      aiWarnings: List.unmodifiable(_aiWarnings),
    );
  }
}
