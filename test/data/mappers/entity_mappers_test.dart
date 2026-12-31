import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:finance_tracker/data/database/app_database.dart' as db;
import 'package:finance_tracker/data/mappers/category_mapper.dart';
import 'package:finance_tracker/data/mappers/payment_method_mapper.dart';
import 'package:finance_tracker/data/mappers/transaction_mapper.dart';
import 'package:finance_tracker/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const created = 1798718400000;
  const updated = 1798722000000;
  const deleted = 1798725600000;

  group('CategoryMapper', () {
    test('round-trips domain <-> Drift with nullable and enum fields', () {
      for (final type in CategoryType.values) {
        for (final syncStatus in SyncStatus.values) {
          final domain = Category(
            id: 'cat-${type.name}-${syncStatus.name}',
            name: 'Category ${type.name}',
            type: type,
            icon: type == CategoryType.expense ? 'fastfood' : null,
            color: type == CategoryType.income ? '#00AA55' : null,
            active: type == CategoryType.expense,
            createdAt: created,
            updatedAt: updated,
            deletedAt: syncStatus == SyncStatus.conflict ? deleted : null,
            syncStatus: syncStatus,
            version: 4,
          );

          final driftRow = CategoryMapper.toDriftData(domain);
          expect(CategoryMapper.toDomain(driftRow), equals(domain));
        }
      }
    });

    test('toInsertCompanion resets sync metadata to pending and version 1', () {
      const domain = Category(
        id: 'cat-new',
        name: 'Groceries',
        type: CategoryType.expense,
        createdAt: created,
        updatedAt: updated,
        deletedAt: deleted,
        syncStatus: SyncStatus.synced,
        version: 9,
      );

      final companion = CategoryMapper.toInsertCompanion(domain);
      expect(companion.id, const Value('cat-new'));
      expect(companion.deletedAt, const Value<int?>(null));
      expect(companion.syncStatus, const Value(SyncStatus.pending));
      expect(companion.version, const Value(1));
    });
  });

  group('PaymentMethodMapper', () {
    test('round-trips domain <-> Drift across all kinds and nullability', () {
      for (final kind in PaymentMethodKind.values) {
        final domain = PaymentMethod(
          id: 'pm-${kind.name}',
          name: 'Method ${kind.name}',
          kind: kind,
          linkedCreditCardId: kind == PaymentMethodKind.creditCard
              ? 'cc-1'
              : null,
          active: true,
          createdAt: created,
          updatedAt: updated,
          deletedAt: null,
          syncStatus: SyncStatus.synced,
          version: 2,
        );

        final driftRow = PaymentMethodMapper.toDriftData(domain);
        expect(PaymentMethodMapper.toDomain(driftRow), equals(domain));
      }
    });

    test('toInsertCompanion resets sync metadata to pending and version 1', () {
      const domain = PaymentMethod(
        id: 'pm-new',
        name: 'Cash',
        kind: PaymentMethodKind.cash,
        createdAt: created,
        updatedAt: updated,
        deletedAt: deleted,
        syncStatus: SyncStatus.synced,
        version: 7,
      );

      final companion = PaymentMethodMapper.toInsertCompanion(domain);
      expect(companion.linkedCreditCardId, const Value<String?>(null));
      expect(companion.deletedAt, const Value<int?>(null));
      expect(companion.syncStatus, const Value(SyncStatus.pending));
      expect(companion.version, const Value(1));
    });
  });

  group('TransactionMapper', () {
    test('round-trips active currencies, historical BGN, all types/sources, and nullables', () {
      final cases = [
        (
          type: TransactionType.income,
          currency: Currency.fromActiveCode('INR'),
          amount: 125000,
          categoryId: 'cat-salary',
          counterPm: null,
          isCcBill: false,
          source: TransactionSource.manual,
        ),
        (
          type: TransactionType.expense,
          currency: Currency.fromActiveCode('JPY'),
          amount: 4500,
          categoryId: 'cat-food',
          counterPm: null,
          isCcBill: false,
          source: TransactionSource.aiReceipt,
        ),
        (
          type: TransactionType.expense,
          currency: Currency.fromActiveCode('KWD'),
          amount: 12345,
          categoryId: 'cat-travel',
          counterPm: null,
          isCcBill: false,
          source: TransactionSource.aiNaturalLanguage,
        ),
        (
          type: TransactionType.transfer,
          currency: Currency.fromActiveCode('USD'),
          amount: 50000,
          categoryId: null,
          counterPm: 'pm-card',
          isCcBill: true,
          source: TransactionSource.csvImport,
        ),
        (
          type: TransactionType.expense,
          currency: Currency.fromStoredCode('BGN'),
          amount: 1250,
          categoryId: 'cat-old',
          counterPm: null,
          isCcBill: false,
          source: TransactionSource.manual,
        ),
      ];

      for (var i = 0; i < cases.length; i++) {
        final c = cases[i];
        final date = i == 0
            ? TransactionDate(2024, 2, 29)
            : TransactionDate(2025 + (i % 2), 3 + i, 10 + i);
        final domain = Transaction(
          id: 'tx-$i',
          type: c.type,
          amount: Money(currency: c.currency, amountMinorUnits: c.amount),
          transactionDate: date,
          categoryId: c.categoryId,
          paymentMethodId: 'pm-primary',
          counterPaymentMethodId: c.counterPm,
          merchant: i.isEven ? 'Merchant $i' : null,
          description: i.isOdd ? 'Desc $i' : null,
          notes: i == 0 ? 'Note' : null,
          isCreditCardBillPayment: c.isCcBill,
          source: c.source,
          createdAt: created,
          updatedAt: updated,
          deletedAt: i == 4 ? deleted : null,
          syncStatus: SyncStatus.values[i % SyncStatus.values.length],
          version: i + 1,
        );

        final driftRow = TransactionMapper.toDriftData(domain);
        expect(driftRow.currency, c.currency.code);
        expect(driftRow.transactionDate, date.toUtcMidnightMs());
        expect(driftRow.amountMinorUnits, c.amount);

        final mappedBack = TransactionMapper.toDomain(driftRow);
        expect(mappedBack, equals(domain));
        expect(mappedBack.currency.isActive, equals(c.currency.isActive));
      }
    });

    test(
      'toInsertCompanion preserves fields and initializes sync metadata',
      () {
        final domain = Transaction(
          id: 'tx-insert',
          type: TransactionType.transfer,
          amount: Money(
            currency: Currency.fromActiveCode('USD'),
            amountMinorUnits: 9999,
          ),
          transactionDate: TransactionDate(2026, 12, 31),
          categoryId: null,
          paymentMethodId: 'pm-bank',
          counterPaymentMethodId: 'pm-card',
          isCreditCardBillPayment: true,
          source: TransactionSource.csvImport,
          createdAt: created,
          updatedAt: updated,
          deletedAt: deleted,
          syncStatus: SyncStatus.synced,
          version: 5,
        );

        final companion = TransactionMapper.toInsertCompanion(domain);
        expect(companion.currency, const Value('USD'));
        expect(
          companion.transactionDate,
          Value(TransactionDate(2026, 12, 31).toUtcMidnightMs()),
        );
        expect(companion.categoryId, const Value<String?>(null));
        expect(
          companion.counterPaymentMethodId,
          const Value<String?>('pm-card'),
        );
        expect(companion.isCreditCardBillPayment, const Value(true));
        expect(companion.source, const Value(TransactionSource.csvImport));
        expect(companion.deletedAt, const Value<int?>(null));
        expect(companion.syncStatus, const Value(SyncStatus.pending));
        expect(companion.version, const Value(1));
      },
    );

    test(
      'throws InvalidTransactionDateException for non-midnight Drift row',
      () {
        final badRow = db.Transaction(
          id: 'tx-bad-date',
          type: TransactionType.expense,
          amountMinorUnits: 100,
          currency: 'USD',
          transactionDate:
              TransactionDate(2026, 12, 31).toUtcMidnightMs() + 5000,
          categoryId: 'cat-1',
          paymentMethodId: 'pm-1',
          counterPaymentMethodId: null,
          merchant: null,
          description: null,
          notes: null,
          isCreditCardBillPayment: false,
          source: TransactionSource.manual,
          createdAt: created,
          updatedAt: updated,
          deletedAt: null,
          syncStatus: SyncStatus.pending,
          version: 1,
        );

        expect(
          () => TransactionMapper.toDomain(badRow),
          throwsA(isA<InvalidTransactionDateException>()),
        );
      },
    );
  });
}
