import 'dart:io';

import 'package:arta/core/utils/csv_exporter.dart';
import 'package:arta/data/models/category.dart';
import 'package:arta/data/models/transaction_item.dart';
import 'package:arta/data/models/wallet.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 17, 9, 5, 30);
  final wallets = [
    Wallet(id: 1, name: 'Dompet', group: WalletGroup.cash, createdAt: now),
    Wallet(id: 2, name: 'GoPay', group: WalletGroup.ewallet, createdAt: now),
  ];
  final categories = [
    Category(id: 7, name: 'Makan & Jajan', type: CategoryType.expense),
    Category(id: 8, name: 'Biaya Admin', type: CategoryType.expense),
  ];

  test('CSV memuat header, semua kolom, dan escaping RFC 4180', () {
    final transactions = [
      TransactionItem(
        id: 1,
        type: TransactionType.expense,
        amount: 25000,
        walletId: 1,
        categoryId: 7,
        note: 'Nasi goreng, "pedas"',
        createdAt: DateTime(2026, 12, 17, 9, 5, 30),
      ),
      TransactionItem(
        id: 2,
        type: TransactionType.transfer,
        amount: 100000,
        adminFee: 2500,
        walletId: 1,
        toWalletId: 2,
        note: 'Isi saldo',
        createdAt: DateTime(2026, 12, 17, 10, 0, 0),
      ),
      TransactionItem(
        id: 3,
        type: TransactionType.reimburseOut,
        amount: 50000,
        walletId: 2,
        categoryId: 7,
        counterparty: 'Budi',
        reimburseStatus: ReimburseStatus.pending,
        createdAt: DateTime(2026, 12, 16, 8, 30, 0),
      ),
    ];

    final csv = transactionsToCsv(
      transactions: transactions,
      wallets: wallets,
      categories: categories,
    );
    final lines = csv.split('\r\n');
    expect(lines[0], backupCsvHeader.join(','));
    expect(
      lines[1],
      '2026-12-17 09:05:30,expense,Dompet,,Makan & Jajan,25000,0,'
      '"Nasi goreng, ""pedas""",',
    );
    expect(
      lines[2],
      '2026-12-17 10:00:00,transfer,Dompet,GoPay,,100000,2500,Isi saldo,',
    );
    expect(
      lines[3],
      '2026-12-16 08:30:00,reimburse_out,GoPay,,Makan & Jajan,'
      '50000,0,,pending',
    );
    expect(lines[4], isEmpty);
  });

  test('file CSV ditulis UTF-8 dengan BOM', () async {
    final dir = await Directory.systemTemp.createTemp('arta_csv_test_');
    addTearDown(() => dir.delete(recursive: true));

    final file = await writeTransactionsCsv(
      transactions: [
        TransactionItem(
          type: TransactionType.income,
          amount: 1000,
          walletId: 1,
          note: 'Uang saku',
          createdAt: now,
        ),
      ],
      wallets: wallets,
      categories: categories,
      directory: dir,
      now: DateTime(2026, 12, 17, 12, 0, 0),
    );

    expect(file.path.endsWith('arta-transaksi-20261217-120000.csv'), isTrue);
    final bytes = await file.readAsBytes();
    expect(bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
    final text = await file.readAsString();
    expect(text, contains('income,Dompet'));
  });
}
