import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../db/database_schema.dart';
import '../models/quick_preset.dart';

/// Reads and writes editable quick-log presets.
class QuickPresetRepository {
  QuickPresetRepository(this._db);

  final AppDatabase _db;

  Future<List<QuickPreset>> getAll() async {
    final db = await _db.database;
    final rows = await db.query(
      DatabaseSchema.quickPresetsTable,
      orderBy: 'sort_order ASC, id ASC',
    );
    return rows.map(QuickPreset.fromMap).toList(growable: false);
  }

  Future<QuickPreset?> getById(int id) async {
    final db = await _db.database;
    final rows = await db.query(
      DatabaseSchema.quickPresetsTable,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : QuickPreset.fromMap(rows.first);
  }

  Future<QuickPreset> create({
    required String name,
    required int amount,
    required int walletId,
    int? categoryId,
    int? sortOrder,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Nama preset wajib diisi.');
    }
    if (amount <= 0) {
      throw ArgumentError('Nominal preset harus lebih dari Rp0.');
    }
    return _db.transaction((txn) async {
      await _requireWallet(txn, walletId);
      if (categoryId != null) {
        await _requireExpenseCategory(txn, categoryId);
      }

      final orderRows = await txn.rawQuery(
        'SELECT COALESCE(MAX(sort_order), -1) AS max_sort FROM ${DatabaseSchema.quickPresetsTable}',
      );
      final order =
          sortOrder ?? ((orderRows.first['max_sort'] as int? ?? -1) + 1);

      final preset = QuickPreset(
        name: trimmedName,
        amount: amount,
        walletId: walletId,
        categoryId: categoryId,
        sortOrder: order,
      );
      final id = await txn.insert(
        DatabaseSchema.quickPresetsTable,
        preset.toMap(),
      );
      return preset.copyWith(id: id);
    });
  }

  Future<QuickPreset> update(QuickPreset preset) async {
    final id = preset.id;
    if (id == null) {
      throw ArgumentError('Preset harus memiliki id untuk diperbarui.');
    }
    final trimmedName = preset.name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Nama preset wajib diisi.');
    }
    if (preset.amount <= 0) {
      throw ArgumentError('Nominal preset harus lebih dari Rp0.');
    }
    return _db.transaction((txn) async {
      final rows = await txn.query(
        DatabaseSchema.quickPresetsTable,
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('Preset tidak ditemukan.');
      }
      await _requireWallet(txn, preset.walletId);
      if (preset.categoryId != null) {
        await _requireExpenseCategory(txn, preset.categoryId!);
      }

      final updated = preset.copyWith(name: trimmedName);
      await txn.update(
        DatabaseSchema.quickPresetsTable,
        {
          'name': updated.name,
          'amount': updated.amount,
          'wallet_id': updated.walletId,
          'category_id': updated.categoryId,
          'sort_order': updated.sortOrder,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      return updated;
    });
  }

  /// Persists the given display order atomically, assigning `sort_order`
  /// sequentially from 0.
  Future<void> reorder(List<QuickPreset> ordered) {
    return _db.transaction((txn) async {
      for (var i = 0; i < ordered.length; i++) {
        final preset = ordered[i];
        final id = preset.id;
        if (id == null) {
          throw ArgumentError(
            'Semua preset harus memiliki id untuk diurutkan.',
          );
        }
        final updated = await txn.update(
          DatabaseSchema.quickPresetsTable,
          {'sort_order': i},
          where: 'id = ?',
          whereArgs: [id],
        );
        if (updated == 0) {
          throw StateError('Preset dengan id $id tidak ditemukan.');
        }
      }
    });
  }

  Future<void> delete(int id) {
    return _db.transaction((txn) async {
      final deleted = await txn.delete(
        DatabaseSchema.quickPresetsTable,
        where: 'id = ?',
        whereArgs: [id],
      );
      if (deleted == 0) {
        throw StateError('Preset tidak ditemukan.');
      }
    });
  }

  Future<void> _requireWallet(DatabaseExecutor txn, int walletId) async {
    final rows = await txn.query(
      DatabaseSchema.walletsTable,
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [walletId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw StateError('Dompet dengan id $walletId tidak ditemukan.');
    }
  }

  Future<void> _requireExpenseCategory(
    DatabaseExecutor txn,
    int categoryId,
  ) async {
    final rows = await txn.query(
      DatabaseSchema.categoriesTable,
      columns: ['id', 'name', 'type'],
      where: 'id = ?',
      whereArgs: [categoryId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw StateError('Kategori dengan id $categoryId tidak ditemukan.');
    }
    if (rows.first['type'] != 'expense') {
      throw ArgumentError(
        'Preset hanya dapat menggunakan kategori pengeluaran.',
      );
    }
  }
}
