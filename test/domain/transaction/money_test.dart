import 'package:finance_tracker/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final usd = Currency.fromActiveCode('USD');
  final eur = Currency.fromActiveCode('EUR');
  final jpy = Currency.fromActiveCode('JPY');
  final kwd = Currency.fromActiveCode('KWD');
  final bgn = Currency.fromStoredCode('BGN');

  group('Money basic arithmetic and sign helpers', () {
    test('supports addition, subtraction, negation, and abs', () {
      final m100 = Money(currency: usd, amountMinorUnits: 100);
      final m50 = Money(currency: usd, amountMinorUnits: 50);

      expect(m100 + m50, equals(Money(currency: usd, amountMinorUnits: 150)));
      expect(m100 - m50, equals(Money(currency: usd, amountMinorUnits: 50)));
      expect(m50 - m50, equals(Money.zero(usd)));
      expect(m50 - m100, equals(Money(currency: usd, amountMinorUnits: -50)));
      expect(-m50, equals(Money(currency: usd, amountMinorUnits: -50)));
      expect((-m50).abs(), equals(m50));

      expect(m50.isPositive, isTrue);
      expect(m50.isZero, isFalse);
      expect(m50.isNegative, isFalse);

      expect(Money.zero(usd).isZero, isTrue);
      expect(Money.zero(usd).isPositive, isFalse);
      expect(Money.zero(usd).isNegative, isFalse);

      expect((-m50).isNegative, isTrue);
      expect((-m50).isPositive, isFalse);
    });

    test('compares equal currencies accurately', () {
      final a = Money(currency: usd, amountMinorUnits: 100);
      final b = Money(currency: usd, amountMinorUnits: 200);
      final aCopy = Money(
        currency: Currency.fromStoredCode('USD'),
        amountMinorUnits: 100,
      );

      expect(a.compareTo(b), lessThan(0));
      expect(b.compareTo(a), greaterThan(0));
      expect(a.compareTo(aCopy), 0);
      expect(a < b, isTrue);
      expect(a <= aCopy, isTrue);
      expect(b > a, isTrue);
      expect(a >= aCopy, isTrue);
      expect(a, equals(aCopy));
      expect(a.hashCode, equals(aCopy.hashCode));
    });
  });

  group('Money currency mismatch protection', () {
    test('throws CurrencyMismatchException across different currencies', () {
      final oneUsd = Money(currency: usd, amountMinorUnits: 100);
      final oneEur = Money(currency: eur, amountMinorUnits: 100);

      expect(() => oneUsd + oneEur, throwsA(isA<CurrencyMismatchException>()));
      expect(() => oneUsd - oneEur, throwsA(isA<CurrencyMismatchException>()));
      expect(
        () => oneUsd.compareTo(oneEur),
        throwsA(isA<CurrencyMismatchException>()),
      );
      expect(() => oneUsd < oneEur, throwsA(isA<CurrencyMismatchException>()));
      expect(() => oneUsd <= oneEur, throwsA(isA<CurrencyMismatchException>()));
      expect(() => oneUsd > oneEur, throwsA(isA<CurrencyMismatchException>()));
      expect(() => oneUsd >= oneEur, throwsA(isA<CurrencyMismatchException>()));
    });
  });

  group('Money checked signed 64-bit bounds', () {
    test('succeeds right up to maxInt64 and minInt64 boundaries', () {
      final nearMax = Money(
        currency: usd,
        amountMinorUnits: Money.maxInt64 - 10,
      );
      final ten = Money(currency: usd, amountMinorUnits: 10);
      expect(
        nearMax + ten,
        equals(Money(currency: usd, amountMinorUnits: Money.maxInt64)),
      );

      final nearMin = Money(
        currency: usd,
        amountMinorUnits: Money.minInt64 + 10,
      );
      final negTen = Money(currency: usd, amountMinorUnits: -10);
      expect(
        nearMin + negTen,
        equals(Money(currency: usd, amountMinorUnits: Money.minInt64)),
      );

      expect(
        nearMin - ten,
        equals(Money(currency: usd, amountMinorUnits: Money.minInt64)),
      );
      expect(
        nearMax - negTen,
        equals(Money(currency: usd, amountMinorUnits: Money.maxInt64)),
      );
      expect(
        -Money(currency: usd, amountMinorUnits: Money.maxInt64),
        equals(Money(currency: usd, amountMinorUnits: -Money.maxInt64)),
      );
    });

    test(
      'throws MoneyOverflowException on overflow, underflow, and -minInt64',
      () {
        final max = Money(currency: usd, amountMinorUnits: Money.maxInt64);
        final min = Money(currency: usd, amountMinorUnits: Money.minInt64);
        final one = Money(currency: usd, amountMinorUnits: 1);
        final negOne = Money(currency: usd, amountMinorUnits: -1);

        expect(() => max + one, throwsA(isA<MoneyOverflowException>()));
        expect(() => min + negOne, throwsA(isA<MoneyOverflowException>()));
        expect(() => max - negOne, throwsA(isA<MoneyOverflowException>()));
        expect(() => min - one, throwsA(isA<MoneyOverflowException>()));
        expect(() => -min, throwsA(isA<MoneyOverflowException>()));
        expect(() => min.abs(), throwsA(isA<MoneyOverflowException>()));
      },
    );
  });

  group('Money integer-only decimal formatting', () {
    test('formats exponents 0, 2, 3, negatives, and extreme 64-bit bounds', () {
      expect(
        Money(currency: jpy, amountMinorUnits: 500).formatWithCode(),
        '500 JPY',
      );
      expect(
        Money(currency: usd, amountMinorUnits: 105).formatWithCode(),
        '1.05 USD',
      );
      expect(
        Money(currency: usd, amountMinorUnits: -5).formatWithCode(),
        '-0.05 USD',
      );
      expect(
        Money(currency: kwd, amountMinorUnits: 1005).formatWithCode(),
        '1.005 KWD',
      );
      expect(
        Money(currency: bgn, amountMinorUnits: 2599).formatWithCode(),
        '25.99 BGN',
      );
      expect(
        Money(
          currency: usd,
          amountMinorUnits: Money.maxInt64,
        ).toDecimalString(),
        '92233720368547758.07',
      );
      expect(
        Money(
          currency: usd,
          amountMinorUnits: Money.minInt64,
        ).toDecimalString(),
        '-92233720368547758.08',
      );
    });
  });
}
