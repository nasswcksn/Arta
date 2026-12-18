import 'package:arta/core/utils/utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatRupiah', () {
    test('memformat nominal positif dengan pemisah ribuan titik', () {
      expect(formatRupiah(0), 'Rp0');
      expect(formatRupiah(999), 'Rp999');
      expect(formatRupiah(1000), 'Rp1.000');
      expect(formatRupiah(2000), 'Rp2.000');
      expect(formatRupiah(50000), 'Rp50.000');
      expect(formatRupiah(1360000), 'Rp1.360.000');
      expect(formatRupiah(1250000000), 'Rp1.250.000.000');
    });

    test('memformat nominal negatif dan tanda plus opsional', () {
      expect(formatRupiah(-2000), '-Rp2.000');
      expect(formatRupiah(-1360000), '-Rp1.360.000');
      expect(formatRupiah(50000, withSign: true), '+Rp50.000');
      expect(formatRupiah(-2000, withSign: true), '-Rp2.000');
      expect(formatRupiah(0, withSign: true), 'Rp0');
    });
  });

  group('parseRupiah', () {
    test('mengurai input.format Rupiah yang lazim', () {
      expect(parseRupiah('Rp1.360.000'), 1360000);
      expect(parseRupiah('Rp 50.000'), 50000);
      expect(parseRupiah('rp2.000'), 2000);
      expect(parseRupiah('-Rp2.000'), -2000);
      expect(parseRupiah('+Rp500'), 500);
      expect(parseRupiah('15000'), 15000);
      expect(parseRupiah('1.000.000'), 1000000);
      expect(parseRupiah('1,250,000'), 1250000);
    });

    test('mengembalikan 0 untuk input tanpa angka', () {
      expect(parseRupiah(''), 0);
      expect(parseRupiah('Rp'), 0);
      expect(parseRupiah('  -  '), 0);
    });

    test('round-trip dengan formatRupiah', () {
      for (final amount in [0, 1, 999, 1000, 2000, 45000, 1360000, 987654321]) {
        expect(parseRupiah(formatRupiah(amount)), amount);
        expect(
          formatRupiah(parseRupiah(formatRupiah(amount))),
          formatRupiah(amount),
        );
      }
    });
  });

  group('Formatter tanggal id_ID', () {
    final kamis = DateTime(2026, 12, 17, 9, 5);

    test('memformat tanggal dalam bahasa Indonesia', () {
      expect(formatDate(kamis), '17 Desember 2026');
      expect(formatFullDate(kamis), 'Kamis, 17 Desember 2026');
      expect(formatShortDate(kamis), '17 Des 2026');
      expect(formatMonthYear(kamis), 'Desember 2026');
      expect(formatWeekday(kamis), 'Kamis');
      expect(formatTime(kamis), '09:05');
      expect(formatDateTime(kamis), '17 Des 2026 • 09:05');
    });

    test('tanggal relatif Hari Ini / Kemarin', () {
      final now = DateTime(2026, 12, 17, 15);
      expect(
        formatRelativeDate(DateTime(2026, 12, 17, 1), now: now),
        'Hari Ini',
      );
      expect(
        formatRelativeDate(DateTime(2026, 12, 16, 23), now: now),
        'Kemarin',
      );
      expect(
        formatRelativeDate(DateTime(2026, 12, 15, 8), now: now),
        '15 Desember 2026',
      );
    });

    test('contoh bulan lain', () {
      expect(formatDate(DateTime(2026, 1, 5)), '5 Januari 2026');
      expect(formatDate(DateTime(2026, 8, 17)), '17 Agustus 2026');
      expect(formatWeekday(DateTime(2026, 8, 17)), 'Senin');
    });
  });
}
