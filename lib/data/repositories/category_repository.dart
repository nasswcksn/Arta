import '../db/app_database.dart';
import '../db/database_schema.dart';
import '../models/category.dart';

/// Reads and writes categories.
class CategoryRepository {
  CategoryRepository(this._db);

  final AppDatabase _db;

  Future<List<Category>> getAll() async {
    final db = await _db.database;
    final rows = await db.query(
      DatabaseSchema.categoriesTable,
      orderBy: "CASE WHEN type = 'expense' THEN 0 ELSE 1 END, sort_order ASC, id ASC",
    );
    return rows.map(Category.fromMap).toList(growable: false);
  }

  Future<List<Category>> getByType(CategoryType type) async {
    final db = await _db.database;
    final rows = await db.query(
      DatabaseSchema.categoriesTable,
      where: 'type = ?',
      whereArgs: [type.name],
      orderBy: 'sort_order ASC, id ASC',
    );
    return rows.map(Category.fromMap).toList(growable: false);
  }

  Future<Category?> getById(int id) async {
    final db = await _db.database;
    final rows = await db.query(
      DatabaseSchema.categoriesTable,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : Category.fromMap(rows.first);
  }

  Future<Category?> getBySystemKey(String systemKey) async {
    final db = await _db.database;
    final rows = await db.query(
      DatabaseSchema.categoriesTable,
      where: 'system_key = ?',
      whereArgs: [systemKey],
      limit: 1,
    );
    return rows.isEmpty ? null : Category.fromMap(rows.first);
  }

  Future<int> getAdminFeeCategoryId() async {
    final category = await getBySystemKey(Category.adminFeeSystemKey);
    if (category == null) {
      throw StateError('Kategori sistem "Biaya Admin" tidak ditemukan.');
    }
    return category.id!;
  }

  Future<Category?> findByName(String name, CategoryType type) async {
    final db = await _db.database;
    final rows = await db.query(
      DatabaseSchema.categoriesTable,
      where: 'LOWER(name) = LOWER(?) AND type = ?',
      whereArgs: [name.trim(), type.name],
      limit: 1,
    );
    return rows.isEmpty ? null : Category.fromMap(rows.first);
  }

  Future<Category> create({
    required String name,
    required CategoryType type,
    String iconKey = 'category',
    int? sortOrder,
    String? systemKey,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Nama kategori wajib diisi.');
    }
    return _db.transaction((txn) async {
      final duplicate = await txn.query(
        DatabaseSchema.categoriesTable,
        columns: ['id'],
        where: 'LOWER(name) = LOWER(?) AND type = ?',
        whereArgs: [trimmedName, type.name],
        limit: 1,
      );
      if (duplicate.isNotEmpty) {
        throw ArgumentError(
          'Kategori "$trimmedName" sudah ada untuk ${type.label.toLowerCase()}.',
        );
      }

      final orderRows = await txn.rawQuery(
        'SELECT COALESCE(MAX(sort_order), -1) AS max_sort '
        'FROM ${DatabaseSchema.categoriesTable} WHERE type = ?',
        [type.name],
      );
      final order =
          sortOrder ?? ((orderRows.first['max_sort'] as int? ?? -1) + 1);

      final category = Category(
        name: trimmedName,
        type: type,
        iconKey: iconKey,
        sortOrder: order,
        systemKey: systemKey,
      );
      final id = await txn.insert(
        DatabaseSchema.categoriesTable,
        category.toMap(),
      );
      return category.copyWith(id: id);
    });
  }

  /// Updates name, icon, and order. A category's [Category.type] is immutable
  /// because existing transactions and presets depend on it.
  Future<Category> update(Category category) async {
    final id = category.id;
    if (id == null) {
      throw ArgumentError('Kategori harus memiliki id untuk diperbarui.');
    }
    final trimmedName = category.name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Nama kategori wajib diisi.');
    }
    return _db.transaction((txn) async {
      final rows = await txn.query(
        DatabaseSchema.categoriesTable,
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('Kategori tidak ditemukan.');
      }
      final current = Category.fromMap(rows.first);
      if (category.type != current.type) {
        throw StateError('Tipe kategori tidak dapat diubah.');
      }
      if (category.systemKey != current.systemKey) {
        throw StateError('Kunci sistem kategori tidak dapat diubah.');
      }

      final duplicate = await txn.query(
        DatabaseSchema.categoriesTable,
        columns: ['id'],
        where: 'LOWER(name) = LOWER(?) AND type = ? AND id <> ?',
        whereArgs: [trimmedName, current.type.name, id],
        limit: 1,
      );
      if (duplicate.isNotEmpty) {
        throw ArgumentError(
          'Kategori "$trimmedName" sudah ada untuk ${current.type.label.toLowerCase()}.',
        );
      }

      final updated = category.copyWith(name: trimmedName);
      await txn.update(
        DatabaseSchema.categoriesTable,
        {
          'name': updated.name,
          'icon_key': updated.iconKey,
          'sort_order': updated.sortOrder,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      return updated;
    });
  }

  /// Deletes a category that is not a built-in system category and is not
  /// referenced by any transaction. Quick presets referencing it are cleared
  /// via `ON DELETE SET NULL`.
  Future<void> delete(int id) {
    return _db.transaction((txn) async {
      final rows = await txn.query(
        DatabaseSchema.categoriesTable,
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('Kategori tidak ditemukan.');
      }
      final category = Category.fromMap(rows.first);
      if (category.systemKey != null) {
        throw StateError(
          'Kategori bawaan sistem "${category.name}" tidak dapat dihapus.',
        );
      }
      final refs = await txn.rawQuery(
        'SELECT COUNT(*) AS count FROM ${DatabaseSchema.transactionsTable} WHERE category_id = ?',
        [id],
      );
      if ((refs.first['count'] as int? ?? 0) > 0) {
        throw StateError(
          'Kategori masih digunakan oleh transaksi dan tidak dapat dihapus.',
        );
      }
      await txn.delete(
        DatabaseSchema.categoriesTable,
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }
}
