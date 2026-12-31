import 'iso4217_manifest.dart';
import 'transaction_exceptions.dart';

part 'iso4217_registry_data.dart';

final RegExp _currencyCodePattern = RegExp(r'^[A-Z]{3}$');

class _CurrencyDefinition {
  const _CurrencyDefinition({
    required this.code,
    required this.numericCode,
    required this.name,
    required this.minorUnitExponent,
    this.withdrawalDate,
  });

  final String code;
  final String? numericCode;
  final String name;
  final int minorUnitExponent;
  final String? withdrawalDate;
}

/// Canonical ISO 4217 currency value object controlled exclusively by [Iso4217Registry].
///
/// Arbitrary caller construction is prohibited so minor-unit precision and metadata
/// always match the authoritative bundled SIX Group registry.
class Currency {
  Currency._({
    required this.code,
    required this.numericCode,
    required this.name,
    required this.minorUnitExponent,
    required this.isActive,
    this.withdrawalDate,
  });

  /// Canonical 3-letter uppercase ASCII ISO 4217 code (e.g. `'INR'`, `'USD'`).
  final String code;

  /// Optional ISO 4217 3-digit numeric code (e.g. `'356'`, `'840'`).
  final String? numericCode;

  /// Official currency name from the SIX Group registry.
  final String name;

  /// Supported decimal minor-unit precision (`0`, `2`, or `3`).
  final int minorUnitExponent;

  /// True for active currencies from SIX List One; false for withdrawn historical currencies.
  final bool isActive;

  /// True when the currency is a withdrawn historical denomination from SIX List Three.
  bool get isHistorical => !isActive;

  /// Withdrawal date reported by SIX List Three (e.g. `'2026-01'` for `BGN`), if historical.
  final String? withdrawalDate;

  /// Resolves an active ISO 4217 transaction currency.
  ///
  /// Throws [InvalidCurrencyCodeException] for malformed strings,
  /// [WithdrawnCurrencyException] for withdrawn historical currencies (such as `BGN`),
  /// [UnsupportedCurrencyException] for excluded funds/metals/special codes, and
  /// [UnknownCurrencyException] for unrecognized codes.
  factory Currency.fromActiveCode(String code) {
    _validateShape(code);

    final active = _activeCurrencyDefinitions[code];
    if (active != null) {
      return Currency._(
        code: active.code,
        numericCode: active.numericCode,
        name: active.name,
        minorUnitExponent: active.minorUnitExponent,
        isActive: true,
      );
    }

    final historical = _historicalCurrencyDefinitions[code];
    if (historical != null) {
      throw WithdrawnCurrencyException(
        code,
        withdrawalDate: historical.withdrawalDate,
      );
    }

    final excludedReason = _excludedCurrencyReasons[code];
    if (excludedReason != null) {
      throw UnsupportedCurrencyException(code, reason: excludedReason);
    }

    throw UnknownCurrencyException(code);
  }

  /// Resolves either an active or withdrawn historical ISO 4217 currency for reading
  /// previously persisted records or retaining an unchanged historical currency on edit.
  ///
  /// Still rejects malformed, unknown, and excluded codes (funds, precious metals,
  /// special/testing codes, and unsupported minor-unit exponents).
  factory Currency.fromStoredCode(String code) {
    _validateShape(code);

    final active = _activeCurrencyDefinitions[code];
    if (active != null) {
      return Currency._(
        code: active.code,
        numericCode: active.numericCode,
        name: active.name,
        minorUnitExponent: active.minorUnitExponent,
        isActive: true,
      );
    }

    final historical = _historicalCurrencyDefinitions[code];
    if (historical != null) {
      return Currency._(
        code: historical.code,
        numericCode: historical.numericCode,
        name: historical.name,
        minorUnitExponent: historical.minorUnitExponent,
        isActive: false,
        withdrawalDate: historical.withdrawalDate,
      );
    }

    final excludedReason = _excludedCurrencyReasons[code];
    if (excludedReason != null) {
      throw UnsupportedCurrencyException(code, reason: excludedReason);
    }

    throw UnknownCurrencyException(code);
  }

  static void _validateShape(String code) {
    if (!_currencyCodePattern.hasMatch(code)) {
      throw InvalidCurrencyCodeException(code);
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Currency &&
          runtimeType == other.runtimeType &&
          code == other.code);

  @override
  int get hashCode => code.hashCode;

  @override
  String toString() => code;
}

/// Read-only access to the offline bundled SIX Group ISO 4217 currency registry.
abstract final class Iso4217Registry {
  /// Provenance metadata computed from the exact downloaded SIX source bytes.
  static Iso4217Manifest get manifest => currentIso4217Manifest;

  /// Whether [code] is an active supported transaction currency.
  static bool isActiveCode(String code) =>
      _activeCurrencyDefinitions.containsKey(code);

  /// Whether [code] is a withdrawn historical currency retained for reading.
  static bool isHistoricalCode(String code) =>
      _historicalCurrencyDefinitions.containsKey(code);

  /// Returns the exclusion reason if [code] is an explicitly excluded SIX ISO 4217 code.
  static ExcludedCurrencyReason? exclusionReasonFor(String code) =>
      _excludedCurrencyReasons[code];

  /// All active transaction currencies in alphabetical code order.
  static List<Currency> get activeCurrencies => _activeCurrencyDefinitions
      .values
      .map(
        (d) => Currency._(
          code: d.code,
          numericCode: d.numericCode,
          name: d.name,
          minorUnitExponent: d.minorUnitExponent,
          isActive: true,
        ),
      )
      .toList(growable: false);

  /// All withdrawn historical currencies retained for read/display compatibility.
  static List<Currency> get historicalCurrencies =>
      _historicalCurrencyDefinitions.values
          .map(
            (d) => Currency._(
              code: d.code,
              numericCode: d.numericCode,
              name: d.name,
              minorUnitExponent: d.minorUnitExponent,
              isActive: false,
              withdrawalDate: d.withdrawalDate,
            ),
          )
          .toList(growable: false);

  /// Attempts to resolve an active currency, returning `null` if unavailable or invalid.
  static Currency? tryFromActiveCode(String code) {
    if (!isActiveCode(code)) {
      return null;
    }
    return Currency.fromActiveCode(code);
  }

  /// Attempts to resolve an active or historical currency, returning `null` if unavailable or invalid.
  static Currency? tryFromStoredCode(String code) {
    if (!isActiveCode(code) && !isHistoricalCode(code)) {
      return null;
    }
    return Currency.fromStoredCode(code);
  }
}
