import 'transaction_exceptions.dart';

/// Timezone-safe calendar date value object representing a user-meaningful transaction date.
///
/// [year], [month], and [day] are the canonical identity. UTC midnight epoch milliseconds
/// are strictly the serialization format for persistence and range queries; stored values
/// must never be converted to local-time instants for display.
class TransactionDate implements Comparable<TransactionDate> {
  factory TransactionDate(int year, int month, int day) {
    if (year < minYear || year > maxYear) {
      throw InvalidTransactionDateException(
        'Invalid year: $year. Supported range is $minYear to $maxYear.',
      );
    }
    if (month < 1 || month > 12) {
      throw InvalidTransactionDateException(
        'Invalid month: $month. Must be between 1 and 12.',
      );
    }
    final maxDays = _daysInMonth(year, month);
    if (day < 1 || day > maxDays) {
      throw InvalidTransactionDateException(
        'Invalid day: $day for month $month in year $year. Max days is $maxDays.',
      );
    }
    return TransactionDate._(year, month, day);
  }

  const TransactionDate._(this.year, this.month, this.day);

  /// Transfers calendar components from a picker [DateTime] without timezone conversion.
  factory TransactionDate.fromCalendarDateTime(DateTime dateTime) =>
      TransactionDate(dateTime.year, dateTime.month, dateTime.day);

  /// Deserializes an exact UTC midnight epoch-millisecond timestamp within years 1–9999.
  factory TransactionDate.fromUtcMidnightMs(int epochMs) {
    if (epochMs % millisecondsPerDay != 0) {
      throw InvalidTransactionDateException(
        'Epoch timestamp $epochMs does not represent exact UTC midnight.',
      );
    }
    if (epochMs < _minUtcMidnightMs || epochMs > _maxUtcMidnightMs) {
      throw InvalidTransactionDateException(
        'Epoch timestamp $epochMs yields a date outside supported years '
        '$minYear to $maxYear.',
      );
    }
    try {
      final dt = DateTime.fromMillisecondsSinceEpoch(epochMs, isUtc: true);
      return TransactionDate(dt.year, dt.month, dt.day);
    } catch (_) {
      throw InvalidTransactionDateException(
        'Epoch timestamp $epochMs yields an unsupported or out-of-range date.',
      );
    }
  }

  static const int minYear = 1;
  static const int maxYear = 9999;
  static const int millisecondsPerDay = 86400000;

  static final int _minUtcMidnightMs = DateTime.utc(
    minYear,
    1,
    1,
  ).millisecondsSinceEpoch;
  static final int _maxUtcMidnightMs = DateTime.utc(
    maxYear,
    12,
    31,
  ).millisecondsSinceEpoch;

  final int year;
  final int month;
  final int day;

  /// Serializes this calendar date to UTC midnight epoch milliseconds.
  int toUtcMidnightMs() =>
      DateTime.utc(year, month, day).millisecondsSinceEpoch;

  /// Exclusive upper bound for half-open date-range queries: `[startOfDay, dayAfterEndDate)`.
  int get nextDayUtcMidnightMs => toUtcMidnightMs() + millisecondsPerDay;

  static int _daysInMonth(int year, int month) {
    return switch (month) {
      1 || 3 || 5 || 7 || 8 || 10 || 12 => 31,
      4 || 6 || 9 || 11 => 30,
      2 => ((year % 4 == 0 && year % 100 != 0) || (year % 400 == 0)) ? 29 : 28,
      _ => throw InvalidTransactionDateException('Invalid month: $month.'),
    };
  }

  @override
  int compareTo(TransactionDate other) {
    if (year != other.year) return year.compareTo(other.year);
    if (month != other.month) return month.compareTo(other.month);
    return day.compareTo(other.day);
  }

  bool operator <(TransactionDate other) => compareTo(other) < 0;
  bool operator <=(TransactionDate other) => compareTo(other) <= 0;
  bool operator >(TransactionDate other) => compareTo(other) > 0;
  bool operator >=(TransactionDate other) => compareTo(other) >= 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TransactionDate &&
          runtimeType == other.runtimeType &&
          year == other.year &&
          month == other.month &&
          day == other.day);

  @override
  int get hashCode => Object.hash(year, month, day);

  /// Formats canonically as `YYYY-MM-DD` with a four-digit zero-padded year.
  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';
}
