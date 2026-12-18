import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../db/database_schema.dart';
import '../db/db_timestamp.dart';
import '../models/analytics_snapshot.dart';
import '../models/category.dart';
import '../models/transaction_item.dart';
import '../models/wallet.dart';

/// Strict, atomic accounting engine for Arta.
///
/// Every write, edit, and delete runs inside a single SQLite transaction and
/// updates `wallets.balance` together with the ledger row, so the database can
/// never end up with a transaction whose balance effect was only half applied.
///
/// Ledger rules:
/// * `expense`: `wallet_id` -= `amount + adminFee`.
/// * `income`: `wallet_id` += `amount`.
/// * `transfer`: `wallet_id` -= `amount + adminFee`; `to_wallet_id` += `amount`.
/// * `reimburse_out`: `wallet_id` -= `amount + adminFee`; status `pending`.
/// * `reimburse_in`: only created by [settleReimburse], which credits the
///   target wallet by `amount`, inserts the linked `reimburse_in`, and marks
///   the original `settled`.
/// * `adjustment`: `wallet_id` += signed `amount` (the reconciliation diff).
///
/// Dates: [from] is inclusive and [to] is exclusive.
class TransactionRepository {
  TransactionRepository(this._db);

  final AppDatabase _db;

  // ---------------------------------------------------------------------------
  // Convenience write helpers
  // ---------------------------------------------------------------------------

  Future<TransactionItem> addExpense({
    required int amount,
    required int walletId,
    int? categoryId,
    String? note,
    int adminFee = 0,
    DateTime? createdAt,
  }) {
    return addTransaction(
      TransactionItem(
        type: TransactionType.expense,
        amount: amount,
        adminFee: adminFee,
        walletId: walletId,
        categoryId: categoryId,
        note: note,
        createdAt: createdAt ?? DateTime.now(),
      ),
    );
  }

  Future<TransactionItem> addIncome({
    required int amount,
    required int walletId,
    int? categoryId,
    String? note,
    DateTime? createdAt,
  }) {
    return addTransaction(
      TransactionItem(
        type: TransactionType.income,
        amount: amount,
        walletId: walletId,
        categoryId: categoryId,
        note: note,
        createdAt: createdAt ?? DateTime.now(),
      ),
    );
  }

  Future<TransactionItem> addTransfer({
    required int amount,
    required int walletId,
    required int toWalletId,
    int adminFee = 0,
    String? note,
    DateTime? createdAt,
  }) {
    return addTransaction(
      TransactionItem(
        type: TransactionType.transfer,
        amount: amount,
        adminFee: adminFee,
        walletId: walletId,
        toWalletId: toWalletId,
        note: note,
        createdAt: createdAt ?? DateTime.now(),
      ),
    );
  }

