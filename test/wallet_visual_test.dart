import 'dart:io';

import 'package:arta/core/theme/theme.dart';
import 'package:arta/data/db/app_database.dart';
import 'package:arta/data/repositories/repositories.dart';
import 'package:arta/features/shared/display/wallet_visual.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  sqfliteFfiInit();

  test('palet dompet menjaga kontras teks pada gradien dan aksen', () {
    final hexes = <String>{
      for (final option in walletColorSwatches) option.hex,
      '#00AED6',
      '#118EEA',
      '#EE4D2D',
      '#4C3494',
      '#082E20',
      '#4A6B61',
      '#0D9488',
      '#0EA5E9',
    };
    for (final hex in hexes) {
      final palette = walletPaletteForHex(hex);
      for (final color in palette.gradient.colors) {
        expect(
          _contrast(palette.foreground, color),
          greaterThanOrEqualTo(4.5),
          reason: 'foreground vs gradien untuk $hex',
        );
      }
      expect(
        _contrast(palette.accent, AppColors.pureWhite),
        greaterThanOrEqualTo(4.5),
        reason: 'accent vs putih untuk $hex',
      );
      expect(
        _contrast(palette.accent, palette.tint),
        greaterThanOrEqualTo(4.5),
        reason: 'accent vs tint untuk $hex',
      );
    }
  });

  test('nama brand dikenali untuk saran warna dompet', () {
    expect(walletBrandColorForName('GoPay'), '#00AED6');
    expect(walletBrandColorForName('GoPay Saya'), '#00AED6');
    expect(walletBrandColorForName('DANA'), '#118EEA');
    expect(walletBrandColorForName('ShopeePay'), '#EE4D2D');
    expect(walletBrandColorForName('Shopee Pay'), '#EE4D2D');
    expect(walletBrandColorForName('OVO'), '#4C3494');
    expect(walletBrandColorForName('OVO Premier'), '#4C3494');
    expect(walletBrandColorForName('Dana Darurat'), isNull);
    expect(walletBrandColorForName('Jago'), isNull);
    expect(walletBrandColorForName('  '), isNull);
  });

  test('seed dompet memakai warna brand', () async {
    final db = AppDatabase(
      factory: databaseFactoryFfiNoIsolate,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(db.close);
    final wallets = await WalletRepository(db).getAll();
    expect(wallets, hasLength(6));
    final colors = {for (final wallet in wallets) wallet.name: wallet.colorHex};
    expect(colors['GoPay'], '#00AED6');
    expect(colors['DANA'], '#118EEA');
    expect(colors['ShopeePay'], '#EE4D2D');
    expect(colors['OVO'], '#4C3494');
    expect(colors['Dompet'], '#082E20');
    expect(colors['Dompet Cadangan'], '#4A6B61');
  });

  test('migrasi v3 ke v4 memperbarui warna brand tanpa mengubah timestamp '
      'atau warna kustom', () async {
    final dir = await Directory.systemTemp.createTemp('arta_mig_v4_');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}${Platform.pathSeparator}arta.db';
    const fixed = '2025-01-01T00:00:00.000Z';

    final initial = AppDatabase(
      factory: databaseFactoryFfiNoIsolate,
      databasePath: path,
    );
    final db = await initial.database;
    // Simulate a v3 database with the legacy seeded colors and one custom
    // color that must survive the v4 migration.
    await db.execute('PRAGMA user_version = 3');
    await db.update(
      'wallets',
      {'color_hex': '#148F64', 'updated_at': fixed},
      where: 'name = ?',
      whereArgs: ['GoPay'],
    );
    await db.update(
      'wallets',
      {'color_hex': '#0B6E4A', 'updated_at': fixed},
      where: 'name = ?',
      whereArgs: ['DANA'],
    );
    await db.update(
      'wallets',
      {'color_hex': '#063F2A', 'updated_at': fixed},
      where: 'name = ?',
      whereArgs: ['OVO'],
    );
    await db.update(
      'wallets',
      {'color_hex': '#123456', 'updated_at': fixed},
      where: 'name = ?',
      whereArgs: ['ShopeePay'],
    );
    await initial.close();

    final reopened = AppDatabase(
      factory: databaseFactoryFfiNoIsolate,
      databasePath: path,
    );
    addTearDown(reopened.close);
    final migrated = await reopened.database;

    final versionRow = await migrated.rawQuery('PRAGMA user_version');
    expect(versionRow.first.values.first, 4);

    final rows = await migrated.query('wallets');
    final byName = {for (final row in rows) row['name']: row};
    expect(byName['GoPay']!['color_hex'], '#00AED6');
    expect(byName['DANA']!['color_hex'], '#118EEA');
    expect(byName['OVO']!['color_hex'], '#4C3494');
    expect(byName['ShopeePay']!['color_hex'], '#123456');
    expect(byName['GoPay']!['updated_at'], fixed);
    expect(byName['DANA']!['updated_at'], fixed);
    expect(byName['OVO']!['updated_at'], fixed);
    expect(byName['Dompet']!['color_hex'], '#082E20');
    expect(byName['Dompet Cadangan']!['color_hex'], '#4A6B61');
  });
}
