import 'package:finance_tracker/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final usd = Currency.fromActiveCode('USD');
  final eur = Currency.fromActiveCode('EUR');
  const now = 1798718400000;

  Transaction makeTx({
    required String id,
    TransactionType type = TransactionType.expense,
    Currency? currency,
    int amountMinorUnits = 1000,
    TransactionDate? date,
    String? categoryId = 'cat-1',
    String paymentMethodId = 'pm-bank',
    String? counterPaymentMethodId,
    String? merchant,
    bool isCreditCardBillPayment = false,
    TransactionSource source = TransactionSource.manual,
    int? deletedAt,
  }) => Transaction(
    id: id,
    type: type,
    amount: Money(
      currency: currency ?? usd,
      amountMinorUnits: amountMinorUnits,
    ),
    transactionDate: date ?? TransactionDate(2026, 12, 15),
    categoryId: categoryId,
    paymentMethodId: paymentMethodId,
    counterPaymentMethodId: counterPaymentMethodId,
    merchant: merchant,
    isCreditCardBillPayment: isCreditCardBillPayment,
    source: source,
    createdAt: now,
    updatedAt: now,
    deletedAt: deletedAt,
  );

  group('TransactionQueryFilter preconditions and validation', () {
    test('constructs default filter cleanly', () {
      final filter = TransactionQueryFilter();
      expect(filter.sortOption, TransactionSortOption.dateDesc);
      expect(filter.limit, 50);
      expect(filter.cursor, isNull);
    });

    test(
      'requires single currency for amount sorting and amount-range bounds',
      () {
        expect(
          () => TransactionQueryFilter(
            sortOption: TransactionSortOption.amountAsc,
          ),
          throwsA(isA<InvalidQueryFilterException>()),
        );
        expect(
          () => TransactionQueryFilter(
            sortOption: TransactionSortOption.amountDesc,
          ),
          throwsA(isA<InvalidQueryFilterException>()),
        );
        expect(
          () => TransactionQueryFilter(minAmountMinorUnits: 100),
          throwsA(isA<InvalidQueryFilterException>()),
        );
        expect(
          () => TransactionQueryFilter(maxAmountMinorUnits: 500),
          throwsA(isA<InvalidQueryFilterException>()),
        );

        final valid = TransactionQueryFilter(
          currency: usd,
          minAmountMinorUnits: 100,
          maxAmountMinorUnits: 500,
          sortOption: TransactionSortOption.amountAsc,
        );
        expect(valid.currency, equals(usd));
      },
    );

    test(
      'rejects invalid amount bounds, date bounds, limit, and empty sets',
      () {
        expect(
          () => TransactionQueryFilter(
            currency: usd,
            minAmountMinorUnits: 500,
            maxAmountMinorUnits: 100,
          ),
          throwsA(isA<InvalidQueryFilterException>()),
        );
        expect(
          () => TransactionQueryFilter(currency: usd, minAmountMinorUnits: -1),
          throwsA(isA<InvalidQueryFilterException>()),
        );
        expect(
          () => TransactionQueryFilter(currency: usd, maxAmountMinorUnits: 0),
          throwsA(isA<InvalidQueryFilterException>()),
        );
        expect(
          () => TransactionQueryFilter(
            startDate: TransactionDate(2026, 12, 20),
            endDate: TransactionDate(2026, 12, 10),
          ),
          throwsA(isA<InvalidQueryFilterException>()),
        );
        expect(
          () => TransactionQueryFilter(limit: 0),
          throwsA(isA<InvalidQueryFilterException>()),
        );
        expect(
          () => TransactionQueryFilter(types: const []),
          throwsA(isA<InvalidQueryFilterException>()),
        );
        expect(
          () => TransactionQueryFilter(sources: const []),
          throwsA(isA<InvalidQueryFilterException>()),
        );
        expect(
          () => TransactionQueryFilter(categoryIds: const []),
          throwsA(isA<InvalidQueryFilterException>()),
        );
        expect(
          () => TransactionQueryFilter(categoryIds: const ['  ']),
          throwsA(isA<InvalidQueryFilterException>()),
        );
        expect(
          () => TransactionQueryFilter(paymentMethodIds: const []),
          throwsA(isA<InvalidQueryFilterException>()),
        );
      },
    );
  });

  group('Cursor compatibility, currency consistency, and reset semantics', () {
    test('validates cursor/sort compatibility and amount-cursor currency', () {
      final dateCursor = TransactionDateCursor(
        transactionDate: TransactionDate(2026, 12, 15),
        lastId: 'tx-1',
      );
      final usdAmountCursor = TransactionAmountCursor(
        currency: usd,
        amountMinorUnits: 1000,
        lastId: 'tx-1',
      );

      // Valid combinations
      expect(
        () => TransactionQueryFilter(
          sortOption: TransactionSortOption.dateDesc,
          cursor: dateCursor,
        ),
        returnsNormally,
      );
      expect(
        () => TransactionQueryFilter(
          currency: usd,
          sortOption: TransactionSortOption.amountDesc,
          cursor: usdAmountCursor,
        ),
        returnsNormally,
      );

      // Mismatched cursor types
      expect(
        () => TransactionQueryFilter(
          sortOption: TransactionSortOption.dateDesc,
          cursor: usdAmountCursor,
        ),
        throwsA(isA<InvalidQueryFilterException>()),
      );
      expect(
        () => TransactionQueryFilter(
          currency: usd,
          sortOption: TransactionSortOption.amountAsc,
          cursor: dateCursor,
        ),
        throwsA(isA<InvalidQueryFilterException>()),
      );

      // Mismatched amount-cursor currency
      expect(
        () => TransactionQueryFilter(
          currency: eur,
          sortOption: TransactionSortOption.amountDesc,
          cursor: usdAmountCursor,
        ),
        throwsA(isA<InvalidQueryFilterException>()),
      );

      // Invalid cursor values
      expect(
        () => TransactionDateCursor(
          transactionDate: TransactionDate(2026, 12, 15),
          lastId: '  ',
        ),
        throwsA(isA<InvalidQueryFilterException>()),
      );
      expect(
        () => TransactionAmountCursor(
          currency: usd,
          amountMinorUnits: 0,
          lastId: 'tx-1',
        ),
        throwsA(isA<InvalidQueryFilterException>()),
      );
    });

    test(
      'resets cursor on resetToFirstPage and filter/sort changes in copyWith',
      () {
        final dateCursor = TransactionDateCursor(
          transactionDate: TransactionDate(2026, 12, 15),
          lastId: 'tx-1',
        );
        final initial = TransactionQueryFilter(cursor: dateCursor);

        expect(initial.resetToFirstPage().cursor, isNull);
        expect(initial.copyWith(merchantQuery: 'coffee').cursor, isNull);
        expect(
          initial.copyWith(sortOption: TransactionSortOption.dateAsc).cursor,
          isNull,
        );
        expect(initial.copyWith(limit: 20).cursor, equals(dateCursor));
      },
    );
  });

  group(
    'Pure-domain filtering, dual-endpoint matching, and keyset ordering',
    () {
      test('matches dual-endpoint paymentMethodIds for credit-card bills', () {
        final purchase = makeTx(
          id: 'tx-purchase',
          type: TransactionType.expense,
          paymentMethodId: 'pm-card',
        );
        final billPayment = makeTx(
          id: 'tx-bill',
          type: TransactionType.transfer,
          categoryId: null,
          paymentMethodId: 'pm-bank',
          counterPaymentMethodId: 'pm-card',
          isCreditCardBillPayment: true,
        );
        final cashExpense = makeTx(
          id: 'tx-cash',
          type: TransactionType.expense,
          paymentMethodId: 'pm-cash',
        );

        final cardFilter = TransactionQueryFilter(
          paymentMethodIds: ['pm-card'],
        );
        expect(cardFilter.matches(purchase), isTrue);
        expect(cardFilter.matches(billPayment), isTrue);
        expect(cardFilter.matches(cashExpense), isFalse);
      });

      test(
        'applies all filter dimensions and excludes soft-deleted transactions',
        () {
          final matching = makeTx(
            id: 'tx-match',
            type: TransactionType.expense,
            date: TransactionDate(2026, 12, 10),
            categoryId: 'cat-food',
            paymentMethodId: 'pm-card',
            amountMinorUnits: 2500,
            merchant: 'Blue Tokai Coffee',
            source: TransactionSource.aiReceipt,
          );
          final deleted = makeTx(
            id: 'tx-del',
            type: TransactionType.expense,
            date: TransactionDate(2026, 12, 10),
            categoryId: 'cat-food',
            paymentMethodId: 'pm-card',
            amountMinorUnits: 2500,
            merchant: 'Blue Tokai Coffee',
            source: TransactionSource.aiReceipt,
            deletedAt: now,
          );
          final wrongDate = makeTx(
            id: 'tx-date',
            type: TransactionType.expense,
            date: TransactionDate(2026, 12, 11),
            categoryId: 'cat-food',
            paymentMethodId: 'pm-card',
            amountMinorUnits: 2500,
            merchant: 'Blue Tokai Coffee',
            source: TransactionSource.aiReceipt,
          );

          final filter = TransactionQueryFilter(
            startDate: TransactionDate(2026, 12, 1),
            endDate: TransactionDate(2026, 12, 10),
            types: [TransactionType.expense],
            categoryIds: ['cat-food'],
            paymentMethodIds: ['pm-card'],
            currency: usd,
            minAmountMinorUnits: 1000,
            maxAmountMinorUnits: 3000,
            merchantQuery: '  tokai ',
            sources: [TransactionSource.aiReceipt],
            isCreditCardBillPayment: false,
          );

          expect(filter.matches(matching), isTrue);
          expect(filter.matches(deleted), isFalse);
          expect(filter.matches(wrongDate), isFalse);
          expect(
            filter.startDateInclusiveUtcMs,
            TransactionDate(2026, 12, 1).toUtcMidnightMs(),
          );
          expect(
            filter.endDateExclusiveUtcMs,
            TransactionDate(2026, 12, 11).toUtcMidnightMs(),
          );
        },
      );

      test('orders deterministically and advances keyset cursors for date and amount', () {
        final t1 = makeTx(
          id: 'tx-a',
          date: TransactionDate(2026, 12, 15),
          amountMinorUnits: 2000,
        );
        final t2 = makeTx(
          id: 'tx-b',
          date: TransactionDate(2026, 12, 15),
          amountMinorUnits: 2000,
        );
        final t3 = makeTx(
          id: 'tx-c',
          date: TransactionDate(2026, 12, 14),
          amountMinorUnits: 1000,
        );

        final dateDesc = TransactionQueryFilter(
          sortOption: TransactionSortOption.dateDesc,
        );
        final sortedDateDesc = [t3, t1, t2]..sort(dateDesc.compareTransactions);
        expect(sortedDateDesc.map((t) => t.id), ['tx-b', 'tx-a', 'tx-c']);

        final afterT2 = dateDesc.withCursor(
          TransactionDateCursor(
            transactionDate: t2.transactionDate,
            lastId: t2.id,
          ),
        );
        expect(afterT2.isStrictlyAfterCursor(t2), isFalse);
        expect(afterT2.isStrictlyAfterCursor(t1), isTrue);
        expect(afterT2.isStrictlyAfterCursor(t3), isTrue);

        final amountAsc = TransactionQueryFilter(
          currency: usd,
          sortOption: TransactionSortOption.amountAsc,
        );
        final sortedAmountAsc = [t2, t1, t3]
          ..sort(amountAsc.compareTransactions);
        expect(sortedAmountAsc.map((t) => t.id), ['tx-c', 'tx-a', 'tx-b']);

        final afterT3 = amountAsc.withCursor(
          TransactionAmountCursor(
            currency: usd,
            amountMinorUnits: t3.amountMinorUnits,
            lastId: t3.id,
          ),
        );
        expect(afterT3.isStrictlyAfterCursor(t3), isFalse);
        expect(afterT3.isStrictlyAfterCursor(t1), isTrue);
        expect(afterT3.isStrictlyAfterCursor(t2), isTrue);
      });

      test('supports order-independent set equality and hashCode', () {
        final f1 = TransactionQueryFilter(
          types: [TransactionType.income, TransactionType.expense],
          categoryIds: ['cat-a', 'cat-b'],
          paymentMethodIds: ['pm-1', 'pm-2'],
          sources: [TransactionSource.manual, TransactionSource.csvImport],
        );
        final f2 = TransactionQueryFilter(
          types: [TransactionType.expense, TransactionType.income],
          categoryIds: ['cat-b', 'cat-a'],
          paymentMethodIds: ['pm-2', 'pm-1'],
          sources: [TransactionSource.csvImport, TransactionSource.manual],
        );

        expect(f1, equals(f2));
        expect(f1.hashCode, equals(f2.hashCode));
      });
    },
  );
}
