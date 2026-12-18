/// SQLite schema for Arta (version 1).
///
/// All currency columns (`balance`, `amount`, `admin_fee`) are strictly
/// `INTEGER` in Rupiah — never `REAL`.
abstract final class DatabaseSchema {
  static const int version = 2;

  static const String walletsTable = 'wallets';
  static const String categoriesTable = 'categories';
  static const String transactionsTable = 'transactions';
  static const String quickPresetsTable = 'quick_presets';
  static const String settingsTable = 'settings';

  static const List<String> createStatements = [
    '''
    CREATE TABLE $walletsTable (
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
    ''',
    '''
    CREATE TABLE $categoriesTable (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      type TEXT NOT NULL CHECK (type IN ('expense', 'income')),
      icon_key TEXT NOT NULL DEFAULT 'category',
      sort_order INTEGER NOT NULL DEFAULT 0,
      system_key TEXT UNIQUE,
      UNIQUE (name, type)
    )
    ''',
    '''
    CREATE TABLE $transactionsTable (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      type TEXT NOT NULL CHECK (type IN (
        'expense', 'income', 'transfer',
        'reimburse_out', 'reimburse_in', 'adjustment'
      )),
      amount INTEGER NOT NULL,
      admin_fee INTEGER NOT NULL DEFAULT 0 CHECK (admin_fee >= 0),
      wallet_id INTEGER NOT NULL REFERENCES $walletsTable(id) ON DELETE RESTRICT,
      to_wallet_id INTEGER REFERENCES $walletsTable(id) ON DELETE RESTRICT,
      category_id INTEGER REFERENCES $categoriesTable(id) ON DELETE RESTRICT,
      note TEXT,
      counterparty TEXT,
      reimburse_status TEXT CHECK (
        reimburse_status IS NULL OR reimburse_status IN ('pending', 'settled')
      ),
      linked_transaction_id INTEGER REFERENCES $transactionsTable(id) ON DELETE SET NULL,
      created_at TEXT NOT NULL,
      CHECK (type = 'adjustment' OR amount > 0),
      CHECK (type <> 'adjustment' OR amount <> 0),
      CHECK (type <> 'transfer' OR (to_wallet_id IS NOT NULL AND to_wallet_id <> wallet_id))
    )
    ''',
    '''
    CREATE TABLE $quickPresetsTable (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      amount INTEGER NOT NULL CHECK (amount > 0),
      wallet_id INTEGER NOT NULL REFERENCES $walletsTable(id) ON DELETE CASCADE,
      category_id INTEGER REFERENCES $categoriesTable(id) ON DELETE SET NULL,
      sort_order INTEGER NOT NULL DEFAULT 0
    )
    ''',
    '''
    CREATE TABLE $settingsTable (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL
    )
    ''',
    'CREATE INDEX idx_transactions_created_at ON $transactionsTable(created_at)',
    'CREATE INDEX idx_transactions_wallet_id ON $transactionsTable(wallet_id)',
    'CREATE INDEX idx_transactions_to_wallet_id ON $transactionsTable(to_wallet_id)',
    'CREATE INDEX idx_transactions_type ON $transactionsTable(type)',
    'CREATE INDEX idx_transactions_linked ON $transactionsTable(linked_transaction_id)',
  ];

  /// Forward migrations keyed by the version they upgrade *to*.
  ///
  /// Version 1 is the initial schema.
  ///
  /// Version 2 adds the `settings` key-value table used for lightweight
  /// first-launch state such as whether onboarding has been completed.
  static const Map<int, List<String>> migrations = <int, List<String>>{
    2: [
      '''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
      ''',
    ],
  };
}
