import 'dart:io';

import 'package:arta/app.dart';
import 'package:arta/data/db/app_database.dart';
import 'package:arta/data/models/wallet.dart';
import 'package:arta/data/repositories/settings_repository.dart';
import 'package:arta/features/transactions/transaction_form_sheet.dart';
import 'package:arta/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  Future<AppDatabase> pumpInMemory(WidgetTester tester) async {
    final db = AppDatabase(
      factory: databaseFactoryFfiNoIsolate,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(db.close);
    await SettingsRepository(db).markOnboardingComplete();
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

  test(
    'preferensi privasi nominal bertahan setelah database dibuka ulang',
    () async {
      final dir = await Directory.systemTemp.createTemp('arta_privacy_store_');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}${Platform.pathSeparator}arta.db';

      final first = AppDatabase(
        factory: databaseFactoryFfiNoIsolate,
        databasePath: path,
      );
      await SettingsRepository(first).setAmountsHidden(true);
      await first.close();

      final second = AppDatabase(
        factory: databaseFactoryFfiNoIsolate,
        databasePath: path,
      );
      addTearDown(second.close);
      expect(await SettingsRepository(second).isAmountsHidden(), isTrue);

      final container = ProviderContainer.test(
        overrides: [appDatabaseProvider.overrideWithValue(second)],
      );
      expect(await container.read(amountsHiddenProvider.future), isTrue);
      await container.read(amountsHiddenProvider.notifier).setHidden(false);
      expect(await SettingsRepository(second).isAmountsHidden(), isFalse);
      expect(container.read(amountsHiddenProvider).value, isFalse);
    },
  );

  testWidgets(
    'privasi nominal menutup nominal read-only dan pulih setelah relaunch',
    (tester) async {
      final db = await pumpInMemory(tester);
      var container = containerOf(tester);
      final wallets = container.read(walletsProvider).value!;
      final dompet = wallets.firstWhere((wallet) => wallet.name == 'Dompet');
      await container
          .read(transactionsProvider.notifier)
          .reconcileWallet(dompet.id!, 150000);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Sembunyikan saldo'), findsOneWidget);
      expect(find.text('Rp150.000'), findsWidgets);

      await tester.tap(find.byTooltip('Sembunyikan saldo'));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Tampilkan saldo'), findsOneWidget);
      expect(find.text('Rp****'), findsWidgets);
      expect(find.text('Rp150.000'), findsNothing);
      expect(await SettingsRepository(db).isAmountsHidden(), isTrue);

      // Every read-only tab follows the persisted privacy choice.
      await tester.tap(find.text('Riwayat'));
      await tester.pumpAndSettle();
      expect(find.text('Rp****'), findsWidgets);
      expect(find.text('Rp150.000'), findsNothing);

      await tester.tap(find.text('Analitik'));
      await tester.pumpAndSettle();
      expect(find.text('Rp****'), findsWidgets);
      expect(find.text('Rp150.000'), findsNothing);

      await tester.tap(find.text('Dompet'));
      await tester.pumpAndSettle();
      expect(find.text('Rp****'), findsWidgets);
      expect(find.text('Rp150.000'), findsNothing);

      // Editable nominal inputs stay visible while hidden.
      await tester.tap(find.byTooltip('Catat transaksi baru'));
      await tester.pumpAndSettle();
      final form = find.byType(TransactionFormSheet);
      expect(form, findsOneWidget);
      await tester.tap(find.descendant(of: form, matching: find.text('20k')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: form, matching: find.text('Rp20.000')),
        findsWidgets,
      );
      Navigator.of(tester.element(form)).pop();
      await tester.pumpAndSettle();

      // Remount the app against the same database: the choice is reloaded.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const ArtaApp(),
        ),
      );
      await tester.pumpAndSettle();
      container = containerOf(tester);
      expect(find.byTooltip('Tampilkan saldo'), findsOneWidget);
      expect(find.text('Rp****'), findsWidgets);
      expect(find.text('Rp150.000'), findsNothing);

      // Toggling back to visible persists false.
      await tester.tap(find.byTooltip('Tampilkan saldo'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Sembunyikan saldo'), findsOneWidget);
      expect(find.text('Rp150.000'), findsWidgets);
      expect(await SettingsRepository(db).isAmountsHidden(), isFalse);
      expect(container.read(amountsHiddenProvider).value, isFalse);
    },
  );

  testWidgets('tambah dompet memvalidasi nama dan menyarankan warna brand', (
    tester,
  ) async {
    await pumpInMemory(tester);
    final container = containerOf(tester);

    await tester.tap(find.text('Dompet'));
    await tester.pumpAndSettle();
    expect(find.text('2 tunai, 4 e-wallet'), findsOneWidget);
    expect(find.byTooltip('Tambah dompet'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('add-wallet-button')));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Dompet'), findsOneWidget);

    // Empty name shows inline validation.
    await tester.tap(find.byKey(const ValueKey('add-wallet-save')));
    await tester.pumpAndSettle();
    expect(find.text('Nama dompet wajib diisi.'), findsOneWidget);

    // Duplicate name (case-insensitive) is rejected inline.
    await tester.enterText(
      find.byKey(const ValueKey('add-wallet-name')),
      'gopay',
    );
    await tester.tap(find.byKey(const ValueKey('add-wallet-save')));
    await tester.pumpAndSettle();
    expect(find.text('Dompet dengan nama "gopay" sudah ada.'), findsOneWidget);
    expect(container.read(walletsProvider).value, hasLength(6));

    // Brand name variant suggests the brand color automatically.
    await tester.enterText(
      find.byKey(const ValueKey('add-wallet-name')),
      'GoPay Saya',
    );
    await tester.pumpAndSettle();
    expect(find.text('Warna brand GoPay disarankan otomatis.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('add-wallet-type-ewallet')));
    await tester.pumpAndSettle();
    expect(find.text('E-WALLET'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('add-wallet-save')));
    await tester.pumpAndSettle();

    expect(
      find.text('Dompet GoPay Saya berhasil ditambahkan.'),
      findsOneWidget,
    );
    final wallets = container.read(walletsProvider).value!;
    expect(wallets, hasLength(7));
    final created = wallets.firstWhere((w) => w.name == 'GoPay Saya');
    expect(created.group, WalletGroup.ewallet);
    expect(created.colorHex, '#00AED6');
    expect(created.balance, 0);
  });

  testWidgets('tambah dompet kustom menyimpan jenis dan warna pilihan', (
    tester,
  ) async {
    await pumpInMemory(tester);
    final container = containerOf(tester);

    await tester.tap(find.text('Dompet'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-wallet-button')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('add-wallet-name')),
      'Jago',
    );
    await tester.tap(find.byKey(const ValueKey('add-wallet-type-bank')));
    await tester.pumpAndSettle();
    expect(find.text('REKENING BANK'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('add-wallet-color-#F59E0B')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-wallet-save')));
    await tester.pumpAndSettle();

    expect(find.text('Dompet Jago berhasil ditambahkan.'), findsOneWidget);
    final wallets = container.read(walletsProvider).value!;
    expect(wallets, hasLength(7));
    final created = wallets.firstWhere((w) => w.name == 'Jago');
    expect(created.group, WalletGroup.bank);
    expect(created.colorHex, '#F59E0B');
    expect(created.iconKey, 'account_balance');
    expect(created.balance, 0);
    expect(find.text('2 tunai, 4 e-wallet'), findsOneWidget);
  });
}
