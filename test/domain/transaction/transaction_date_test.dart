import 'package:finance_tracker/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TransactionDate construction and validation', () {
    test('accepts valid dates including leap years and range boundaries', () {
      expect(TransactionDate(1, 1, 1).toString(), '0001-01-01');
      expect(TransactionDate(26, 1, 5).toString(), '0026-01-05');
      expect(TransactionDate(1969, 12, 31).toString(), '1969-12-31');
      expect(TransactionDate(2000, 2, 29).toString(), '2000-02-29');
      expect(TransactionDate(2024, 2, 29).toString(), '2024-02-29');
      expect(TransactionDate(9999, 12, 31).toString(), '9999-12-31');
    });

    test('rejects years outside 1..9999', () {
      expect(
        () => TransactionDate(0, 1, 1),
        throwsA(isA<InvalidTransactionDateException>()),
      );
      expect(
        () => TransactionDate(-1, 6, 15),
        throwsA(isA<InvalidTransactionDateException>()),
      );
      expect(
        () => TransactionDate(10000, 1, 1),
        throwsA(isA<InvalidTransactionDateException>()),
      );
    });

    test('rejects invalid months and invalid calendar/leap-year days', () {
      expect(
        () => TransactionDate(2026, 0, 1),
        throwsA(isA<InvalidTransactionDateException>()),
      );
      expect(
        () => TransactionDate(2026, 13, 1),
        throwsA(isA<InvalidTransactionDateException>()),
      );
      expect(
        () => TransactionDate(2026, 4, 31),
        throwsA(isA<InvalidTransactionDateException>()),
      );
      expect(
        () => TransactionDate(2025, 2, 29),
        throwsA(isA<InvalidTransactionDateException>()),
      );
      expect(
        () => TransactionDate(1900, 2, 29),
        throwsA(isA<InvalidTransactionDateException>()),
      );
      expect(
        () => TransactionDate(2026, 1, 0),
        throwsA(isA<InvalidTransactionDateException>()),
      );
      expect(
        () => TransactionDate(2026, 1, 32),
        throwsA(isA<InvalidTransactionDateException>()),
      );
    });
  });

  group('TransactionDate UTC midnight serialization', () {
    test('round-trips boundary and standard dates accurately', () {
      final dates = [
        TransactionDate(1, 1, 1),
        TransactionDate(1969, 12, 31),
        TransactionDate(1970, 1, 1),
        TransactionDate(2024, 2, 29),
        TransactionDate(2026, 12, 31),
        TransactionDate(9999, 12, 31),
      ];
      for (final date in dates) {
        final ms = date.toUtcMidnightMs();
        expect(ms % TransactionDate.millisecondsPerDay, 0);
        expect(TransactionDate.fromUtcMidnightMs(ms), equals(date));
      }
    });

    test('rejects non-midnight and out-of-range epoch timestamps', () {
      final baseMs = TransactionDate(2026, 10, 31).toUtcMidnightMs();
      expect(
        () => TransactionDate.fromUtcMidnightMs(baseMs + 1),
        throwsA(isA<InvalidTransactionDateException>()),
      );
      expect(
        () => TransactionDate.fromUtcMidnightMs(baseMs + 1000),
        throwsA(isA<InvalidTransactionDateException>()),
      );
      expect(
        () => TransactionDate.fromUtcMidnightMs(-1),
        throwsA(isA<InvalidTransactionDateException>()),
      );
      expect(
        () => TransactionDate.fromUtcMidnightMs(
          DateTime.utc(0, 12, 31).millisecondsSinceEpoch,
        ),
        throwsA(isA<InvalidTransactionDateException>()),
      );
      expect(
        () => TransactionDate.fromUtcMidnightMs(
          DateTime.utc(10000, 1, 1).millisecondsSinceEpoch,
        ),
        throwsA(isA<InvalidTransactionDateException>()),
      );
    });

    test('computes exclusive next-day UTC midnight upper bound', () {
      final date = TransactionDate(2026, 12, 31);
      expect(
        date.nextDayUtcMidnightMs - date.toUtcMidnightMs(),
        TransactionDate.millisecondsPerDay,
      );
      expect(
        TransactionDate.fromUtcMidnightMs(date.nextDayUtcMidnightMs),
        equals(TransactionDate(2027, 1, 1)),
      );
    });

    test('copies calendar components directly from DateTime', () {
      final picked = DateTime(2026, 5, 14, 23, 59, 59);
      expect(
        TransactionDate.fromCalendarDateTime(picked),
        equals(TransactionDate(2026, 5, 14)),
      );
    });
  });

  group('TransactionDate equality and ordering', () {
    test('implements value equality, hashCode, and comparison operators', () {
      final a = TransactionDate(2026, 10, 31);
      final aCopy = TransactionDate(2026, 10, 31);
      final b = TransactionDate(2026, 11, 1);

      expect(a, equals(aCopy));
      expect(a.hashCode, equals(aCopy.hashCode));
      expect(a, isNot(equals(b)));
      expect(a < b, isTrue);
      expect(a <= aCopy, isTrue);
      expect(b > a, isTrue);
      expect(a >= aCopy, isTrue);
    });
  });
}