  Future<TransactionItem> addReimburseOut({
    required int amount,
    required int walletId,
    required String counterparty,
    int? categoryId,
    String? note,
    int adminFee = 0,
    DateTime? createdAt,
  }) {
    return addTransaction(
      TransactionItem(
        type: TransactionType.reimburseOut,
        amount: amount,
        adminFee: adminFee,
        walletId: walletId,
        categoryId: categoryId,
        note: note,
        counterparty: counterparty,
        createdAt: createdAt ?? DateTime.now(),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Core writes — each wrapped in db.transaction()
  // ---------------------------------------------------------------------------

  /// Validates, inserts, and applies the balance effect of [draft] atomically.
  ///
  /// `reimburse_in` entries cannot be added directly; use [settleReimburse].
  Future<TransactionItem> addTransaction(TransactionItem draft) async {
    final normalized = _normalize(draft);
    return _db.transaction((txn) async {
      await _validateReferences(txn, normalized);
      await _applyDeltas(txn, _balanceDeltas(normalized));
      final map = normalized.toMap()..remove('id');
      final id = await txn.insert(DatabaseSchema.transactionsTable, map);
      return normalized.copyWith(id: id);
    });
  }

  /// Settles a pending `reimburse_out` into [targetWalletId].
  ///
  /// Credits `amount` to the target wallet (which may differ from the wallet
  /// that originally paid), marks the original entry `settled`, and inserts a
  /// linked `reimburse_in` entry. Settled reimbursements are excluded from
  /// income analytics, so they never inflate income.
  Future<TransactionItem> settleReimburse(
    int reimburseTxId,
    int targetWalletId, {
    String? note,
    DateTime? settledAt,
  }) {
    return _db.transaction((txn) async {
      final original = await _findById(txn, reimburseTxId);
      if (original == null) {
        throw StateError('Transaksi reimburse tidak ditemukan.');
      }
      if (original.type != TransactionType.reimburseOut) {
        throw StateError('Transaksi tersebut bukan reimburse keluar.');
      }
      if (original.reimburseStatus != ReimburseStatus.pending) {
        throw StateError('Reimburse ini sudah diselesaikan.');
      }
      final existingLink = await _findLinkedSettlement(txn, original.id!);
      if (existingLink != null) {
        throw StateError(
          'Reimburse ini sudah memiliki transaksi penyelesaian.',
        );
      }
      await _requireWallet(txn, targetWalletId);

      final settlement = TransactionItem(
        type: TransactionType.reimburseIn,
        amount: original.amount,
        walletId: targetWalletId,
        note: _cleanText(note) ?? original.note,
        counterparty: original.counterparty,
        reimburseStatus: ReimburseStatus.settled,
        linkedTransactionId: original.id,
        createdAt: truncateToMillis(settledAt ?? DateTime.now()),
      );

      await _applyDeltas(txn, _balanceDeltas(settlement));
      final map = settlement.toMap()..remove('id');
      final settlementId = await txn.insert(
        DatabaseSchema.transactionsTable,
        map,
      );
      await txn.update(
        DatabaseSchema.transactionsTable,
        {'reimburse_status': ReimburseStatus.settled.name},
        where: 'id = ?',
        whereArgs: [original.id],
      );
      return settlement.copyWith(id: settlementId);
    });
  }

  /// Reconciles [walletId] to the counted [actualBalance].
  ///
  /// Computes `diff = actualBalance - currentBalance` and, when non-zero,
  /// inserts an `adjustment` entry for `diff` and moves the wallet balance to
  /// [actualBalance]. Returns the adjustment entry, or `null` when the balance
  /// already matches (nothing is written).
  Future<TransactionItem?> reconcileWallet(
    int walletId,
    int actualBalance, {
    String? note,
    DateTime? createdAt,
  }) async {
    if (actualBalance < 0) {
      throw ArgumentError('Saldo aktual tidak boleh negatif.');
    }
    return _db.transaction((txn) async {
      final wallet = await _requireWallet(txn, walletId);
      final diff = actualBalance - wallet.balance;
      if (diff == 0) return null;

      final adjustment = TransactionItem(
        type: TransactionType.adjustment,
        amount: diff,
        walletId: walletId,
        note: _cleanText(note) ?? 'Penyesuaian saldo',
        createdAt: truncateToMillis(createdAt ?? DateTime.now()),
      );
      await _applyDeltas(txn, _balanceDeltas(adjustment));
      final map = adjustment.toMap()..remove('id');
      final id = await txn.insert(DatabaseSchema.transactionsTable, map);
      return adjustment.copyWith(id: id);
    });
  }

  /// Updates an existing entry, reversing its old balance effect and applying
  /// the new one in the same transaction.
  ///
  /// Settled reimbursements and `reimburse_in` entries are immutable through
  /// this method because they participate in a linked pair; delete the entry
  /// to reverse and remove the pair instead.
  Future<TransactionItem> updateTransaction(TransactionItem updated) async {
    final id = updated.id;
    if (id == null) {
      throw ArgumentError('Transaksi harus memiliki id untuk diperbarui.');
    }
    return _db.transaction((txn) async {
      final existing = await _findById(txn, id);
      if (existing == null) {
        throw StateError('Transaksi tidak ditemukan.');
      }
      _ensureEditable(existing);
      final normalized = _normalize(updated);
      await _validateReferences(txn, normalized);

      // Exact reversal of the old effect, then apply the new effect.
      await _applyDeltas(txn, _balanceDeltas(existing, direction: -1));
      await _applyDeltas(txn, _balanceDeltas(normalized));

      final map = normalized.toMap()..remove('id');
      await txn.update(
        DatabaseSchema.transactionsTable,
        map,
        where: 'id = ?',
        whereArgs: [id],
      );
      return normalized.copyWith(id: id);
    });
  }

  /// Deletes an entry and exactly reverses its balance effect(s).
  ///
  /// Deleting either half of a settled reimbursement removes both the
  /// `reimburse_out` and its linked `reimburse_in`, reversing both wallet
  /// credits/debits so the ledger stays consistent.
  Future<void> deleteTransaction(int id) {
    return _db.transaction((txn) async {
      final tx = await _findById(txn, id);
      if (tx == null) {
        throw StateError('Transaksi tidak ditemukan.');
      }

      final toDelete = <TransactionItem>[tx];
      if (tx.type == TransactionType.reimburseOut) {
        final settlement = await _findLinkedSettlement(txn, tx.id!);
        if (settlement != null) toDelete.add(settlement);
      } else if (tx.type == TransactionType.reimburseIn &&
          tx.linkedTransactionId != null) {
        final original = await _findById(txn, tx.linkedTransactionId!);
        if (original != null) toDelete.add(original);
      }

      for (final item in toDelete) {
        await _applyDeltas(txn, _balanceDeltas(item, direction: -1));
      }

      // Delete `reimburse_in` rows first so the self-referencing foreign key
      // (`linked_transaction_id`) is satisfied when the original is removed.
      toDelete.sort((a, b) => _deletePriority(a).compareTo(_deletePriority(b)));
      for (final item in toDelete) {
        await txn.delete(
          DatabaseSchema.transactionsTable,
          where: 'id = ?',
          whereArgs: [item.id],
        );
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  Future<TransactionItem?> getById(int id) async {
    final db = await _db.database;
    return _findById(db, id);
  }

  /// Lists entries newest first. [walletId] matches either the source wallet or
  /// the destination wallet (so transfers appear in both wallets' histories).
  Future<List<TransactionItem>> getAll({
    int? limit,
    int? offset,
    DateTime? from,
    DateTime? to,
    int? walletId,
    TransactionType? type,
    List<TransactionType>? types,
  }) async {
    final db = await _db.database;
    final where = <String>[];
    final args = <Object?>[];

    if (from != null) {
      where.add('created_at >= ?');
      args.add(toDbTimestamp(from));
    }
    if (to != null) {
      where.add('created_at < ?');
      args.add(toDbTimestamp(to));
    }
    if (walletId != null) {
      where.add('(wallet_id = ? OR to_wallet_id = ?)');
      args.addAll([walletId, walletId]);
    }
    final typeValues = <String>[
      if (type != null) type.dbValue,
      if (types != null) ...types.map((t) => t.dbValue),
    ];
    if (typeValues.isNotEmpty) {
      final placeholders = List.filled(typeValues.length, '?').join(', ');
      where.add('type IN ($placeholders)');
      args.addAll(typeValues);
    }

    final rows = await db.query(
      DatabaseSchema.transactionsTable,
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: where.isEmpty ? null : args,
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
      offset: offset,
    );
    return rows.map(TransactionItem.fromMap).toList(growable: false);
  }

  /// Pending `reimburse_out` entries, newest first.
  Future<List<TransactionItem>> getPendingReimbursements() async {
    final db = await _db.database;
    final rows = await db.query(
      DatabaseSchema.transactionsTable,
      where: 'type = ? AND reimburse_status = ?',
      whereArgs: [
        TransactionType.reimburseOut.dbValue,
        ReimburseStatus.pending.name,
      ],
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(TransactionItem.fromMap).toList(growable: false);
  }

  // ---------------------------------------------------------------------------
  // Analytics
  // ---------------------------------------------------------------------------

  /// Consistent snapshot of income, expenses, category breakdowns, and pending
  /// reimbursements.
  ///
  /// Expense rules:
  /// * `expense` rows contribute `amount + adminFee`.
  /// * `transfer` rows contribute only `adminFee` (never the moved amount).
  /// * `reimburse_out` rows contribute only `adminFee` (never the amount, even
  ///   after settlement).
  /// * All admin fees are grouped under the "Biaya Admin" category.
  ///
  /// Income rules: only `income` rows count. `reimburse_in`, `transfer`, and
  /// `adjustment` never count as income.
  Future<AnalyticsSnapshot> getAnalytics({DateTime? from, DateTime? to}) {
    return _db.transaction((txn) async {
      final filter = _DateFilter(from: from, to: to);
      final totalIncome = await _sumIncome(txn, filter);
      final totalExpense = await _sumExpense(txn, filter);
      final expenseByCategory = await _expenseBreakdown(txn, filter);
      final incomeByCategory = await _incomeBreakdown(txn, filter);
      final microSpending = await _expenseHabits(txn, filter);
      final pendingRows = await txn.rawQuery(
        'SELECT COUNT(*) AS count, COALESCE(SUM(amount), 0) AS total '
        'FROM ${DatabaseSchema.transactionsTable} '
        'WHERE type = ? AND reimburse_status = ?',
        [TransactionType.reimburseOut.dbValue, ReimburseStatus.pending.name],
      );
      return AnalyticsSnapshot(
        totalIncome: totalIncome,
        totalExpense: totalExpense,
        expenseByCategory: expenseByCategory,
        incomeByCategory: incomeByCategory,
        microSpending: microSpending,
        pendingReimburseCount: pendingRows.first['count'] as int? ?? 0,
        pendingReimburseTotal: pendingRows.first['total'] as int? ?? 0,
      );
    });
  }

  /// Pure expense total (expense amounts + all admin fees).
  Future<int> getTotalExpense({DateTime? from, DateTime? to}) async {
    final db = await _db.database;
    return _sumExpense(db, _DateFilter(from: from, to: to));
  }

  /// Pure income total (only `income` entries).
  Future<int> getTotalIncome({DateTime? from, DateTime? to}) async {
    final db = await _db.database;
    return _sumIncome(db, _DateFilter(from: from, to: to));
  }

  Future<int> _sumIncome(DatabaseExecutor txn, _DateFilter filter) async {
    final rows = await txn.rawQuery(
      "SELECT COALESCE(SUM(amount), 0) AS total "
      "FROM ${DatabaseSchema.transactionsTable} "
      "WHERE type = 'income'${filter.clause}",
      filter.args,
    );
    return rows.first['total'] as int? ?? 0;
  }

  Future<int> _sumExpense(DatabaseExecutor txn, _DateFilter filter) async {
    final rows = await txn.rawQuery(
      'SELECT COALESCE(SUM('
      "  CASE WHEN type = 'expense' THEN amount + admin_fee "
      "       WHEN type IN ('transfer', 'reimburse_out') THEN admin_fee "
      '       ELSE 0 END'
      '), 0) AS total '
      'FROM ${DatabaseSchema.transactionsTable} '
      "WHERE type IN ('expense', 'transfer', 'reimburse_out')"
      '${filter.clause}',
      filter.args,
    );
    return rows.first['total'] as int? ?? 0;
  }

  Future<List<CategoryTotal>> _expenseBreakdown(
    DatabaseExecutor txn,
    _DateFilter filter,
  ) async {
    final totals = <int?, int>{};

    // 1. Expense amounts grouped by their chosen category.
    final expenseRows = await txn.rawQuery(
      'SELECT category_id, COALESCE(SUM(amount), 0) AS total '
      'FROM ${DatabaseSchema.transactionsTable} '
      "WHERE type = 'expense'${filter.clause} "
      'GROUP BY category_id',
      filter.args,
    );
    for (final row in expenseRows) {
      final total = row['total'] as int? ?? 0;
      if (total == 0) continue;
      final categoryId = row['category_id'] as int?;
      totals.update(
        categoryId,
        (value) => value + total,
        ifAbsent: () => total,
      );
    }

    // 2. Every admin fee (expense, transfer, reimburse_out) lands in
    //    "Biaya Admin", never in the transfer amount or another category.
    final feeRows = await txn.rawQuery(
      'SELECT COALESCE(SUM(admin_fee), 0) AS total '
      'FROM ${DatabaseSchema.transactionsTable} '
      "WHERE type IN ('expense', 'transfer', 'reimburse_out') AND admin_fee > 0"
      '${filter.clause}',
      filter.args,
    );
    final adminFees = feeRows.first['total'] as int? ?? 0;
    if (adminFees > 0) {
      final adminCategory = await _findCategoryBySystemKey(
        txn,
        Category.adminFeeSystemKey,
      );
      final key = adminCategory?.id;
      totals.update(
        key,
        (value) => value + adminFees,
        ifAbsent: () => adminFees,
      );
    }

    return _toCategoryTotals(txn, totals, CategoryType.expense);
  }

  Future<List<CategoryTotal>> _incomeBreakdown(
    DatabaseExecutor txn,
    _DateFilter filter,
  ) async {
    final totals = <int?, int>{};
    final rows = await txn.rawQuery(
      'SELECT category_id, COALESCE(SUM(amount), 0) AS total '
      'FROM ${DatabaseSchema.transactionsTable} '
      "WHERE type = 'income'${filter.clause} "
      'GROUP BY category_id',
      filter.args,
    );
    for (final row in rows) {
      final total = row['total'] as int? ?? 0;
      if (total == 0) continue;
      final categoryId = row['category_id'] as int?;
      totals.update(
        categoryId,
        (value) => value + total,
        ifAbsent: () => total,
      );
    }
    return _toCategoryTotals(txn, totals, CategoryType.income);
  }

  /// Groups direct `expense` entries by note (falling back to category name)
  /// and ranks them by frequency, then total. Admin fees, transfers, and
  /// reimbursements are intentionally excluded from habits.
  Future<List<MicroSpendingHabit>> _expenseHabits(
    DatabaseExecutor txn,
    _DateFilter filter,
  ) async {
    final rows = await txn.rawQuery(
      'SELECT category_id, note, amount '
      'FROM ${DatabaseSchema.transactionsTable} '
      "WHERE type = 'expense'${filter.clause}",
      filter.args,
    );
    if (rows.isEmpty) return const [];

    final categoryRows = await txn.query(DatabaseSchema.categoriesTable);
    final categories = <int, Category>{
      for (final row in categoryRows)
        if (row['id'] != null) row['id'] as int: Category.fromMap(row),
    };

    final habits = <String, _HabitAccumulator>{};
    for (final row in rows) {
      final categoryId = row['category_id'] as int?;
      final category = categoryId == null ? null : categories[categoryId];
      final rawNote = (row['note'] as String?)?.trim();
      final label = rawNote != null && rawNote.isNotEmpty
          ? rawNote
          : (category?.name ?? 'Tanpa Kategori');
      final key = label.toLowerCase();
      final accumulator = habits.putIfAbsent(
        key,
        () => _HabitAccumulator(
          label: label,
          categoryName: category?.name ?? 'Tanpa Kategori',
          iconKey: category?.iconKey ?? 'receipt_long',
        ),
      );
      accumulator.count += 1;
      accumulator.total += row['amount'] as int? ?? 0;
    }

    final result = habits.values
        .map(
          (item) => MicroSpendingHabit(
            label: item.label,
            categoryName: item.categoryName,
            iconKey: item.iconKey,
            count: item.count,
            total: item.total,
          ),
        )
        .toList();
    result.sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      if (byCount != 0) return byCount;
      final byTotal = b.total.compareTo(a.total);
      if (byTotal != 0) return byTotal;
      return a.label.compareTo(b.label);
    });
    return List.unmodifiable(result);
  }

  Future<List<CategoryTotal>> _toCategoryTotals(
    DatabaseExecutor txn,
    Map<int?, int> totals,
    CategoryType type,
  ) async {
    if (totals.isEmpty) return const [];
    final categoryRows = await txn.query(DatabaseSchema.categoriesTable);
    final categories = <int, Category>{
      for (final row in categoryRows)
        if (row['id'] != null) row['id'] as int: Category.fromMap(row),
    };
    final result = totals.entries
        .map((entry) {
          final category = entry.key == null ? null : categories[entry.key];
          return CategoryTotal(
            categoryId: entry.key,
            name: category?.name ?? 'Tanpa Kategori',
            type: type,
            total: entry.value,
          );
        })
        .where((item) => item.total != 0)
        .toList();
    result.sort((a, b) {
      final byTotal = b.total.compareTo(a.total);
      if (byTotal != 0) return byTotal;
      return a.name.compareTo(b.name);
    });
    return List.unmodifiable(result);
  }

  // ---------------------------------------------------------------------------
  // Validation & normalization
  // ---------------------------------------------------------------------------

  /// Returns a canonical, trimmed copy of [draft] or throws [ArgumentError].
  TransactionItem _normalize(TransactionItem draft) {
    final createdAt = truncateToMillis(draft.createdAt);

    switch (draft.type) {
      case TransactionType.expense:
        _requirePositiveAmount(draft.amount);
        _requireNonNegativeFee(draft.adminFee);
        _requireNoToWallet(draft);
        return draft.copyWith(
          toWalletId: null,
          note: _cleanText(draft.note),
          counterparty: _cleanText(draft.counterparty),
          reimburseStatus: null,
          linkedTransactionId: null,
          createdAt: createdAt,
        );

      case TransactionType.income:
        _requirePositiveAmount(draft.amount);
        if (draft.adminFee != 0) {
          throw ArgumentError('Biaya admin tidak berlaku untuk pemasukan.');
        }
        _requireNoToWallet(draft);
        return draft.copyWith(
          adminFee: 0,
          toWalletId: null,
          note: _cleanText(draft.note),
          counterparty: _cleanText(draft.counterparty),
          reimburseStatus: null,
          linkedTransactionId: null,
          createdAt: createdAt,
        );

      case TransactionType.transfer:
        _requirePositiveAmount(draft.amount);
        _requireNonNegativeFee(draft.adminFee);
        if (draft.toWalletId == null) {
          throw ArgumentError('Dompet tujuan wajib diisi untuk transfer.');
        }
        if (draft.toWalletId == draft.walletId) {
          throw ArgumentError('Dompet sumber dan tujuan tidak boleh sama.');
        }
        if (draft.categoryId != null) {
          throw ArgumentError('Transfer tidak menggunakan kategori.');
        }
        return draft.copyWith(
          categoryId: null,
          note: _cleanText(draft.note),
          counterparty: _cleanText(draft.counterparty),
          reimburseStatus: null,
          linkedTransactionId: null,
          createdAt: createdAt,
        );

      case TransactionType.reimburseOut:
        _requirePositiveAmount(draft.amount);
        _requireNonNegativeFee(draft.adminFee);
        _requireNoToWallet(draft);
        final counterparty = _cleanText(draft.counterparty);
        if (counterparty == null) {
          throw ArgumentError('Nama pihak yang di-reimburse wajib diisi.');
        }
        return draft.copyWith(
          note: _cleanText(draft.note),
          counterparty: counterparty,
          reimburseStatus: ReimburseStatus.pending,
          linkedTransactionId: null,
          createdAt: createdAt,
        );

      case TransactionType.reimburseIn:
        throw ArgumentError(
          'Transaksi reimburse masuk hanya dibuat melalui settleReimburse().',
        );

      case TransactionType.adjustment:
        if (draft.amount == 0) {
          throw ArgumentError('Nominal penyesuaian tidak boleh 0.');
        }
        if (draft.adminFee != 0) {
          throw ArgumentError(
            'Biaya admin tidak berlaku untuk penyesuaian saldo.',
          );
        }
        _requireNoToWallet(draft);
        if (draft.categoryId != null) {
          throw ArgumentError('Penyesuaian saldo tidak menggunakan kategori.');
        }
        return draft.copyWith(
          note: _cleanText(draft.note) ?? 'Penyesuaian saldo',
          counterparty: _cleanText(draft.counterparty),
          reimburseStatus: null,
          linkedTransactionId: null,
          createdAt: createdAt,
        );
    }
  }

  void _requirePositiveAmount(int amount) {
    if (amount <= 0) {
      throw ArgumentError('Nominal harus lebih dari Rp0.');
    }
  }

  void _requireNonNegativeFee(int adminFee) {
    if (adminFee < 0) {
      throw ArgumentError('Biaya admin tidak boleh negatif.');
    }
  }

  void _requireNoToWallet(TransactionItem draft) {
    if (draft.toWalletId != null) {
      throw ArgumentError('Dompet tujuan hanya berlaku untuk transfer.');
    }
  }

  String? _cleanText(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  void _ensureEditable(TransactionItem existing) {
    if (existing.type == TransactionType.reimburseIn) {
      throw StateError(
        'Transaksi reimburse masuk tidak dapat diedit. '
        'Hapus transaksi untuk membatalkan penyelesaian.',
      );
    }
    if (existing.type == TransactionType.reimburseOut &&
        existing.reimburseStatus == ReimburseStatus.settled) {
      throw StateError(
        'Reimburse yang sudah selesai tidak dapat diedit. '
        'Hapus transaksi untuk membatalkan penyelesaian.',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Balance effects
  // ---------------------------------------------------------------------------

  /// Net balance changes per wallet id for [tx]. [direction] `-1` returns the
  /// exact inverse (used for edits and deletes).
  Map<int, int> _balanceDeltas(TransactionItem tx, {int direction = 1}) {
    final deltas = <int, int>{};
    void add(int walletId, int delta) {
      deltas.update(walletId, (value) => value + delta, ifAbsent: () => delta);
    }

    switch (tx.type) {
      case TransactionType.expense:
        add(tx.walletId, -(tx.amount + tx.adminFee));
        break;
      case TransactionType.income:
        add(tx.walletId, tx.amount);
        break;
      case TransactionType.transfer:
        add(tx.walletId, -(tx.amount + tx.adminFee));
        add(tx.toWalletId!, tx.amount);
        break;
      case TransactionType.reimburseOut:
        add(tx.walletId, -(tx.amount + tx.adminFee));
        break;
      case TransactionType.reimburseIn:
        add(tx.walletId, tx.amount);
        break;
      case TransactionType.adjustment:
        add(tx.walletId, tx.amount);
        break;
    }

    if (direction == 1) return deltas;
    return {for (final entry in deltas.entries) entry.key: -entry.value};
  }

  /// Applies [deltas] to wallet balances inside [txn]. Uses `balance = balance
  /// + ?` so concurrent effects compose and missing wallets fail the whole
  /// transaction.
  Future<void> _applyDeltas(Transaction txn, Map<int, int> deltas) async {
    if (deltas.isEmpty) return;
    final now = toDbTimestamp(DateTime.now());
    for (final entry in deltas.entries) {
      if (entry.value == 0) continue;
      final updated = await txn.rawUpdate(
        'UPDATE ${DatabaseSchema.walletsTable} '
        'SET balance = balance + ?, updated_at = ? WHERE id = ?',
        [entry.value, now, entry.key],
      );
      if (updated == 0) {
        throw StateError('Dompet dengan id ${entry.key} tidak ditemukan.');
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Transaction-scoped lookups / validation
  // ---------------------------------------------------------------------------

  Future<TransactionItem?> _findById(DatabaseExecutor txn, int id) async {
    final rows = await txn.query(
      DatabaseSchema.transactionsTable,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : TransactionItem.fromMap(rows.first);
  }

  Future<TransactionItem?> _findLinkedSettlement(
    DatabaseExecutor txn,
    int reimburseTxId,
  ) async {
    final rows = await txn.query(
      DatabaseSchema.transactionsTable,
      where: 'type = ? AND linked_transaction_id = ?',
      whereArgs: [TransactionType.reimburseIn.dbValue, reimburseTxId],
      limit: 1,
    );
    return rows.isEmpty ? null : TransactionItem.fromMap(rows.first);
  }

  Future<Wallet> _requireWallet(DatabaseExecutor txn, int id) async {
    final rows = await txn.query(
      DatabaseSchema.walletsTable,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw StateError('Dompet dengan id $id tidak ditemukan.');
    }
    return Wallet.fromMap(rows.first);
  }

  Future<Category?> _findCategoryBySystemKey(
    DatabaseExecutor txn,
    String systemKey,
  ) async {
    final rows = await txn.query(
      DatabaseSchema.categoriesTable,
      where: 'system_key = ?',
      whereArgs: [systemKey],
      limit: 1,
    );
    return rows.isEmpty ? null : Category.fromMap(rows.first);
  }

  Future<void> _validateReferences(Transaction txn, TransactionItem tx) async {
    await _requireWallet(txn, tx.walletId);
    if (tx.toWalletId != null) {
      await _requireWallet(txn, tx.toWalletId!);
    }
    if (tx.categoryId != null) {
      final rows = await txn.query(
        DatabaseSchema.categoriesTable,
        where: 'id = ?',
        whereArgs: [tx.categoryId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError(
          'Kategori dengan id ${tx.categoryId} tidak ditemukan.',
        );
      }
      final category = Category.fromMap(rows.first);
      final expected = tx.type == TransactionType.income
          ? CategoryType.income
          : CategoryType.expense;
      if (category.type != expected) {
        throw ArgumentError(
          'Kategori "${category.name}" tidak sesuai dengan tipe transaksi '
          '${tx.type.dbValue}.',
        );
      }
    }
  }

  int _deletePriority(TransactionItem tx) =>
      tx.type == TransactionType.reimburseIn ? 0 : 1;
}

class _HabitAccumulator {
  _HabitAccumulator({
    required this.label,
    required this.categoryName,
    required this.iconKey,
  });

  final String label;
  final String categoryName;
  final String iconKey;
  int count = 0;
  int total = 0;
}

/// Builds the `AND ...` date-range fragment (from inclusive, to exclusive).
class _DateFilter {
  _DateFilter({DateTime? from, DateTime? to}) {
    final parts = <String>[];
    if (from != null) {
      parts.add('created_at >= ?');
      args.add(toDbTimestamp(from));
    }
    if (to != null) {
      parts.add('created_at < ?');
      args.add(toDbTimestamp(to));
    }
    clause = parts.isEmpty ? '' : ' AND ${parts.join(' AND ')}';
  }

  late final String clause;
  final List<Object?> args = <Object?>[];
}
