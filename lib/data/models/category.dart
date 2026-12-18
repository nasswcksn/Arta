/// Whether a category groups spending or income.
enum CategoryType {
  expense('Pengeluaran'),
  income('Pemasukan');

  const CategoryType(this.label);

  /// Indonesian display label.
  final String label;

  static CategoryType fromDb(String value) {
    for (final type in CategoryType.values) {
      if (type.name == value) return type;
    }
    throw ArgumentError.value(value, 'type', 'Tipe kategori tidak dikenal');
  }
}

/// A spending or income category.
class Category {
  const Category({
    this.id,
    required this.name,
    required this.type,
    this.iconKey = 'category',
    this.sortOrder = 0,
    this.systemKey,
  });

  /// System key for the built-in "Biaya Admin" expense category.
  ///
  /// Transfer/reimburse admin fees are reported under the category carrying
  /// this key, even if the user renames it.
  static const String adminFeeSystemKey = 'admin_fee';

  final int? id;
  final String name;
  final CategoryType type;
  final String iconKey;
  final int sortOrder;

  /// Non-null for built-in categories that the accounting engine relies on.
  final String? systemKey;

  bool get isExpense => type == CategoryType.expense;
  bool get isIncome => type == CategoryType.income;
  bool get isAdminFeeCategory => systemKey == adminFeeSystemKey;

  Category copyWith({
    int? id,
    String? name,
    CategoryType? type,
    String? iconKey,
    int? sortOrder,
    String? systemKey,
  }) {
    return Category(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      iconKey: iconKey ?? this.iconKey,
      sortOrder: sortOrder ?? this.sortOrder,
      systemKey: systemKey ?? this.systemKey,
    );
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'type': type.name,
      'icon_key': iconKey,
      'sort_order': sortOrder,
      'system_key': systemKey,
    };
  }

  factory Category.fromMap(Map<String, Object?> map) {
    return Category(
      id: map['id'] as int?,
      name: map['name'] as String,
      type: CategoryType.fromDb(map['type'] as String),
      iconKey: map['icon_key'] as String? ?? 'category',
      sortOrder: map['sort_order'] as int? ?? 0,
      systemKey: map['system_key'] as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Category &&
        other.id == id &&
        other.name == name &&
        other.type == type &&
        other.iconKey == iconKey &&
        other.sortOrder == sortOrder &&
        other.systemKey == systemKey;
  }

  @override
  int get hashCode =>
      Object.hash(id, name, type, iconKey, sortOrder, systemKey);

  @override
  String toString() => 'Category(id: $id, name: $name, type: ${type.name})';
}
