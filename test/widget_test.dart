import 'package:arta/app.dart';
import 'package:arta/data/db/app_database.dart';
import 'package:arta/data/models/transaction_item.dart';
import 'package:arta/data/models/wallet.dart';
import 'package:arta/data/repositories/settings_repository.dart';
import 'package:arta/features/onboarding/onboarding_screen.dart';
import 'package:arta/features/splash/splash_screen.dart';
import 'package:arta/features/transactions/transaction_form_sheet.dart';
import 'package:arta/features/wallets/reconcile_wallet_sheet.dart';
import 'package:arta/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  Future<AppDatabase> pumpApp(
    WidgetTester tester, {
    bool onboardingComplete = true,
  }) async {
    // `databaseFactoryFfiNoIsolate` keeps SQLite calls on the test isolate's
    // event loop, so provider loads settle deterministically.
    final db = AppDatabase(
      factory: databaseFactoryFfiNoIsolate,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(db.close);
    if (onboardingComplete) {
      await SettingsRepository(db).markOnboardingComplete();
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const ArtaApp(),
      ),
    );
    await tester.pumpAndSettle();
    return db;
  }

  ProviderContainer containerOf(WidgetTester tester) {
    final element = tester.element(find.byType(ArtaApp));
    return ProviderScope.containerOf(element);
  }

  testWidgets('home merender header saldo dan quick log hasil seed', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('Arta'), findsOneWidget);
    expect(find.text('Total Saldo'), findsOneWidget);
    expect(find.text('Rp0'), findsWidgets);
    expect(find.text('PINTASAN PENGELUARAN'), findsOneWidget);
    expect(find.text('Parkir 2k'), findsOneWidget);
    expect(find.text('Bensin 20k'), findsOneWidget);
    expect(find.text('Sodaqoh 5k'), findsOneWidget);
    expect(find.text('Kelola'), findsOneWidget);
    expect(find.text('Transaksi Terakhir'), findsOneWidget);
    expect(find.text('Belum ada transaksi'), findsOneWidget);

    // Quick log preset logs immediately and offers Undo.
    await tester.tap(find.text('Parkir 2k'));
    await tester.pumpAndSettle();
    expect(find.text('Parkir 2k dicatat • Rp2.000'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('-Rp2.000'), findsWidgets);

    final container = containerOf(tester);
    expect(container.read(walletsProvider).value, hasLength(6));
    expect(container.read(transactionsProvider).value, hasLength(1));

    // Undo removes the just-logged transaction.
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(container.read(transactionsProvider).value, isEmpty);

    final wallets = container.read(walletsProvider).value!;
    expect(
      wallets.every(
        (w) => w.group == WalletGroup.cash || w.group == WalletGroup.ewallet,
      ),
      isTrue,
    );
  });

  testWidgets('navigasi bawah berpindah antar tab', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();
    expect(find.text('Riwayat'), findsWidgets);
    expect(find.text('Total Masuk'), findsOneWidget);
    expect(find.text('Total Keluar Murni'), findsOneWidget);

    await tester.tap(find.text('Analitik'));
    await tester.pumpAndSettle();
    expect(find.text('Distribusi Pengeluaran'), findsOneWidget);
    expect(find.text('Micro-Spending Radar'), findsOneWidget);

    await tester.tap(find.text('Dompet'));
    await tester.pumpAndSettle();
    expect(find.text('Dompet Saya'), findsOneWidget);
    expect(find.text('2 tunai, 4 e-wallet'), findsOneWidget);
    expect(find.text('Semua Penyimpanan'), findsOneWidget);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('Transaksi Terakhir'), findsOneWidget);
  });

  testWidgets('transfer dengan biaya admin lewat form memperbarui dompet & '
      'analitik', (tester) async {
    await pumpApp(tester);
    final container = containerOf(tester);

    await tester.tap(find.byTooltip('Catat transaksi baru'));
    await tester.pumpAndSettle();
    final sheet = find.byType(TransactionFormSheet);
    expect(sheet, findsOneWidget);

    await tester.tap(
      find.descendant(of: sheet, matching: find.text('Transfer')),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: sheet,
        matching: find.text('Biaya Admin (masuk Pengeluaran)'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.descendant(of: sheet, matching: find.text('20k')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: sheet, matching: find.text('Rp1.000')).first,
    );
    await tester.pumpAndSettle();

    final submit = find.descendant(
      of: sheet,
      matching: find.text('Simpan Transfer'),
    );
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(find.text('Transaksi berhasil disimpan.'), findsOneWidget);
    final txs = container.read(transactionsProvider).value!;
    expect(txs, hasLength(1));
    expect(txs.single.type, TransactionType.transfer);
    expect(txs.single.amount, 20000);
    expect(txs.single.adminFee, 1000);

    final wallets = container.read(walletsProvider).value!;
    final dompet = wallets.firstWhere((w) => w.name == 'Dompet');
    final cadangan = wallets.firstWhere((w) => w.name == 'Dompet Cadangan');
    expect(dompet.balance, -21000);
    expect(cadangan.balance, 20000);

    await tester.tap(find.text('Analitik'));
    await tester.pumpAndSettle();
    expect(find.text('Distribusi Pengeluaran'), findsOneWidget);
    expect(find.text('Biaya Admin (100%)'), findsOneWidget);
  });

  testWidgets('sesuaikan saldo mencatat selisih aktual', (tester) async {
    await pumpApp(tester);
    final container = containerOf(tester);

    await tester.tap(find.text('Dompet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sesuaikan Saldo').first);
    await tester.pumpAndSettle();

    final sheet = find.byType(ReconcileWalletSheet);
    expect(sheet, findsOneWidget);
    await tester.enterText(
      find.descendant(of: sheet, matching: find.byType(TextField)),
      '150000',
    );
    await tester.pumpAndSettle();
    expect(find.text('Saldo bertambah'), findsOneWidget);
    expect(find.text('+Rp150.000'), findsOneWidget);

    await tester.tap(find.text('Simpan Penyesuaian'));
    await tester.pumpAndSettle();
    expect(find.text('Saldo Dompet berhasil disesuaikan.'), findsOneWidget);

    final wallets = container.read(walletsProvider).value!;
    final dompet = wallets.firstWhere((w) => w.name == 'Dompet');
    expect(dompet.balance, 150000);
    final txs = container.read(transactionsProvider).value!;
    expect(txs, hasLength(1));
    expect(txs.single.type, TransactionType.adjustment);
    expect(txs.single.amount, 150000);
  });

  testWidgets('reimburse pending bisa dilunasi ke dompet tujuan', (
    tester,
  ) async {
    await pumpApp(tester);
    final container = containerOf(tester);

    await tester.tap(find.byTooltip('Catat transaksi baru'));
    await tester.pumpAndSettle();
    final sheet = find.byType(TransactionFormSheet);

    await tester.tap(
      find.descendant(of: sheet, matching: find.text('Reimburse')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: sheet, matching: find.text('50k')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: sheet, matching: find.byType(TextField)).first,
      'Budi',
    );
    await tester.pumpAndSettle();

    final submit = find.descendant(
      of: sheet,
      matching: find.text('Simpan Reimburse'),
    );
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(find.text('1 Reimburse Pending • Rp50.000'), findsOneWidget);

    // Amber banner jumps straight to Dompet → Reimburse.
    await tester.tap(find.text('1 Reimburse Pending • Rp50.000'));
    await tester.pumpAndSettle();
    expect(find.text('Dompet Saya'), findsOneWidget);
    expect(find.text('Tandai Lunas'), findsOneWidget);
    expect(find.text('Budi'), findsOneWidget);

    await tester.tap(find.text('Tandai Lunas'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih Dompet Penerima'), findsOneWidget);
    await tester.tap(find.text('GoPay'));
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada reimburse pending'), findsOneWidget);

    final txs = container.read(transactionsProvider).value!;
    final original = txs.singleWhere(
      (tx) => tx.type == TransactionType.reimburseOut,
    );
    expect(original.reimburseStatus, ReimburseStatus.settled);
    final linked = txs.singleWhere(
      (tx) => tx.type == TransactionType.reimburseIn,
    );
    expect(linked.linkedTransactionId, original.id);
    expect(linked.amount, 50000);

    final wallets = container.read(walletsProvider).value!;
    final goPay = wallets.firstWhere((w) => w.name == 'GoPay');
    expect(goPay.balance, 50000);

    // Lunas tab lists the settled reimbursement.
    await tester.tap(find.text('Lunas'));
    await tester.pumpAndSettle();
    expect(find.text('Budi'), findsOneWidget);
    expect(find.text('Lunas'), findsWidgets);
  });

  testWidgets('splash mengarah ke onboarding dan menyimpan saldo awal', (
    tester,
  ) async {
    await pumpApp(tester, onboardingComplete: false);
    expect(tester.takeException(), isNull);

    // First launch lands on onboarding with the six seeded wallets.
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.text('Atur saldo awal'), findsOneWidget);
    expect(find.text('Lewati & Mulai Rp0'), findsOneWidget);
    expect(find.text('Dompet Cadangan'), findsOneWidget);

    final container = containerOf(tester);
    final wallets = container.read(walletsProvider).value!;
    final dompet = wallets.firstWhere((w) => w.name == 'Dompet');
    final goPay = wallets.firstWhere((w) => w.name == 'GoPay');

    await tester.enterText(
      find.byKey(ValueKey('onboarding-balance-${dompet.id}')),
      '150000',
    );
    await tester.enterText(
      find.byKey(ValueKey('onboarding-balance-${goPay.id}')),
      '75000',
    );
    await tester.pump();
    expect(find.text('150.000'), findsOneWidget);

    await tester.tap(find.text('Simpan & Mulai'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Total Saldo'), findsOneWidget);
    expect(find.text('Rp225.000'), findsOneWidget);

    final updated = container.read(walletsProvider).value!;
    expect(updated.firstWhere((w) => w.name == 'Dompet').balance, 150000);
    expect(updated.firstWhere((w) => w.name == 'GoPay').balance, 75000);
    expect(container.read(transactionsProvider).value, isEmpty);
    expect(
      await SettingsRepository(container.read(appDatabaseProvider))
          .isOnboardingComplete(),
      isTrue,
    );
  });

  testWidgets('lewati onboarding memulai semua dompet di Rp0', (tester) async {
    await pumpApp(tester, onboardingComplete: false);

    await tester.tap(find.text('Lewati & Mulai Rp0'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Total Saldo'), findsOneWidget);
    expect(find.byType(SplashScreen), findsNothing);

    final container = containerOf(tester);
    final wallets = container.read(walletsProvider).value!;
    expect(wallets.every((wallet) => wallet.balance == 0), isTrue);
    expect(container.read(transactionsProvider).value, isEmpty);
  });

  testWidgets('menu dompet menampilkan aksi ekspor CSV', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Dompet'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Menu dompet'));
    await tester.pumpAndSettle();
    expect(find.text('Menu Dompet'), findsOneWidget);
    expect(find.text('Sesuaikan Saldo'), findsWidgets);
    expect(find.text('Ekspor CSV'), findsOneWidget);
  });
}
