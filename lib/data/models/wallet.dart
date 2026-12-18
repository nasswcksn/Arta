import '../db/db_timestamp.dart';

/// Groups shown as sections on the Dompet screen and onboarding.
enum WalletGroup {
  cash('Tunai'),
  ewallet('E-Wallet'),
  bank('Bank');

  const WalletGroup(this.label);

  /// Indonesian display label.
  final String label;

  static WalletGroup fromDb(String value) {
    for (final group in WalletGroup.values) {
      if (group.name == value) return group;
    }
    throw ArgumentError.value(value, 'group_name', 'Grup dompet tidak dikenal');
  }

  /// Lenient parser used by migration input (`"bank"`, `"Bank"`, `"rekening"`,
  /// `"cash"`, `"tunai"`, `"e-wallet"`, ...). Falls back to [cash].
  static WalletGroup parse(String? raw) {
    final value = (raw ?? '').trim().toLowerCase();
    if (value == 'bank' ||
        value == 'rekening' ||
        value == 'bank account' ||
        value == 'akun bank' ||
        value == 'tabungan') {
      return WalletGroup.bank;
    }
    if (value == 'ewallet' ||
        value == 'e-wallet' ||
        value == 'e wallet' ||
        value == 'dompet digital' ||
        value == 'digital') {
      return WalletGroup.ewallet;
    }
    return WalletGroup.cash;
  }
}

/// A wallet (cash pocket or e-wallet) holding an integer Rupiah [balance].
class Wallet {
  const Wallet({
    this.id,
    required this.name,
    required this.group,
    this.balance = 0,
    this.colorHex = '#148F64',
    this.iconKey = 'wallet',
    this.sortOrder = 0,
    required this.createdAt,
    this.updatedAt,
  });

  final int? id;
  final String name;
  final WalletGroup group;

  /// Current balance in whole Rupiah (SQLite `INTEGER`).
  final int balance;
  final String colorHex;
  final String iconKey;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime? updatedAt;

  bool get isCash => group == WalletGroup.cash;
  bool get isEwallet => group == WalletGroup.ewallet;
  bool get isBank => group == WalletGroup.bank;

  Wallet copyWith({
    int? id,
    String? name,
    WalletGroup? group,
    int? balance,
    String? colorHex,
    String? iconKey,
    int? sortOrder,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Wallet(
      id: id ?? this.id,
      name: name ?? this.name,
      group: group ?? this.group,
      balance: balance ?? this.balance,
      colorHex: colorHex ?? this.colorHex,
      iconKey: iconKey ?? this.iconKey,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'group_name': group.name,
      'balance': balance,
      'color_hex': colorHex,
      'icon_key': iconKey,
      'sort_order': sortOrder,
      'created_at': toDbTimestamp(createdAt),
      'updated_at': toDbTimestamp(updatedAt ?? createdAt),
    };
  }

  factory Wallet.fromMap(Map<String, Object?> map) {
    return Wallet(
      id: map['id'] as int?,
      name: map['name'] as String,
      group: WalletGroup.fromDb(map['group_name'] as String),
      balance: map['balance'] as int,
      colorHex: map['color_hex'] as String? ?? '#148F64',
      iconKey: map['icon_key'] as String? ?? 'wallet',
      sortOrder: map['sort_order'] as int? ?? 0,
      createdAt: fromDbTimestamp(map['created_at'] as String),
      updatedAt: map['updated_at'] == null
          ? null
          : fromDbTimestamp(map['updated_at'] as String),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Wallet &&
        other.id == id &&
        other.name == name &&
        other.group == group &&
        other.balance == balance &&
        other.colorHex == colorHex &&
        other.iconKey == iconKey &&
        other.sortOrder == sortOrder &&
        other.createdAt.millisecondsSinceEpoch ==
            createdAt.millisecondsSinceEpoch &&
        other.updatedAt?.millisecondsSinceEpoch ==
            updatedAt?.millisecondsSinceEpoch;
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    group,
    balance,
    colorHex,
    iconKey,
    sortOrder,
    createdAt.millisecondsSinceEpoch,
    updatedAt?.millisecondsSinceEpoch,
  );

  @override
  String toString() => 'Wallet(id: $id, name: $name, balance: $balance)';
}
