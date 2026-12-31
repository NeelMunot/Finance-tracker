import 'package:finance_tracker/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const validator = TransactionValidator();
  final usd = Currency.fromActiveCode('USD');
  final eur = Currency.fromActiveCode('EUR');
  final historicBgn = Currency.fromStoredCode('BGN');

  const now = 1798718400000;
  final date = TransactionDate(2026, 12, 31);

  Category makeCategory({
    String id = 'cat-expense',
    CategoryType type = CategoryType.expense,
    bool active = true,
    int? deletedAt,
  }) => Category(
    id: id,
    name: 'Test Category',
    type: type,
    active: active,
    createdAt: now,
    updatedAt: now,
    deletedAt: deletedAt,
  );

  PaymentMethod makePm({
    String id = 'pm-bank',
    PaymentMethodKind kind = PaymentMethodKind.bank,
    String? linkedCreditCardId,
    bool active = true,
    int? deletedAt,
  }) => PaymentMethod(
    id: id,
    name: 'Test PM',
    kind: kind,
    linkedCreditCardId: linkedCreditCardId,
    active: active,
    createdAt: now,
    updatedAt: now,
    deletedAt: deletedAt,
  );

  Transaction makeTx({
    String id = 'tx-1',
    TransactionType type = TransactionType.expense,
    Money? amount,
    TransactionDate? transactionDate,
    String? categoryId = 'cat-expense',
    String paymentMethodId = 'pm-bank',
    String? counterPaymentMethodId,
    String? merchant,
    String? description,
    String? notes,
    bool isCreditCardBillPayment = false,
    TransactionSource source = TransactionSource.manual,
    int createdAt = now,
    int updatedAt = now,
    int? deletedAt,
    int version = 1,
  }) => Transaction(
    id: id,
    type: type,
    amount: amount ?? Money(currency: usd, amountMinorUnits: 5000),
    transactionDate: transactionDate ?? date,
    categoryId: categoryId,
    paymentMethodId: paymentMethodId,
    counterPaymentMethodId: counterPaymentMethodId,
    merchant: merchant,
    description: description,
    notes: notes,
    isCreditCardBillPayment: isCreditCardBillPayment,
    source: source,
    createdAt: createdAt,
    updatedAt: updatedAt,
    deletedAt: deletedAt,
    version: version,
  );

  group('Valid transactions', () {
    test('accepts valid INCOME creation', () {
      final incomeCat = makeCategory(id: 'cat-inc', type: CategoryType.income);
      final bankPm = makePm(id: 'pm-bank', kind: PaymentMethodKind.bank);
      final tx = makeTx(
        type: TransactionType.income,
        categoryId: incomeCat.id,
        paymentMethodId: bankPm.id,
      );
      expect(
        () => validator.validate(
          tx,
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            category: incomeCat,
            primaryPaymentMethod: bankPm,
          ),
        ),
        returnsNormally,
      );
    });

    test('accepts valid EXPENSE creation including unlinked card, backdated date, and long text', () {
      final expCat = makeCategory();
      final unlinkedCard = makePm(
        id: 'pm-card-unlinked',
        kind: PaymentMethodKind.creditCard,
      );
      final tx = makeTx(
        categoryId: expCat.id,
        paymentMethodId: unlinkedCard.id,
        transactionDate: TransactionDate(1999, 1, 1),
        merchant: 'M' * 500,
        description: 'D' * 1000,
        notes: 'N' * 5000,
      );
      expect(
        () => validator.validate(
          tx,
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            category: expCat,
            primaryPaymentMethod: unlinkedCard,
          ),
        ),
        returnsNormally,
      );
    });

    test('accepts valid future-dated transaction (no arbitrary +24h cap)', () {
      final expCat = makeCategory();
      final bankPm = makePm();
      final tx = makeTx(transactionDate: TransactionDate(2030, 6, 15));
      expect(
        () => validator.validate(
          tx,
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            category: expCat,
            primaryPaymentMethod: bankPm,
          ),
        ),
        returnsNormally,
      );
    });

    test('accepts valid TRANSFER creation from CASH or BANK to linked or unlinked CREDIT_CARD', () {
      final cash = makePm(id: 'pm-cash', kind: PaymentMethodKind.cash);
      final bank = makePm(id: 'pm-bank', kind: PaymentMethodKind.bank);
      final unlinkedCard = makePm(
        id: 'pm-card-unlinked',
        kind: PaymentMethodKind.creditCard,
      );
      final linkedCard = makePm(
        id: 'pm-card-linked',
        kind: PaymentMethodKind.creditCard,
        linkedCreditCardId: 'cc-1',
      );

      for (final pair in [(cash, unlinkedCard), (bank, linkedCard)]) {
        final tx = makeTx(
          type: TransactionType.transfer,
          categoryId: null,
          paymentMethodId: pair.$1.id,
          counterPaymentMethodId: pair.$2.id,
          isCreditCardBillPayment: true,
        );
        expect(
          () => validator.validate(
            tx,
            TransactionValidationContext(
              operation: TransactionValidationOperation.create,
              primaryPaymentMethod: pair.$1,
              counterPaymentMethod: pair.$2,
            ),
          ),
          returnsNormally,
        );
      }
    });
  });

  group('Amount, type, and ADR-008 TRANSFER invariants', () {
    test('rejects zero and negative transaction amounts', () {
      final cat = makeCategory();
      final pm = makePm();
      for (final units in [0, -1, -500]) {
        final tx = makeTx(
          amount: Money(currency: usd, amountMinorUnits: units),
        );
        expect(
          () => validator.validate(
            tx,
            TransactionValidationContext(
              operation: TransactionValidationOperation.create,
              category: cat,
              primaryPaymentMethod: pm,
            ),
          ),
          throwsA(isA<InvalidTransactionAmountException>()),
        );
      }
    });

    test(
      'rejects invalid INCOME/EXPENSE shapes and mismatched category types',
      () {
        final incCat = makeCategory(id: 'cat-inc', type: CategoryType.income);
        final expCat = makeCategory(id: 'cat-exp', type: CategoryType.expense);
        final bank = makePm(id: 'pm-bank');
        final card = makePm(id: 'pm-card', kind: PaymentMethodKind.creditCard);

        // Missing categoryId on EXPENSE
        expect(
          () => validator.validate(
            makeTx(categoryId: null),
            TransactionValidationContext(
              operation: TransactionValidationOperation.create,
              primaryPaymentMethod: bank,
            ),
          ),
          throwsA(isA<InvalidCategoryReferenceException>()),
        );

        // Counter PM on EXPENSE
        expect(
          () => validator.validate(
            makeTx(categoryId: expCat.id, counterPaymentMethodId: card.id),
            TransactionValidationContext(
              operation: TransactionValidationOperation.create,
              category: expCat,
              primaryPaymentMethod: bank,
              counterPaymentMethod: card,
            ),
          ),
          throwsA(isA<InvalidTransactionTypeException>()),
        );

        // isCreditCardBillPayment = true on INCOME
        expect(
          () => validator.validate(
            makeTx(
              type: TransactionType.income,
              categoryId: incCat.id,
              isCreditCardBillPayment: true,
            ),
            TransactionValidationContext(
              operation: TransactionValidationOperation.create,
              category: incCat,
              primaryPaymentMethod: bank,
            ),
          ),
          throwsA(isA<InvalidTransactionTypeException>()),
        );

        // Mismatched category types
        expect(
          () => validator.validate(
            makeTx(type: TransactionType.income, categoryId: expCat.id),
            TransactionValidationContext(
              operation: TransactionValidationOperation.create,
              category: expCat,
              primaryPaymentMethod: bank,
            ),
          ),
          throwsA(isA<InvalidCategoryTypeException>()),
        );
        expect(
          () => validator.validate(
            makeTx(type: TransactionType.expense, categoryId: incCat.id),
            TransactionValidationContext(
              operation: TransactionValidationOperation.create,
              category: incCat,
              primaryPaymentMethod: bank,
            ),
          ),
          throwsA(isA<InvalidCategoryTypeException>()),
        );
      },
    );

    test('rejects invalid TRANSFER combinations under ADR-008', () {
      final expCat = makeCategory();
      final cash = makePm(id: 'pm-cash', kind: PaymentMethodKind.cash);
      final bank = makePm(id: 'pm-bank', kind: PaymentMethodKind.bank);
      final wallet = makePm(id: 'pm-wallet', kind: PaymentMethodKind.wallet);
      final card = makePm(id: 'pm-card', kind: PaymentMethodKind.creditCard);
      final card2 = makePm(id: 'pm-card-2', kind: PaymentMethodKind.creditCard);

      // Category present on TRANSFER
      expect(
        () => validator.validate(
          makeTx(
            type: TransactionType.transfer,
            categoryId: expCat.id,
            paymentMethodId: bank.id,
            counterPaymentMethodId: card.id,
            isCreditCardBillPayment: true,
          ),
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            category: expCat,
            primaryPaymentMethod: bank,
            counterPaymentMethod: card,
          ),
        ),
        throwsA(isA<InvalidTransferException>()),
      );

      // Missing counter PM
      expect(
        () => validator.validate(
          makeTx(
            type: TransactionType.transfer,
            categoryId: null,
            paymentMethodId: bank.id,
            isCreditCardBillPayment: true,
          ),
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            primaryPaymentMethod: bank,
          ),
        ),
        throwsA(isA<InvalidTransferException>()),
      );

      // isCreditCardBillPayment = false
      expect(
        () => validator.validate(
          makeTx(
            type: TransactionType.transfer,
            categoryId: null,
            paymentMethodId: bank.id,
            counterPaymentMethodId: card.id,
            isCreditCardBillPayment: false,
          ),
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            primaryPaymentMethod: bank,
            counterPaymentMethod: card,
          ),
        ),
        throwsA(isA<InvalidTransferException>()),
      );

      // Same source and destination
      expect(
        () => validator.validate(
          makeTx(
            type: TransactionType.transfer,
            categoryId: null,
            paymentMethodId: card.id,
            counterPaymentMethodId: card.id,
            isCreditCardBillPayment: true,
          ),
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            primaryPaymentMethod: card,
            counterPaymentMethod: card,
          ),
        ),
        throwsA(isA<InvalidTransferException>()),
      );

      // Invalid source kinds (CREDIT_CARD, WALLET)
      for (final badSource in [card2, wallet]) {
        expect(
          () => validator.validate(
            makeTx(
              type: TransactionType.transfer,
              categoryId: null,
              paymentMethodId: badSource.id,
              counterPaymentMethodId: card.id,
              isCreditCardBillPayment: true,
            ),
            TransactionValidationContext(
              operation: TransactionValidationOperation.create,
              primaryPaymentMethod: badSource,
              counterPaymentMethod: card,
            ),
          ),
          throwsA(isA<InvalidTransferException>()),
        );
      }

      // Invalid destination kinds (CASH, BANK, WALLET)
      for (final badDest in [cash, wallet]) {
        expect(
          () => validator.validate(
            makeTx(
              type: TransactionType.transfer,
              categoryId: null,
              paymentMethodId: bank.id,
              counterPaymentMethodId: badDest.id,
              isCreditCardBillPayment: true,
            ),
            TransactionValidationContext(
              operation: TransactionValidationOperation.create,
              primaryPaymentMethod: bank,
              counterPaymentMethod: badDest,
            ),
          ),
          throwsA(isA<InvalidTransferException>()),
        );
      }
    });
  });

  group('Operation and TransactionValidationContext consistency', () {
    test('enforces create vs update existingTransaction contract', () {
      final cat = makeCategory();
      final pm = makePm();
      final tx = makeTx();

      // create with existingTransaction
      expect(
        () => validator.validate(
          tx,
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            category: cat,
            primaryPaymentMethod: pm,
            existingTransaction: tx,
          ),
        ),
        throwsA(isA<ValidationContextMismatchException>()),
      );

      // update without existingTransaction
      expect(
        () => validator.validate(
          tx,
          TransactionValidationContext(
            operation: TransactionValidationOperation.update,
            category: cat,
            primaryPaymentMethod: pm,
          ),
        ),
        throwsA(isA<ValidationContextMismatchException>()),
      );

      // update with mismatched existingTransaction ID
      expect(
        () => validator.validate(
          tx,
          TransactionValidationContext(
            operation: TransactionValidationOperation.update,
            category: cat,
            primaryPaymentMethod: pm,
            existingTransaction: makeTx(id: 'tx-other'),
          ),
        ),
        throwsA(isA<ValidationContextMismatchException>()),
      );

      // update mutating createdAt
      expect(
        () => validator.validate(
          tx.copyWith(createdAt: now + 10, updatedAt: now + 20),
          TransactionValidationContext(
            operation: TransactionValidationOperation.update,
            category: cat,
            primaryPaymentMethod: pm,
            existingTransaction: tx,
          ),
        ),
        throwsA(isA<ImmutableTransactionFieldException>()),
      );

      // update on soft-deleted existing transaction
      expect(
        () => validator.validate(
          tx.copyWith(updatedAt: now + 10),
          TransactionValidationContext(
            operation: TransactionValidationOperation.update,
            category: cat,
            primaryPaymentMethod: pm,
            existingTransaction: tx.copyWith(deletedAt: now),
          ),
        ),
        throwsA(isA<InvalidTransactionStateException>()),
      );
    });

    test('rejects mismatched or extraneous context entities', () {
      final cat = makeCategory(id: 'cat-expense');
      final otherCat = makeCategory(id: 'cat-other');
      final bank = makePm(id: 'pm-bank');
      final otherPm = makePm(id: 'pm-other');
      final card = makePm(id: 'pm-card', kind: PaymentMethodKind.creditCard);
      final expense = makeTx(categoryId: cat.id, paymentMethodId: bank.id);

      // Mismatched category ID
      expect(
        () => validator.validate(
          expense,
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            category: otherCat,
            primaryPaymentMethod: bank,
          ),
        ),
        throwsA(isA<ValidationContextMismatchException>()),
      );

      // Missing category
      expect(
        () => validator.validate(
          expense,
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            primaryPaymentMethod: bank,
          ),
        ),
        throwsA(isA<ValidationContextMismatchException>()),
      );

      // Mismatched primary PM ID
      expect(
        () => validator.validate(
          expense,
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            category: cat,
            primaryPaymentMethod: otherPm,
          ),
        ),
        throwsA(isA<ValidationContextMismatchException>()),
      );

      // Extraneous counter PM on expense
      expect(
        () => validator.validate(
          expense,
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            category: cat,
            primaryPaymentMethod: bank,
            counterPaymentMethod: card,
          ),
        ),
        throwsA(isA<ValidationContextMismatchException>()),
      );

      // Extraneous category on transfer
      final transfer = makeTx(
        type: TransactionType.transfer,
        categoryId: null,
        paymentMethodId: bank.id,
        counterPaymentMethodId: card.id,
        isCreditCardBillPayment: true,
      );
      expect(
        () => validator.validate(
          transfer,
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            category: cat,
            primaryPaymentMethod: bank,
            counterPaymentMethod: card,
          ),
        ),
        throwsA(isA<ValidationContextMismatchException>()),
      );

      // Mismatched counter PM ID on transfer
      expect(
        () => validator.validate(
          transfer,
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            primaryPaymentMethod: bank,
            counterPaymentMethod: otherPm,
          ),
        ),
        throwsA(isA<ValidationContextMismatchException>()),
      );
    });
  });

  group('Archived and soft-deleted historical reference rules', () {
    test('rejects archived and deleted references on create', () {
      final activeCat = makeCategory(id: 'cat-active');
      final archivedCat = makeCategory(id: 'cat-archived', active: false);
      final deletedCat = makeCategory(id: 'cat-deleted', deletedAt: now);

      final activeBank = makePm(id: 'pm-bank');
      final archivedBank = makePm(id: 'pm-bank-arch', active: false);
      final deletedBank = makePm(id: 'pm-bank-del', deletedAt: now);

      final archivedCard = makePm(
        id: 'pm-card-arch',
        kind: PaymentMethodKind.creditCard,
        active: false,
      );
      final deletedCard = makePm(
        id: 'pm-card-del',
        kind: PaymentMethodKind.creditCard,
        deletedAt: now,
      );

      expect(
        () => validator.validate(
          makeTx(categoryId: archivedCat.id, paymentMethodId: activeBank.id),
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            category: archivedCat,
            primaryPaymentMethod: activeBank,
          ),
        ),
        throwsA(isA<InactiveReferenceException>()),
      );

      expect(
        () => validator.validate(
          makeTx(categoryId: deletedCat.id, paymentMethodId: activeBank.id),
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            category: deletedCat,
            primaryPaymentMethod: activeBank,
          ),
        ),
        throwsA(isA<DeletedReferenceException>()),
      );

      expect(
        () => validator.validate(
          makeTx(categoryId: activeCat.id, paymentMethodId: archivedBank.id),
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            category: activeCat,
            primaryPaymentMethod: archivedBank,
          ),
        ),
        throwsA(isA<InactiveReferenceException>()),
      );

      expect(
        () => validator.validate(
          makeTx(categoryId: activeCat.id, paymentMethodId: deletedBank.id),
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            category: activeCat,
            primaryPaymentMethod: deletedBank,
          ),
        ),
        throwsA(isA<DeletedReferenceException>()),
      );

      expect(
        () => validator.validate(
          makeTx(
            type: TransactionType.transfer,
            categoryId: null,
            paymentMethodId: activeBank.id,
            counterPaymentMethodId: archivedCard.id,
            isCreditCardBillPayment: true,
          ),
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            primaryPaymentMethod: activeBank,
            counterPaymentMethod: archivedCard,
          ),
        ),
        throwsA(isA<InactiveReferenceException>()),
      );

      expect(
        () => validator.validate(
          makeTx(
            type: TransactionType.transfer,
            categoryId: null,
            paymentMethodId: activeBank.id,
            counterPaymentMethodId: deletedCard.id,
            isCreditCardBillPayment: true,
          ),
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            primaryPaymentMethod: activeBank,
            counterPaymentMethod: deletedCard,
          ),
        ),
        throwsA(isA<DeletedReferenceException>()),
      );
    });

    test('allows unchanged archived and soft-deleted references on update, rejects replacements', () {
      final archivedCat = makeCategory(id: 'cat-arch', active: false);
      final deletedCat = makeCategory(id: 'cat-del', deletedAt: now);
      final archivedBank = makePm(id: 'pm-bank-arch', active: false);
      final deletedCard = makePm(
        id: 'pm-card-del',
        kind: PaymentMethodKind.creditCard,
        deletedAt: now,
      );
      final activeBank = makePm(id: 'pm-bank-active');

      final existingExp = makeTx(
        categoryId: archivedCat.id,
        paymentMethodId: archivedBank.id,
      );
      expect(
        () => validator.validate(
          existingExp.copyWith(notes: 'updated note', updatedAt: now + 100),
          TransactionValidationContext(
            operation: TransactionValidationOperation.update,
            category: archivedCat,
            primaryPaymentMethod: archivedBank,
            existingTransaction: existingExp,
          ),
        ),
        returnsNormally,
      );

      final existingDeletedCatExp = makeTx(
        categoryId: deletedCat.id,
        paymentMethodId: activeBank.id,
      );
      expect(
        () => validator.validate(
          existingDeletedCatExp.copyWith(
            notes: 'still allowed',
            updatedAt: now + 100,
          ),
          TransactionValidationContext(
            operation: TransactionValidationOperation.update,
            category: deletedCat,
            primaryPaymentMethod: activeBank,
            existingTransaction: existingDeletedCatExp,
          ),
        ),
        returnsNormally,
      );

      final existingTransfer = makeTx(
        type: TransactionType.transfer,
        categoryId: null,
        paymentMethodId: activeBank.id,
        counterPaymentMethodId: deletedCard.id,
        isCreditCardBillPayment: true,
      );
      expect(
        () => validator.validate(
          existingTransfer.copyWith(notes: 'kept card', updatedAt: now + 100),
          TransactionValidationContext(
            operation: TransactionValidationOperation.update,
            primaryPaymentMethod: activeBank,
            counterPaymentMethod: deletedCard,
            existingTransaction: existingTransfer,
          ),
        ),
        returnsNormally,
      );

      // Replacing category with soft-deleted category fails
      expect(
        () => validator.validate(
          existingExp.copyWith(categoryId: deletedCat.id),
          TransactionValidationContext(
            operation: TransactionValidationOperation.update,
            category: deletedCat,
            primaryPaymentMethod: archivedBank,
            existingTransaction: existingExp,
          ),
        ),
        throwsA(isA<DeletedReferenceException>()),
      );

      // Replacing payment method with archived payment method fails
      expect(
        () => validator.validate(
          existingDeletedCatExp.copyWith(paymentMethodId: archivedBank.id),
          TransactionValidationContext(
            operation: TransactionValidationOperation.update,
            category: deletedCat,
            primaryPaymentMethod: archivedBank,
            existingTransaction: existingDeletedCatExp,
          ),
        ),
        throwsA(isA<InactiveReferenceException>()),
      );
    });
  });

  group('Historical currency lifecycle rules', () {
    test('rejects withdrawn BGN on create even when backdated', () {
      final cat = makeCategory();
      final pm = makePm();
      final backdatedBgnTx = makeTx(
        amount: Money(currency: historicBgn, amountMinorUnits: 1250),
        transactionDate: TransactionDate(2024, 6, 15),
      );
      expect(
        () => validator.validate(
          backdatedBgnTx,
          TransactionValidationContext(
            operation: TransactionValidationOperation.create,
            category: cat,
            primaryPaymentMethod: pm,
          ),
        ),
        throwsA(isA<WithdrawnCurrencyException>()),
      );
    });

    test(
      'allows retaining unchanged BGN on update and replacing with active EUR',
      () {
        final cat = makeCategory();
        final pm = makePm();
        final existingBgn = makeTx(
          amount: Money(currency: historicBgn, amountMinorUnits: 1250),
        );

        // Retaining unchanged historical currency BGN succeeds
        expect(
          () => validator.validate(
            existingBgn.copyWith(
              amount: Money(currency: historicBgn, amountMinorUnits: 2500),
              notes: 'corrected amount',
              updatedAt: now + 100,
            ),
            TransactionValidationContext(
              operation: TransactionValidationOperation.update,
              category: cat,
              primaryPaymentMethod: pm,
              existingTransaction: existingBgn,
            ),
          ),
          returnsNormally,
        );

        // Replacing BGN with active EUR succeeds
        expect(
          () => validator.validate(
            existingBgn.copyWith(
              amount: Money(currency: eur, amountMinorUnits: 640),
              updatedAt: now + 100,
            ),
            TransactionValidationContext(
              operation: TransactionValidationOperation.update,
              category: cat,
              primaryPaymentMethod: pm,
              existingTransaction: existingBgn,
            ),
          ),
          returnsNormally,
        );

        // Replacing EUR with withdrawn BGN fails
        final existingEur = makeTx(
          amount: Money(currency: eur, amountMinorUnits: 640),
        );
        expect(
          () => validator.validate(
            existingEur.copyWith(
              amount: Money(currency: historicBgn, amountMinorUnits: 1250),
              updatedAt: now + 100,
            ),
            TransactionValidationContext(
              operation: TransactionValidationOperation.update,
              category: cat,
              primaryPaymentMethod: pm,
              existingTransaction: existingEur,
            ),
          ),
          throwsA(isA<WithdrawnCurrencyException>()),
        );
      },
    );
  });

  group('Text normalization and privacy-safe toString', () {
    test(
      'trims whitespace, converts empty strings to null, hides sensitive data',
      () {
        final tx = makeTx(
          merchant: '  Coffee Shop  ',
          description: '   ',
          notes: '',
        ).normalizeText();

        expect(tx.merchant, 'Coffee Shop');
        expect(tx.description, isNull);
        expect(tx.notes, isNull);
        expect(tx.toString(), isNot(contains('Coffee Shop')));
        expect(tx.toString(), isNot(contains('5000')));
      },
    );
  });
}
