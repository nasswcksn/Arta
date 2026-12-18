import '../db/app_database.dart';
import '../db/database_schema.dart';
import '../db/db_timestamp.dart';
import '../models/wallet.dart';

/// Reads and writes wallets. Balance changes only happen inside
/// `TransactionRepository` (transactions, reimbursements, reconciliation).
class WalletRepository {
  WalletRepository(this._db);

  final AppDatabase _db;

  Future<List<Wallet>> getAll() async {
    final db = await _db.database;
    final rows = await db.query(
      DatabaseSchema.walletsTable,
      orderBy: 'sort_order ASC, id ASC',
    );
    return rows.map(Wallet.fromMap).toList(growable: false);
  }

  Future<List<Wallet>> getByGroup(WalletGroup group) async {
    final db = await _db.database;
    final rows = await db.query(
      DatabaseSchema.walletsTable,
      where: 'group_name = ?',
      whereArgs: [group.name],
      orderBy: 'sort_order ASC, id ASC',
    );
    return rows.map(Wallet.fromMap).toList(growable: false);
  }

  Future<Wallet?> getById(int id) async {
    final db = await _db.database;
    final rows = await db.query(
      DatabaseSchema.walletsTable,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : Wallet.fromMap(rows.first);
  }

  /// Sum of every wallet balance (integer Rupiah).
  Future<int> getTotalBalance() async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(balance), 0) AS total FROM ${DatabaseSchema.walletsTable}',
    );
    return rows.first['total'] as int? ?? 0;
  }

  /// Creates a wallet with a zero balance.
  Future<Wallet> create({
    required String name,
    required WalletGroup group,
    String? colorHex,
    String? iconKey,
    int? sortOrder,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Nama dompet wajib diisi.');
    }
    return _db.transaction((txn) async {
      final duplicate = await txn.query(
        DatabaseSchema.walletsTable,
        columns: ['id'],
        where: 'LOWER(name) = LOWER(?)',
        whereArgs: [trimmedName],
        limit: 1,
      );
      if (duplicate.isNotEmpty) {
        throw ArgumentError('Dompet dengan nama "$trimmedName" sudah ada.');
      }

      final orderRows = await txn.rawQuery(
        'SELECT COALESCE(MAX(sort_order), -1) AS max_sort FROM ${DatabaseSchema.walletsTable}',
      );
      final order =
          sortOrder ?? ((orderRows.first['max_sort'] as int? ?? -1) + 1);

      final now = truncateToMillis(DateTime.now());
      final wallet = Wallet(
        name: trimmedName,
        group: group,
        balance: 0,
        colorHex:
            colorHex ??
            switch (group) {
              WalletGroup.cash => '#082E20',
              WalletGroup.ewallet => '#148F64',
              WalletGroup.bank => '#0EA5E9',
            },
        iconKey: iconKey ?? 'wallet',
        sortOrder: order,
        createdAt: now,
        updatedAt: now,
      );
      final id = await txn.insert(DatabaseSchema.walletsTable, wallet.toMap());
      return wallet.copyWith(id: id);
    });
  }

  /// Updates wallet metadata (name, group, color, icon, order).
  ///
  /// The balance is intentionally preserved from the database; it can only be
  /// changed through transactions or `TransactionRepository.reconcileWallet`.
  Future<Wallet> update(Wallet wallet) async {
    final id = wallet.id;
    if (id == null) {
      throw ArgumentError('Dompet harus memiliki id untuk diperbarui.');
    }
    final trimmedName = wallet.name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Nama dompet wajib diisi.');
    }
    return _db.transaction((txn) async {
      final rows = await txn.query(
        DatabaseSchema.walletsTable,
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('Dompet tidak ditemukan.');
      }
      final current = Wallet.fromMap(rows.first);

      final duplicate = await txn.query(
        DatabaseSchema.walletsTable,
        columns: ['id'],
        where: 'LOWER(name) = LOWER(?) AND id <> ?',
        whereArgs: [trimmedName, id],
        limit: 1,
      );
      if (duplicate.isNotEmpty) {
        throw ArgumentError('Dompet dengan nama "$trimmedName" sudah ada.');
      }

      final now = truncateToMillis(DateTime.now());
      final updated = wallet.copyWith(
        name: trimmedName,
        balance: current.balance,
        createdAt: current.createdAt,
        updatedAt: now,
      );
      await txn.update(
        DatabaseSchema.walletsTable,
        {
          'name': updated.name,
          'group_name': updated.group.name,
          'color_hex': updated.colorHex,
          'icon_key': updated.iconKey,
          'sort_order': updated.sortOrder,
          'updated_at': toDbTimestamp(now),
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      return updated;
    });
  }

  /// Sets the starting balances for one or more wallets atomically.
  ///
  /// Used during first-run onboarding so the opening balances do not appear as
  /// income transactions in history or analytics.
  Future<void> applyStartingBalances(Map<int, int> balances) {
    return _db.transaction((txn) async {
      final now = toDbTimestamp(truncateToMillis(DateTime.now()));
      for (final entry in balances.entries) {
        if (entry.value < 0) {
          throw ArgumentError('Saldo awal tidak boleh negatif.');
        }
        final updated = await txn.update(
          DatabaseSchema.walletsTable,
          {'balance': entry.value, 'updated_at': now},
          where: 'id = ?',
          whereArgs: [entry.key],
        );
        if (updated == 0) {
          throw StateError('Dompet tidak ditemukan.');
        }
      }
    });
  }

  /// Deletes a wallet that has no transactions. Its quick presets are removed
  /// by the `ON DELETE CASCADE` foreign key.
  Future<void> delete(int id) {
    return _db.transaction((txn) async {
      final refs = await txn.rawQuery(
        'SELECT COUNT(*) AS count FROM ${DatabaseSchema.transactionsTable} '
        'WHERE wallet_id = ? OR to_wallet_id = ?',
        [id, id],
      );
      if ((refs.first['count'] as int? ?? 0) > 0) {
        throw StateError(
          'Dompet masih memiliki riwayat transaksi dan tidak dapat dihapus.',
        );
      }
      final deleted = await txn.delete(
        DatabaseSchema.walletsTable,
        where: 'id = ?',
        whereArgs: [id],
      );
      if (deleted == 0) {
        throw StateError('Dompet tidak ditemukan.');
      }
    });
  }
}
