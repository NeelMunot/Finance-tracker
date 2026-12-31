import 'currency.dart';
import 'transaction_exceptions.dart';

/// Immutable monetary amount backed by a signed 64-bit integer in minor units (ADR-009).
///
/// Persisted transaction amounts must be strictly positive (enforced by
/// `TransactionValidator` and SQLite `CHECK (amount_minor_units > 0)`). Aggregate
/// calculations using [Money] permit zero and negative values while enforcing checked
/// signed 64-bit integer bounds and currency matching.
class Money implements Comparable<Money> {
  const Money({required this.currency, required this.amountMinorUnits});

  /// Creates a zero-value [Money] instance for [currency].
  const Money.zero(this.currency) : amountMinorUnits = 0;

  static const int maxInt64 = 9223372036854775807; // 0x7FFFFFFFFFFFFFFF
  static const int minInt64 = -9223372036854775808; // -0x8000000000000000

  final Currency currency;
  final int amountMinorUnits;

  bool get isPositive => amountMinorUnits > 0;
  bool get isZero => amountMinorUnits == 0;
  bool get isNegative => amountMinorUnits < 0;

  Money operator +(Money other) {
    _assertSameCurrency(other, 'add');
    final a = amountMinorUnits;
    final b = other.amountMinorUnits;

    if (b > 0 && a > maxInt64 - b) {
      throw const MoneyOverflowException(
        'Money addition overflowed signed 64-bit integer bounds.',
      );
    }
    if (b < 0 && a < minInt64 - b) {
      throw const MoneyOverflowException(
        'Money addition underflowed signed 64-bit integer bounds.',
      );
    }

    return Money(currency: currency, amountMinorUnits: a + b);
  }

  Money operator -(Money other) {
    _assertSameCurrency(other, 'subtract');
    final a = amountMinorUnits;
    final b = other.amountMinorUnits;

    if (b < 0 && a > maxInt64 + b) {
      throw const MoneyOverflowException(
        'Money subtraction overflowed signed 64-bit integer bounds.',
      );
    }
    if (b > 0 && a < minInt64 + b) {
      throw const MoneyOverflowException(
        'Money subtraction underflowed signed 64-bit integer bounds.',
      );
    }

    return Money(currency: currency, amountMinorUnits: a - b);
  }

  Money operator -() {
    if (amountMinorUnits == minInt64) {
      throw const MoneyOverflowException(
        'Unary negation of minimum signed 64-bit integer overflowed.',
      );
    }
    return Money(currency: currency, amountMinorUnits: -amountMinorUnits);
  }

  /// Returns the non-negative magnitude of this amount, throwing [MoneyOverflowException]
  /// if [amountMinorUnits] equals [minInt64].
  Money abs() {
    if (amountMinorUnits == minInt64) {
      throw const MoneyOverflowException(
        'Absolute value of minimum signed 64-bit integer overflowed.',
      );
    }
    return amountMinorUnits < 0 ? -this : this;
  }

  @override
  int compareTo(Money other) {
    _assertSameCurrency(other, 'compare');
    return amountMinorUnits.compareTo(other.amountMinorUnits);
  }

  bool operator <(Money other) => compareTo(other) < 0;
  bool operator <=(Money other) => compareTo(other) <= 0;
  bool operator >(Money other) => compareTo(other) > 0;
  bool operator >=(Money other) => compareTo(other) >= 0;

  /// Formats the amount as an exact decimal string using integer/BigInt arithmetic only.
  ///
  /// Uses [BigInt] internally so [minInt64] formats accurately without overflow or
  /// floating-point rounding.
  String toDecimalString() {
    final exponent = currency.minorUnitExponent;
    final sign = amountMinorUnits < 0 ? '-' : '';
    final absValue = BigInt.from(amountMinorUnits).abs();

    if (exponent == 0) {
      return '$sign$absValue';
    }

    final divisor = BigInt.from(10).pow(exponent);
    final whole = absValue ~/ divisor;
    final fraction = (absValue % divisor).toString().padLeft(exponent, '0');
    return '$sign$whole.$fraction';
  }

  /// Formats the exact decimal amount followed by the ISO 4217 currency code.
  String formatWithCode() => '${toDecimalString()} ${currency.code}';

  void _assertSameCurrency(Money other, String operation) {
    if (currency != other.currency) {
      throw CurrencyMismatchException(
        'Cannot $operation money of different currencies: '
        '${currency.code} and ${other.currency.code}.',
      );
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Money &&
          runtimeType == other.runtimeType &&
          currency == other.currency &&
          amountMinorUnits == other.amountMinorUnits);

  @override
  int get hashCode => Object.hash(currency, amountMinorUnits);

  @override
  String toString() => formatWithCode();
}
