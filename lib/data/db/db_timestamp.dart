/// Timestamp serialization for SQLite.
///
/// Every `created_at` / `updated_at` value is stored as a fixed-width UTC ISO
/// 8601 string (`yyyy-MM-ddTHH:mm:ss.SSSZ`). Fixed width guarantees that
/// lexicographic `>=` / `<` comparisons in SQL are also chronological.
library;

/// Converts [value] to a fixed-width UTC timestamp string for SQLite.
String toDbTimestamp(DateTime value) {
  final utc = value.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  final year = utc.year.toString().padLeft(4, '0');
  final millis = utc.millisecond.toString().padLeft(3, '0');
  return '$year-${two(utc.month)}-${two(utc.day)}T'
      '${two(utc.hour)}:${two(utc.minute)}:${two(utc.second)}.${millis}Z';
}

/// Parses a timestamp written by [toDbTimestamp] into local time.
DateTime fromDbTimestamp(String value) => DateTime.parse(value).toLocal();

/// Truncates [value] to millisecond precision (the precision SQLite stores),
/// keeping it in local time so round-tripped models compare equal.
DateTime truncateToMillis(DateTime value) =>
    DateTime.fromMillisecondsSinceEpoch(value.millisecondsSinceEpoch);
