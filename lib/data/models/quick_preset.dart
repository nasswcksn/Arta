/// An editable quick-log preset (e.g. "Parkir 2k" — Rp2.000 from Dompet).
class QuickPreset {
  const QuickPreset({
    this.id,
    required this.name,
    required this.amount,
    required this.walletId,
    this.categoryId,
    this.sortOrder = 0,
  });

  final int? id;
  final String name;

  /// Default expense amount in whole Rupiah (SQLite `INTEGER`).
  final int amount;
  final int walletId;
  final int? categoryId;
  final int sortOrder;

  QuickPreset copyWith({
    int? id,
    String? name,
    int? amount,
    int? walletId,
    int? categoryId,
    int? sortOrder,
  }) {
    return QuickPreset(
      id: id ?? this.id,
      name: name ?? this.name,
      amount: amount ?? this.amount,
      walletId: walletId ?? this.walletId,
      categoryId: categoryId ?? this.categoryId,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'amount': amount,
      'wallet_id': walletId,
      'category_id': categoryId,
      'sort_order': sortOrder,
    };
  }

  factory QuickPreset.fromMap(Map<String, Object?> map) {
    return QuickPreset(
      id: map['id'] as int?,
      name: map['name'] as String,
      amount: map['amount'] as int,
      walletId: map['wallet_id'] as int,
      categoryId: map['category_id'] as int?,
      sortOrder: map['sort_order'] as int? ?? 0,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is QuickPreset &&
        other.id == id &&
        other.name == name &&
        other.amount == amount &&
        other.walletId == walletId &&
        other.categoryId == categoryId &&
        other.sortOrder == sortOrder;
  }

  @override
  int get hashCode =>
      Object.hash(id, name, amount, walletId, categoryId, sortOrder);

  @override
  String toString() =>
      'QuickPreset(id: $id, name: $name, amount: $amount, walletId: $walletId)';
}
