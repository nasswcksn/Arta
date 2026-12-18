import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'database_schema.dart';
import 'db_timestamp.dart';

/// Owns the local SQLite database and its lifecycle.
///
/// The database is opened lazily on first use. Production uses sqflite's
/// platform factory and the app's databases directory; tests inject
/// `databaseFactoryFfi` together with [inMemoryDatabasePath].
class AppDatabase {
  AppDatabase({
    this.factory,
    this.databasePath,
    this.fileName = defaultFileName,
  });

  static const String defaultFileName = 'arta.db';
  static const int version = DatabaseSchema.version;

  /// Platform database factory; `null` uses sqflite's default factory.
  final DatabaseFactory? factory;

  /// Explicit database path; `null` uses `<databasesPath>/<fileName>`.
  final String? databasePath;
  final String fileName;

  Database? _database;
  Future<Database>? _opening;

  /// The open database, opening it on first access.
  Future<Database> get database async {
    final existing = _database;
    if (existing != null) return existing;
    final opening = _opening ??= _open();
    try {
      final db = await opening;
      _database = db;
      return db;
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  /// Runs [action] inside a single SQLite transaction.
  ///
  /// Every write/edit/delete in the repositories goes through here (or
  /// `db.transaction` directly) so multi-step mutations are atomic: if any
  /// step throws, SQLite rolls back the whole unit of work.
  Future<T> transaction<T>(Future<T> Function(Transaction txn) action) async {
    final db = await database;
    return db.transaction(action);
  }

  /// Closes the database (used on app teardown and between tests).
  Future<void> close() async {
    final db = _database;
    _database = null;
    _opening = null;
    if (db != null) {
      await db.close();
    }
  }

  Future<Database> _open() async {
    final factory = this.factory ?? databaseFactory;
    final path =
        databasePath ?? p.join(await factory.getDatabasesPath(), fileName);
    return factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: version,
        singleInstance: false,
        onConfigure: (db) async {
          // Foreign keys are enabled in onOpen, after onCreate/onUpgrade, so
          // schema migrations can rebuild tables without tripping child FKs.
          await db.execute('PRAGMA foreign_keys = OFF');
        },
        onOpen: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
  }

  Future<void> _onCreate(Database db, int newVersion) async {
    for (final statement in DatabaseSchema.createStatements) {
      await db.execute(statement);
    }
    await _seedDefaults(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    for (var v = oldVersion + 1; v <= newVersion; v++) {
      final steps = DatabaseSchema.migrations[v];
      if (steps == null) continue;
      for (final statement in steps) {
        await db.execute(statement);
      }
    }
  }

  /// Seeds Arta's default wallets, categories, and quick-log presets.
  ///
  /// Runs inside sqflite's creation transaction, so either every seed row is
  /// written or the database creation fails as a whole.
  Future<void> _seedDefaults(DatabaseExecutor db) async {
    final now = toDbTimestamp(DateTime.now());

    Future<int> insertWallet({
      required String name,
      required String group,
      required String colorHex,
      required String iconKey,
      required int sortOrder,
    }) {
      return db.insert(DatabaseSchema.walletsTable, {
        'name': name,
        'group_name': group,
        'balance': 0,
        'color_hex': colorHex,
        'icon_key': iconKey,
        'sort_order': sortOrder,
        'created_at': now,
        'updated_at': now,
      });
    }

    // 6 default wallets in 2 groups: cash and e-wallet.
    final dompetId = await insertWallet(
      name: 'Dompet',
      group: 'cash',
      colorHex: '#082E20',
      iconKey: 'account_balance_wallet',
      sortOrder: 0,
    );
    await insertWallet(
      name: 'Dompet Cadangan',
      group: 'cash',
      colorHex: '#4A6B61',
      iconKey: 'savings',
      sortOrder: 1,
    );
    await insertWallet(
      name: 'GoPay',
      group: 'ewallet',
      colorHex: '#148F64',
      iconKey: 'wallet',
      sortOrder: 2,
    );
    await insertWallet(
      name: 'DANA',
      group: 'ewallet',
      colorHex: '#0B6E4A',
      iconKey: 'wallet',
      sortOrder: 3,
    );
    await insertWallet(
      name: 'ShopeePay',
      group: 'ewallet',
      colorHex: '#EE4D2D',
      iconKey: 'shopping_bag',
      sortOrder: 4,
    );
    await insertWallet(
      name: 'OVO',
      group: 'ewallet',
      colorHex: '#063F2A',
      iconKey: 'wallet',
      sortOrder: 5,
    );

    Future<int> insertCategory({
      required String name,
      required String type,
      required String iconKey,
      required int sortOrder,
      String? systemKey,
    }) {
      return db.insert(DatabaseSchema.categoriesTable, {
        'name': name,
        'type': type,
        'icon_key': iconKey,
        'sort_order': sortOrder,
        'system_key': systemKey,
      });
    }

    // Default expense categories.
    await insertCategory(
      name: 'Makan & Jajan',
      type: 'expense',
      iconKey: 'restaurant',
      sortOrder: 0,
    );
    final transportasiId = await insertCategory(
      name: 'Transportasi',
      type: 'expense',
      iconKey: 'directions_car',
      sortOrder: 1,
    );
    await insertCategory(
      name: 'Servis & Kendaraan',
      type: 'expense',
      iconKey: 'build',
      sortOrder: 2,
    );
    await insertCategory(
      name: 'Digital & Pulsa',
      type: 'expense',
      iconKey: 'smartphone',
      sortOrder: 3,
    );
    await insertCategory(
      name: 'Hobi & Lifestyle',
      type: 'expense',
      iconKey: 'sports_esports',
      sortOrder: 4,
    );
    final sodaqohId = await insertCategory(
      name: 'Sodaqoh & Sosial',
      type: 'expense',
      iconKey: 'volunteer_activism',
      sortOrder: 5,
    );
    await insertCategory(
      name: 'Biaya Admin',
      type: 'expense',
      iconKey: 'receipt_long',
      sortOrder: 6,
      systemKey: 'admin_fee',
    );
    await insertCategory(
      name: 'Lain-lain',
      type: 'expense',
      iconKey: 'more_horiz',
      sortOrder: 7,
    );

    // Default income categories.
    await insertCategory(
      name: 'Uang Saku',
      type: 'income',
      iconKey: 'payments',
      sortOrder: 0,
    );
    await insertCategory(
      name: 'THR & Hadiah',
      type: 'income',
      iconKey: 'card_giftcard',
      sortOrder: 1,
    );
    await insertCategory(
      name: 'Project',
      type: 'income',
      iconKey: 'work',
      sortOrder: 2,
    );
    await insertCategory(
      name: 'Lain-lain',
      type: 'income',
      iconKey: 'more_horiz',
      sortOrder: 3,
    );

    // 3 editable quick-log presets, all linked to "Dompet".
    Future<void> insertPreset({
      required String name,
      required int amount,
      required int? categoryId,
      required int sortOrder,
    }) {
      return db.insert(DatabaseSchema.quickPresetsTable, {
        'name': name,
        'amount': amount,
        'wallet_id': dompetId,
        'category_id': categoryId,
        'sort_order': sortOrder,
      });
    }

    await insertPreset(
      name: 'Parkir 2k',
      amount: 2000,
      categoryId: transportasiId,
      sortOrder: 0,
    );
    await insertPreset(
      name: 'Bensin 20k',
      amount: 20000,
      categoryId: transportasiId,
      sortOrder: 1,
    );
    await insertPreset(
      name: 'Sodaqoh 5k',
      amount: 5000,
      categoryId: sodaqohId,
      sortOrder: 2,
    );
  }
}
