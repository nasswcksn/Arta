/// Indonesian (`id_ID`) date and time formatting helpers.
///
/// [ensureIndonesianDateFormatting] is called lazily by every formatter, so
/// helpers are safe to use from tests and background isolates without extra
/// setup. The app also awaits it once in `main()`.
library;

import 'dart:async';

import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

const String indonesianLocale = 'id_ID';

bool _localeReady = false;

/// Loads CLDR date symbols/patterns for `id_ID` once per isolate.
void ensureIndonesianDateFormatting() {
  if (_localeReady) return;
  unawaited(initializeDateFormatting(indonesianLocale));
  _localeReady = true;
}

DateFormat _format(String pattern) {
  ensureIndonesianDateFormatting();
  return DateFormat(pattern, indonesianLocale);
}

/// `17 Desember 2026`
String formatDate(DateTime date) =>
    _format('d MMMM yyyy').format(date.toLocal());

/// `Kamis, 17 Desember 2026`
String formatFullDate(DateTime date) =>
    _format('EEEE, d MMMM yyyy').format(date.toLocal());

/// `17 Des 2026`
String formatShortDate(DateTime date) =>
    _format('d MMM yyyy').format(date.toLocal());

/// `17 Des` — compact date used on transaction rows.
String formatDayMonth(DateTime date) => _format('d MMM').format(date.toLocal());

/// `17 DES 2026` — uppercase day heading for history groups.
String formatDayHeading(DateTime date) =>
    _format('d MMM yyyy').format(date.toLocal()).toUpperCase();

/// `Des` — short month label for cash-flow chart buckets.
String formatShortMonth(DateTime date) => _format('MMM').format(date.toLocal());

/// `HARI INI`, `KEMARIN`, or `16 DES 2026` for home transaction groups.
String formatFeedDayLabel(DateTime date, {DateTime? now}) {
  final reference = (now ?? DateTime.now()).toLocal();
  final target = date.toLocal();
  final referenceDay = DateTime(reference.year, reference.month, reference.day);
  final targetDay = DateTime(target.year, target.month, target.day);
  final diffDays = referenceDay.difference(targetDay).inDays;
  if (diffDays == 0) return 'HARI INI';
  if (diffDays == 1) return 'KEMARIN';
  return formatDayHeading(targetDay);
}

/// `Terakhir update hari ini` / `kemarin` / `17 Des 2026`.
String formatLastUpdated(DateTime? updatedAt, {DateTime? now}) {
  if (updatedAt == null) return 'Belum ada pembaruan';
  final relative = formatRelativeDate(updatedAt, now: now);
  switch (relative) {
    case 'Hari Ini':
      return 'Terakhir update hari ini';
    case 'Kemarin':
      return 'Terakhir update kemarin';
    default:
      return 'Terakhir update ${formatDate(updatedAt)}';
  }
}

/// `Desember 2026`
String formatMonthYear(DateTime date) =>
    _format('MMMM yyyy').format(date.toLocal());

/// `Kamis`
String formatWeekday(DateTime date) => _format('EEEE').format(date.toLocal());

/// `09:05` (24-hour clock)
String formatTime(DateTime date) => _format('HH:mm').format(date.toLocal());

/// `17 Des 2026 • 09:05`
String formatDateTime(DateTime date) =>
    _format('d MMM yyyy • HH:mm').format(date.toLocal());

/// `Hari Ini`, `Kemarin`, or a formatted date for older days.
String formatRelativeDate(DateTime date, {DateTime? now}) {
  final reference = (now ?? DateTime.now()).toLocal();
  final target = date.toLocal();
  final referenceDay = DateTime(reference.year, reference.month, reference.day);
  final targetDay = DateTime(target.year, target.month, target.day);
  final diffDays = referenceDay.difference(targetDay).inDays;
  if (diffDays == 0) return 'Hari Ini';
  if (diffDays == 1) return 'Kemarin';
  if (diffDays == -1) return 'Besok';
  return formatDate(target);
}
