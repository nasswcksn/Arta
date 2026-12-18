import 'package:arta/app.dart';
import 'package:arta/data/db/app_database.dart';
import 'package:arta/data/repositories/settings_repository.dart';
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

  testWidgets('alur migrasi dari onboarding sampai impor berhasil', (
    tester,
  ) async {
    await pumpApp(tester, onboardingComplete: false);
    final container = containerOf(tester);

    expect(find.text('Punya catatan lama? Impor riwayat'), findsOneWidget);
    await tester.tap(find.text('Punya catatan lama? Impor riwayat'));
    await tester.pumpAndSettle();

    expect(find.text('Migrasi Riwayat'), findsOneWidget);
    expect(find.text('Konversi dengan AI (Opsional)'), findsOneWidget);
    expect(find.text('Salin Prompt AI'), findsOneWidget);

    await tester.tap(find.text('Lanjut ke Masukkan Data'));
    await tester.pumpAndSettle();

    expect(find.text('Tempel JSON'), findsWidgets);
    const raw = '''
{
  "format": "arta_import_v1",
  "transactions": [
    {"date": "2026-09-01", "type": "expense", "amount": 18000, "wallet": "Dompet", "category": "Makan & Jajan", "note": "Nasi uduk"}
  ]
}
''';
    await tester.enterText(
      find.byKey(const ValueKey('migration-paste-input')),
      raw,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pratinjau Data'));
    await tester.pumpAndSettle();

    expect(find.text('Pratinjau & Konfirmasi'), findsOneWidget);
    expect(find.text('Impor 1 Transaksi'), findsOneWidget);
    await tester.tap(find.text('Impor 1 Transaksi'));
    await tester.pumpAndSettle();

    expect(find.text('Impor Berhasil'), findsOneWidget);
    final transactions = container.read(transactionsProvider).value!;
    expect(transactions, hasLength(1));
    final wallets = container.read(walletsProvider).value!;
    final dompet = wallets.firstWhere((wallet) => wallet.name == 'Dompet');
    expect(dompet.balance, -18000);

    await tester.tap(find.text('Selesai'));
    await tester.pumpAndSettle();
    expect(find.text('Atur saldo awal'), findsOneWidget);
    expect(find.byKey(const ValueKey('migration-paste-input')), findsNothing);
  });

  testWidgets(
    'menu dompet memuat migrasi dan aksi batalkan impor kondisional',
    (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('Dompet'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Menu dompet'));
      await tester.pumpAndSettle();
      expect(find.text('Migrasi / Impor Riwayat'), findsOneWidget);
      expect(find.text('Ekspor CSV'), findsOneWidget);
      expect(find.text('Batalkan Impor Terakhir'), findsNothing);

      // Tap outside the sheet to dismiss it, then open migration.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Menu dompet'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Migrasi / Impor Riwayat'));
      await tester.pumpAndSettle();
      expect(find.text('Migrasi Riwayat'), findsOneWidget);
    },
  );

  testWidgets('impor dapat dibatalkan lewat menu dompet dan saldo pulih', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('Dompet'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Menu dompet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Migrasi / Impor Riwayat'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lanjut ke Masukkan Data'));
    await tester.pumpAndSettle();
    const raw = '''
{
  "format": "arta_import_v1",
  "wallets": [{"name": "Dompet", "opening_balance": 100000}],
  "transactions": [
    {"date": "2026-10-01", "type": "expense", "amount": 25000, "wallet": "Dompet", "note": "Bakso"}
  ]
}
''';
    await tester.enterText(
      find.byKey(const ValueKey('migration-paste-input')),
      raw,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pratinjau Data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Impor 1 Transaksi'));
    await tester.pumpAndSettle();
    expect(find.text('Impor Berhasil'), findsOneWidget);
    await tester.tap(find.text('Selesai'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Menu dompet'));
    await tester.pumpAndSettle();
    expect(find.text('Batalkan Impor Terakhir'), findsOneWidget);
    await tester.tap(find.text('Batalkan Impor Terakhir'));
    await tester.pumpAndSettle();
    expect(find.text('Batalkan Impor Terakhir?'), findsOneWidget);
    await tester.tap(find.text('Batalkan Impor'));
    await tester.pumpAndSettle();

    expect(
      find.text('Impor terakhir dibatalkan (1 transaksi dihapus).'),
      findsOneWidget,
    );
    final container = containerOf(tester);
    expect(container.read(transactionsProvider).value, isEmpty);
    final wallets = await container.read(walletsProvider.future);
    expect(wallets.firstWhere((wallet) => wallet.name == 'Dompet').balance, 0);
  });
}
