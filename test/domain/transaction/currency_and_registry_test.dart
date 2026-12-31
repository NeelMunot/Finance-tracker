import 'package:finance_tracker/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Iso4217Manifest provenance', () {
    test('records official SIX endpoints including list-two.doc and full SHA-256 hashes', () {
      final manifest = Iso4217Registry.manifest;
      final sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

      expect(manifest.retrievalTimestamp, isNotEmpty);
      expect(manifest.generatorVersion, isNotEmpty);
      expect(manifest.listOnePublishedDate, isNotEmpty);
      expect(manifest.listThreePublishedDate, isNotEmpty);

      expect(manifest.listOneUrl, endsWith('/list-one.xml'));
      expect(manifest.listTwoUrl, endsWith('/list-two.doc'));
      expect(manifest.listThreeUrl, endsWith('/list-three.xml'));

      expect(sha256Pattern.hasMatch(manifest.listOneSha256), isTrue);
      expect(sha256Pattern.hasMatch(manifest.listTwoSha256), isTrue);
      expect(sha256Pattern.hasMatch(manifest.listThreeSha256), isTrue);
    });
  });

  group('Currency active registry lookups', () {
    test('resolves active currencies with authoritative minor units', () {
      final usd = Currency.fromActiveCode('USD');
      final inr = Currency.fromActiveCode('INR');
      final eur = Currency.fromActiveCode('EUR');
      final jpy = Currency.fromActiveCode('JPY');
      final krw = Currency.fromActiveCode('KRW');
      final kwd = Currency.fromActiveCode('KWD');
      final bhd = Currency.fromActiveCode('BHD');

      expect(usd.minorUnitExponent, 2);
      expect(usd.numericCode, '840');
      expect(usd.isActive, isTrue);
      expect(usd.isHistorical, isFalse);
      expect(usd.withdrawalDate, isNull);

      expect(inr.minorUnitExponent, 2);
      expect(inr.numericCode, '356');
      expect(eur.minorUnitExponent, 2);
      expect(jpy.minorUnitExponent, 0);
      expect(krw.minorUnitExponent, 0);
      expect(kwd.minorUnitExponent, 3);
      expect(bhd.minorUnitExponent, 3);
    });

    test('keeps List One currencies active even if also listed historically in List Three', () {
      for (final code in ['EUR', 'IDR', 'MWK', 'PEN', 'RON', 'SDG', 'TRY']) {
        expect(Iso4217Registry.isActiveCode(code), isTrue);
        expect(Iso4217Registry.isHistoricalCode(code), isFalse);
        expect(Currency.fromActiveCode(code).isActive, isTrue);
      }
    });
  });

  group('Currency exclusions and historical policy', () {
    test('excludes all SIX List Two registered fund codes', () {
      const funds = [
        'BOV',
        'CHE',
        'CHW',
        'CLF',
        'COU',
        'MXV',
        'USN',
        'UYI',
        'UYW',
        'XAD',
      ];
      for (final code in funds) {
        expect(
          Iso4217Registry.exclusionReasonFor(code),
          ExcludedCurrencyReason.registeredFund,
          reason: '$code should be excluded as registeredFund',
        );
        expect(
          () => Currency.fromActiveCode(code),
          throwsA(
            isA<UnsupportedCurrencyException>().having(
              (e) => e.reason,
              'reason',
              ExcludedCurrencyReason.registeredFund,
            ),
          ),
        );
        expect(
          () => Currency.fromStoredCode(code),
          throwsA(
            isA<UnsupportedCurrencyException>().having(
              (e) => e.reason,
              'reason',
              ExcludedCurrencyReason.registeredFund,
            ),
          ),
        );
      }
    });

    test(
      'excludes precious metals, special/testing codes, and historic funds',
      () {
        for (final code in ['XAU', 'XAG', 'XPT', 'XPD']) {
          expect(
            () => Currency.fromActiveCode(code),
            throwsA(
              isA<UnsupportedCurrencyException>().having(
                (e) => e.reason,
                'reason',
                ExcludedCurrencyReason.preciousMetal,
              ),
            ),
          );
        }

        for (final code in [
          'XTS',
          'XXX',
          'XDR',
          'XUA',
          'XSU',
          'XBA',
          'XBB',
          'XBC',
          'XBD',
        ]) {
          expect(
            () => Currency.fromActiveCode(code),
            throwsA(
              isA<UnsupportedCurrencyException>().having(
                (e) => e.reason,
                'reason',
                ExcludedCurrencyReason.specialPurpose,
              ),
            ),
          );
        }

        for (final code in ['USS', 'XEU', 'XFO', 'XFU', 'XRE', 'CHC', 'ECV']) {
          expect(
            () => Currency.fromStoredCode(code),
            throwsA(
              isA<UnsupportedCurrencyException>().having(
                (e) => e.reason,
                'reason',
                ExcludedCurrencyReason.historicFundOrSpecial,
              ),
            ),
            reason: '$code should be excluded as historicFundOrSpecial',
          );
        }

        for (final code in ['ALK', 'BGJ', 'BUK', 'ILP', 'MTP', 'SUR', 'VNC']) {
          expect(
            () => Currency.fromStoredCode(code),
            throwsA(
              isA<UnsupportedCurrencyException>().having(
                (e) => e.reason,
                'reason',
                ExcludedCurrencyReason.unsupportedMinorUnit,
              ),
            ),
            reason: '$code should be excluded as unsupportedMinorUnit',
          );
        }
      },
    );

    test(
      'verifies audited historical minor-unit exponents for 0, 2, and 3',
      () {
        for (final code in [
          'ADP',
          'AON',
          'BEF',
          'BYR',
          'ECS',
          'ESP',
          'GEK',
          'GRD',
          'ITL',
          'LUF',
          'MGF',
          'PTE',
          'ROL',
          'TJR',
          'TPE',
          'TRL',
        ]) {
          final currency = Currency.fromStoredCode(code);
          expect(currency.isHistorical, isTrue);
          expect(
            currency.minorUnitExponent,
            0,
            reason: '$code should have minor-unit exponent 0',
          );
        }

        final ydd = Currency.fromStoredCode('YDD');
        expect(ydd.isHistorical, isTrue);
        expect(ydd.minorUnitExponent, 3);

        for (final code in [
          'BGN',
          'HRK',
          'ANG',
          'ZWL',
          'DEM',
          'FRF',
          'RUR',
          'YUM',
        ]) {
          final currency = Currency.fromStoredCode(code);
          expect(currency.isHistorical, isTrue);
          expect(
            currency.minorUnitExponent,
            2,
            reason: '$code should have minor-unit exponent 2',
          );
        }
      },
    );

    test(
      'verifies audited historical minor-unit exponents for 0, 2, and 3',
      () {
        for (final code in [
          'ADP',
          'AON',
          'BEF',
          'BYR',
          'ECS',
          'ESP',
          'GEK',
          'GRD',
          'ITL',
          'LUF',
          'MGF',
          'PTE',
          'ROL',
          'TJR',
          'TPE',
          'TRL',
        ]) {
          final currency = Currency.fromStoredCode(code);
          expect(currency.isHistorical, isTrue);
          expect(
            currency.minorUnitExponent,
            0,
            reason: '$code should have minor-unit exponent 0',
          );
        }

        final ydd = Currency.fromStoredCode('YDD');
        expect(ydd.isHistorical, isTrue);
        expect(ydd.minorUnitExponent, 3);

        for (final code in [
          'BGN',
          'HRK',
          'ANG',
          'ZWL',
          'DEM',
          'FRF',
          'RUR',
          'YUM',
        ]) {
          final currency = Currency.fromStoredCode(code);
          expect(currency.isHistorical, isTrue);
          expect(
            currency.minorUnitExponent,
            2,
            reason: '$code should have minor-unit exponent 2',
          );
        }
      },
    );

    test('rejects BGN for active lookup but retains historical definition for reading', () {
      expect(Iso4217Registry.isActiveCode('BGN'), isFalse);
      expect(Iso4217Registry.isHistoricalCode('BGN'), isTrue);

      expect(
        () => Currency.fromActiveCode('BGN'),
        throwsA(
          isA<WithdrawnCurrencyException>()
              .having((e) => e.code, 'code', 'BGN')
              .having((e) => e.withdrawalDate, 'withdrawalDate', '2026-01'),
        ),
      );

      final historicBgn = Currency.fromStoredCode('BGN');
      expect(historicBgn.code, 'BGN');
      expect(historicBgn.isActive, isFalse);
      expect(historicBgn.isHistorical, isTrue);
      expect(historicBgn.minorUnitExponent, 2);
      expect(historicBgn.withdrawalDate, '2026-01');
      expect(
        Money(currency: historicBgn, amountMinorUnits: 1250).formatWithCode(),
        '12.50 BGN',
      );
    });

    test('rejects unknown and malformed currency codes', () {
      for (final code in ['BTC', 'XYZ', 'QWE']) {
        expect(
          () => Currency.fromActiveCode(code),
          throwsA(isA<UnknownCurrencyException>()),
        );
        expect(
          () => Currency.fromStoredCode(code),
          throwsA(isA<UnknownCurrencyException>()),
        );
      }

      for (final code in ['usd', 'US', 'USDD', '123', '', ' USD ', r'US$']) {
        expect(
          () => Currency.fromActiveCode(code),
          throwsA(isA<InvalidCurrencyCodeException>()),
        );
        expect(
          () => Currency.fromStoredCode(code),
          throwsA(isA<InvalidCurrencyCodeException>()),
        );
      }
    });
  });

  group('Currency canonical value equality', () {
    test('independently constructed instances with same code are equal', () {
      final fromActive = Currency.fromActiveCode('USD');
      final fromStored = Currency.fromStoredCode('USD');
      final eur = Currency.fromActiveCode('EUR');

      expect(identical(fromActive, fromStored), isFalse);
      expect(fromActive, equals(fromStored));
      expect(fromActive.hashCode, equals(fromStored.hashCode));
      expect(fromActive, isNot(equals(eur)));
      expect(fromActive.toString(), 'USD');
    });

    test('tryFromActiveCode and tryFromStoredCode return null on invalid', () {
      expect(Iso4217Registry.tryFromActiveCode('BGN'), isNull);
      expect(Iso4217Registry.tryFromStoredCode('BGN')?.code, 'BGN');
      expect(Iso4217Registry.tryFromActiveCode('USN'), isNull);
      expect(Iso4217Registry.tryFromStoredCode('BTC'), isNull);
    });
  });
}
