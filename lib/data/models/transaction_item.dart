import '../db/db_timestamp.dart';

/// Ledger entry types supported by the accounting engine.
enum TransactionType {
  expense('expense', 'Pengeluaran'),
  income('income', 'Pemasukan'),
  transfer('transfer', 'Transfer'),
  reimburseOut('reimburse_out', 'Reimburse Keluar'),
  reimburseIn('reimburse_in', 'Reimburse Masuk'),
  adjustment('adjustment', 'Penyesuaian Saldo');

  const TransactionType(this.dbValue, this.label);

  /// Value persisted in SQLite.
  final String dbValue;

  /// Indonesian display label.
  final String label;

  static TransactionType fromDb(String value) {
    for (final type in TransactionType.values) {
      if (type.dbValue == value) return type;
    }
    throw ArgumentError.value(value, 'type', 'Tipe transaksi tidak dikenal');
  }

  bool get isReimburse =>
      this == TransactionType.reimburseOut ||
      this == TransactionType.reimburseIn;

  /// Types whose value leaves the source wallet (and may carry an admin fee).
  bool get isOutflow =>
      this == TransactionType.expense ||
      this == TransactionType.transfer ||
      this == TransactionType.reimburseOut;
}

/// Settlement state of a reimbursement.
enum ReimburseStatus {
  pending,
  settled;

  static ReimburseStatus fromDb(String value) {
    for (final status in ReimburseStatus.values) {
      if (status.name == value) return status;
    }
    throw ArgumentError.value(
      value,
      'reimburse_status',
      'Status reimburse tidak dikenal',
    );
  }
}

/// A single immutable ledger row.
///
/// Balance effects (enforced by `TransactionRepository`):
/// * `expense` / `reimburse_out`: `wallet_id` changes by `-(amount + adminFee)`.
/// * `income`: `wallet_id` changes by `+amount`.
/// * `transfer`: `wallet_id` changes by `-(amount + adminFee)`, `to_wallet_id`
///   changes by `+amount`.
/// * `reimburse_in`: `wallet_id` changes by `+amount` (created only by settling
///   a pending `reimburse_out`; links back via [linkedTransactionId]).
/// * `adjustment`: `wallet_id` changes by the signed [amount] (the difference
///   between counted cash and recorded balance).
///
/// Analytics: `expense` amounts count as expenses, `adminFee` on outflows
/// counts as an expense under "Biaya Admin", `income` counts as income, while
/// transfer amounts, reimbursement amounts, and adjustments are excluded.
class TransactionItem {
  const TransactionItem({
    this.id,
    required this.type,
    required this.amount,
    this.adminFee = 0,
    required this.walletId,
    this.toWalletId,
    this.categoryId,
    this.note,
    this.counterparty,
    this.reimburseStatus,
    this.linkedTransactionId,
    this.importBatchId,
    this.importFingerprint,
    required this.createdAt,
  });

  static const Object _unset = Object();

  final int? id;
  final TransactionType type;

  /// Positive Rupiah amount, except `adjustment` where it is the signed diff.
  final int amount;

  /// Admin fee charged on top of [amount] for outflow types (default 0).
  final int adminFee;
  final int walletId;
  final int? toWalletId;
  final int? categoryId;
  final String? note;
  final String? counterparty;
  final ReimburseStatus? reimburseStatus;
  final int? linkedTransactionId;

  /// Groups rows inserted by a single migration batch so the latest import can
  /// be undone atomically.
  final String? importBatchId;

  /// Deterministic duplicate-detection key for migrated rows.
  final String? importFingerprint;

  final DateTime createdAt;

  /// Total debited from the source wallet for outflow types.
  int get totalOutflow => amount + adminFee;

  bool get isPendingReimburse =>
      type == TransactionType.reimburseOut &&
      reimburseStatus == ReimburseStatus.pending;

  bool get isSettledReimburse => reimburseStatus == ReimburseStatus.settled;

