/// Calendar helpers for local-time reporting ranges.
///
/// Ranges are always half-open: `[start, end)`. [DateRange] implements value
/// equality so it can be used as a Riverpod family key.
library;

class DateRange {
  const DateRange(this.start, this.end);

  final DateTime start;
  final DateTime end;

  /// Last instant included in the range (exclusive end minus 1 ms).
  DateTime get endInclusive =>
      DateTime.fromMillisecondsSinceEpoch(end.millisecondsSinceEpoch - 1);

  bool contains(DateTime value) {
    final local = value.toLocal();
    return !local.isBefore(start) && local.isBefore(end);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DateRange &&
          other.start.millisecondsSinceEpoch == start.millisecondsSinceEpoch &&
          other.end.millisecondsSinceEpoch == end.millisecondsSinceEpoch;

  @override
  int get hashCode =>
      Object.hash(start.millisecondsSinceEpoch, end.millisecondsSinceEpoch);

  @override
  String toString() => 'DateRange($start, $end)';
}

/// Month containing [date]: first day 00:00 to first day of next month.
DateRange monthRange(DateTime date) {
  final local = date.toLocal();
  return DateRange(
    DateTime(local.year, local.month, 1),
    DateTime(local.year, local.month + 1, 1),
  );
}

/// Monday-to-Monday week containing [date].
DateRange weekRange(DateTime date) {
  final local = date.toLocal();
  final monday = DateTime(
    local.year,
    local.month,
    local.day - (local.weekday - DateTime.monday),
  );
  return DateRange(monday, DateTime(monday.year, monday.month, monday.day + 7));
}

/// Calendar year containing [date].
DateRange yearRange(DateTime date) {
  final local = date.toLocal();
  return DateRange(DateTime(local.year, 1, 1), DateTime(local.year + 1, 1, 1));
}
