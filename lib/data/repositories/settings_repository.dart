import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../db/database_schema.dart';

/// Key-value store for small app preferences persisted alongside the ledger.
class SettingsRepository {
  SettingsRepository(this._db);

  final AppDatabase _db;

  static const String onboardingCompleteKey = 'onboarding_complete';
  static const String amountsHiddenKey = 'amounts_hidden';

  Future<String?> read(String key) async {
    final db = await _db.database;
    final rows = await db.query(
      DatabaseSchema.settingsTable,
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> write(String key, String value) async {
    final db = await _db.database;
    await db.insert(DatabaseSchema.settingsTable, {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<bool> isOnboardingComplete() async {
    return await read(onboardingCompleteKey) == '1';
  }

  Future<void> markOnboardingComplete() {
    return write(onboardingCompleteKey, '1');
  }

  Future<bool> isAmountsHidden() async {
    return await read(amountsHiddenKey) == '1';
  }

  Future<void> setAmountsHidden(bool hidden) {
    return write(amountsHiddenKey, hidden ? '1' : '0');
  }
}
