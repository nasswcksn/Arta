import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/models/category.dart';
import '../../data/models/transaction_item.dart';
import '../../data/models/wallet.dart';

/// Column order of the backup CSV, matching the ledger fields.
const List<String> backupCsvHeader = [
  'Tanggal',
  'Tipe',
  'Dompet',
  'Dompet Tujuan',
  'Kategori',
  'Jumlah',
  'Biaya Admin',
  'Catatan',
  'Status Reimburse',
];

/// Serializes every transaction into an RFC 4180 CSV document.
///
/// Amounts stay as plain integer Rupiah so the backup can be re-imported or
/// opened in a spreadsheet without locale ambiguity.
String transactionsToCsv({
  required List<TransactionItem> transactions,
  required List<Wallet> wallets,
  required List<Category> categories,
}) {
  final walletNames = <int, String>{
    for (final wallet in wallets)
      if (wallet.id != null) wallet.id!: wallet.name,
  };
  final categoryNames = <int, String>{
    for (final category in categories)
      if (category.id != null) category.id!: category.name,
  };

  final lines = <String>[backupCsvHeader.map(_escapeCsv).join(',')];
  for (final tx in transactions) {
    final toWalletName = tx.toWalletId == null
        ? ''
        : walletNames[tx.toWalletId] ?? '';
    final categoryName = tx.categoryId == null
        ? ''
        : categoryNames[tx.categoryId] ?? '';
    final row = <String>[
      _formatCsvDate(tx.createdAt),
      tx.type.dbValue,
      walletNames[tx.walletId] ?? '',
      toWalletName,
      categoryName,
      tx.amount.toString(),
      tx.adminFee.toString(),
      tx.note ?? '',
      tx.reimburseStatus?.name ?? '',
    ];
    lines.add(row.map(_escapeCsv).join(','));
  }
  return '${lines.join('\r\n')}\r\n';
}

String _formatCsvDate(DateTime date) {
  final local = date.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.year.toString().padLeft(4, '0')}-${two(local.month)}-'
      '${two(local.day)} ${two(local.hour)}:${two(local.minute)}:'
      '${two(local.second)}';
}

String _escapeCsv(String value) {
  if (value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}

/// Writes a UTF-8 (BOM-prefixed) CSV backup into the temporary directory so it
/// can be handed to the native share sheet.
Future<File> writeTransactionsCsv({
  required List<TransactionItem> transactions,
  required List<Wallet> wallets,
  required List<Category> categories,
  Directory? directory,
  DateTime? now,
}) async {
  final targetDir = directory ?? await getTemporaryDirectory();
  final stamp = now ?? DateTime.now();
  String two(int value) => value.toString().padLeft(2, '0');
  final fileName =
      'arta-transaksi-${stamp.year}${two(stamp.month)}${two(stamp.day)}-'
      '${two(stamp.hour)}${two(stamp.minute)}${two(stamp.second)}.csv';
  final file = File(p.join(targetDir.path, fileName));
  final csv = transactionsToCsv(
    transactions: transactions,
    wallets: wallets,
    categories: categories,
  );
  await file.writeAsString('\uFEFF$csv', encoding: utf8, flush: true);
  return file;
}

/// Builds the CSV backup and opens the Android share sheet for it.
Future<ShareResult> shareTransactionsCsv({
  required List<TransactionItem> transactions,
  required List<Wallet> wallets,
  required List<Category> categories,
}) async {
  final file = await writeTransactionsCsv(
    transactions: transactions,
    wallets: wallets,
    categories: categories,
  );
  return SharePlus.instance.share(
    ShareParams(
      files: [
        XFile(file.path, mimeType: 'text/csv', name: p.basename(file.path)),
      ],
      subject: 'Backup Transaksi Arta',
      text: 'Backup transaksi Arta (${transactions.length} transaksi)',
    ),
  );
}