  TransactionItem copyWith({
    int? id,
    TransactionType? type,
    int? amount,
    int? adminFee,
    int? walletId,
    Object? toWalletId = _unset,
    Object? categoryId = _unset,
    Object? note = _unset,
    Object? counterparty = _unset,
    Object? reimburseStatus = _unset,
    Object? linkedTransactionId = _unset,
    Object? importBatchId = _unset,
    Object? importFingerprint = _unset,
    DateTime? createdAt,
  }) {
    return TransactionItem(
      id: id ?? this.id,
      type: type ?? this.type,
      amount: amount ?? this.amount,
      adminFee: adminFee ?? this.adminFee,
      walletId: walletId ?? this.walletId,
      toWalletId: identical(toWalletId, _unset)
          ? this.toWalletId
          : toWalletId as int?,
      categoryId: identical(categoryId, _unset)
          ? this.categoryId
          : categoryId as int?,
      note: identical(note, _unset) ? this.note : note as String?,
      counterparty: identical(counterparty, _unset)
          ? this.counterparty
          : counterparty as String?,
      reimburseStatus: identical(reimburseStatus, _unset)
          ? this.reimburseStatus
          : reimburseStatus as ReimburseStatus?,
      linkedTransactionId: identical(linkedTransactionId, _unset)
          ? this.linkedTransactionId
          : linkedTransactionId as int?,
      importBatchId: identical(importBatchId, _unset)
          ? this.importBatchId
          : importBatchId as String?,
      importFingerprint: identical(importFingerprint, _unset)
          ? this.importFingerprint
          : importFingerprint as String?,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'type': type.dbValue,
      'amount': amount,
      'admin_fee': adminFee,
      'wallet_id': walletId,
      'to_wallet_id': toWalletId,
      'category_id': categoryId,
      'note': note,
      'counterparty': counterparty,
      'reimburse_status': reimburseStatus?.name,
      'linked_transaction_id': linkedTransactionId,
      'import_batch_id': importBatchId,
      'import_fingerprint': importFingerprint,
      'created_at': toDbTimestamp(createdAt),
    };
  }

  factory TransactionItem.fromMap(Map<String, Object?> map) {
    final rawStatus = map['reimburse_status'] as String?;
    return TransactionItem(
      id: map['id'] as int?,
      type: TransactionType.fromDb(map['type'] as String),
      amount: map['amount'] as int,
      adminFee: map['admin_fee'] as int? ?? 0,
      walletId: map['wallet_id'] as int,
      toWalletId: map['to_wallet_id'] as int?,
      categoryId: map['category_id'] as int?,
      note: map['note'] as String?,
      counterparty: map['counterparty'] as String?,
      reimburseStatus: rawStatus == null
          ? null
          : ReimburseStatus.fromDb(rawStatus),
      linkedTransactionId: map['linked_transaction_id'] as int?,
      importBatchId: map['import_batch_id'] as String?,
      importFingerprint: map['import_fingerprint'] as String?,
      createdAt: fromDbTimestamp(map['created_at'] as String),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TransactionItem &&
        other.id == id &&
        other.type == type &&
        other.amount == amount &&
        other.adminFee == adminFee &&
        other.walletId == walletId &&
        other.toWalletId == toWalletId &&
        other.categoryId == categoryId &&
        other.note == note &&
        other.counterparty == counterparty &&
        other.reimburseStatus == reimburseStatus &&
        other.linkedTransactionId == linkedTransactionId &&
        other.importBatchId == importBatchId &&
        other.importFingerprint == importFingerprint &&
        other.createdAt.millisecondsSinceEpoch ==
            createdAt.millisecondsSinceEpoch;
  }

  @override
  int get hashCode => Object.hash(
    id,
    type,
    amount,
    adminFee,
    walletId,
    toWalletId,
    categoryId,
    note,
    counterparty,
    reimburseStatus,
    linkedTransactionId,
    importBatchId,
    importFingerprint,
    createdAt.millisecondsSinceEpoch,
  );

  @override
  String toString() =>
      'TransactionItem(id: $id, type: ${type.dbValue}, amount: $amount, '
      'adminFee: $adminFee, walletId: $walletId, toWalletId: $toWalletId, '
      'status: ${reimburseStatus?.name})';
}
