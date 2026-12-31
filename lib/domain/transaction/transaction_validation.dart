import '../category/category.dart';
import '../common/financial_enums.dart';
import '../payment_method/payment_method.dart';
import 'transaction.dart';
import 'transaction_exceptions.dart';

/// Operation mode supplied to [TransactionValidator] to distinguish creates from updates.
enum TransactionValidationOperation { create, update }

/// Pure-domain resolved reference context required by [TransactionValidator].
///
/// Decouples financial validation from repositories and database queries while allowing
/// historical archived/soft-deleted references and unchanged historical currencies to be
/// verified during updates.
class TransactionValidationContext {
  const TransactionValidationContext({
    required this.operation,
    required this.primaryPaymentMethod,
    this.category,
    this.counterPaymentMethod,
    this.existingTransaction,
  });

  final TransactionValidationOperation operation;
  final Category? category;
  final PaymentMethod primaryPaymentMethod;
  final PaymentMethod? counterPaymentMethod;
  final Transaction? existingTransaction;
}

/// Pure-domain validator enforcing all v1 financial invariants (ADR-003, ADR-006, ADR-008, ADR-009, ADR-010, ADR-014, ADR-015).
class TransactionValidator {
  const TransactionValidator();

  /// Convenience static entry point delegating to a const [TransactionValidator].
  static void validateTransaction(
    Transaction proposed,
    TransactionValidationContext context,
  ) => const TransactionValidator().validate(proposed, context);

  /// Validates [proposed] against [context], throwing a typed [TransactionValidationException]
  /// on the first violated invariant.
  void validate(Transaction proposed, TransactionValidationContext context) {
    // 1. Operation & existingTransaction consistency.
    final existing = _verifyOperationConsistency(proposed, context);

    // 2. Structural IDs, lifecycle state, bookkeeping timestamps, and amount positivity.
    _verifyStructuralFields(proposed);

    // 3. Transaction-type field shapes (before context entity checks so malformed shapes
    //    produce domain type/transfer errors rather than context mismatch errors).
    _verifyTypeFieldShapes(proposed);

    // 4. Identity consistency of all resolved context entities.
    _verifyContextIdentityConsistency(proposed, context);

    // 5. Resolved category type and payment-method kind semantics.
    _verifyResolvedSemantics(proposed, context);

    // 6. Active vs historical currency lifecycle (ADR-009 amendment).
    _verifyCurrencyLifecycle(proposed, context, existing);

    // 7. Archived (`active == false`) and soft-deleted (`deletedAt != null`) reference lifecycle.
    _verifyReferenceLifecycles(proposed, context, existing);
  }

  Transaction? _verifyOperationConsistency(
    Transaction proposed,
    TransactionValidationContext context,
  ) {
    final existing = context.existingTransaction;
    switch (context.operation) {
      case TransactionValidationOperation.create:
        if (existing != null) {
          throw const ValidationContextMismatchException(
            'Create operation must not include an existingTransaction in context.',
          );
        }
        return null;
      case TransactionValidationOperation.update:
        if (existing == null) {
          throw const ValidationContextMismatchException(
            'Update operation requires an existingTransaction in context.',
          );
        }
        if (existing.id != proposed.id) {
          throw ValidationContextMismatchException(
            'Context existingTransaction ID (${existing.id}) does not match '
            'proposed transaction ID (${proposed.id}).',
          );
        }
        if (existing.deletedAt != null) {
          throw const InvalidTransactionStateException(
            'Cannot update a soft-deleted transaction.',
          );
        }
        if (proposed.createdAt != existing.createdAt) {
          throw const ImmutableTransactionFieldException(
            'createdAt cannot be modified during an update.',
          );
        }
        return existing;
    }
  }

  void _verifyStructuralFields(Transaction proposed) {
    if (proposed.id.trim().isEmpty) {
      throw const InvalidTransactionIdException(
        'Transaction ID must not be empty or blank.',
      );
    }
    if (proposed.paymentMethodId.trim().isEmpty) {
      throw const InvalidPaymentMethodReferenceException(
        'Primary paymentMethodId must not be empty or blank.',
      );
    }
    if (proposed.categoryId != null && proposed.categoryId!.trim().isEmpty) {
      throw const InvalidCategoryReferenceException(
        'categoryId must not be empty or blank when provided.',
      );
    }
    if (proposed.counterPaymentMethodId != null &&
        proposed.counterPaymentMethodId!.trim().isEmpty) {
      throw const InvalidPaymentMethodReferenceException(
        'counterPaymentMethodId must not be empty or blank when provided.',
      );
    }
    if (proposed.deletedAt != null) {
      throw const InvalidTransactionStateException(
        'Transactions created or updated via validator cannot carry a deletedAt tombstone.',
      );
    }
    if (proposed.version < 1) {
      throw const InvalidTransactionStateException(
        'Transaction version must be at least 1.',
      );
    }
    if (proposed.createdAt < 0 || proposed.updatedAt < proposed.createdAt) {
      throw const InvalidTransactionTimestampException(
        'Transaction timestamps must satisfy createdAt >= 0 and updatedAt >= createdAt.',
      );
    }
    if (!proposed.amount.isPositive) {
      throw const InvalidTransactionAmountException(
        'Persisted transaction amount must be strictly positive (amountMinorUnits > 0).',
      );
    }
  }

  void _verifyTypeFieldShapes(Transaction proposed) {
    switch (proposed.type) {
      case TransactionType.income:
      case TransactionType.expense:
        if (proposed.categoryId == null) {
          throw InvalidCategoryReferenceException(
            '${proposed.type.name.toUpperCase()} transactions require a categoryId.',
          );
        }
        if (proposed.counterPaymentMethodId != null) {
          throw InvalidTransactionTypeException(
            '${proposed.type.name.toUpperCase()} transactions must not have a counterPaymentMethodId.',
          );
        }
        if (proposed.isCreditCardBillPayment) {
          throw InvalidTransactionTypeException(
            '${proposed.type.name.toUpperCase()} transactions must have isCreditCardBillPayment = false.',
          );
        }
      case TransactionType.transfer:
        if (proposed.categoryId != null) {
          throw const InvalidTransferException(
            'TRANSFER transactions must not have a categoryId.',
          );
        }
        if (proposed.counterPaymentMethodId == null) {
          throw const InvalidTransferException(
            'TRANSFER transactions require a counterPaymentMethodId.',
          );
        }
        if (!proposed.isCreditCardBillPayment) {
          throw const InvalidTransferException(
            'In v1, TRANSFER transactions must have isCreditCardBillPayment = true (ADR-008).',
          );
        }
        if (proposed.paymentMethodId == proposed.counterPaymentMethodId) {
          throw const InvalidTransferException(
            'Transfer source and destination payment methods must differ.',
          );
        }
    }
  }

  void _verifyContextIdentityConsistency(
    Transaction proposed,
    TransactionValidationContext context,
  ) {
    if (context.primaryPaymentMethod.id != proposed.paymentMethodId) {
      throw ValidationContextMismatchException(
        'Context primaryPaymentMethod ID (${context.primaryPaymentMethod.id}) '
        'does not match proposed paymentMethodId (${proposed.paymentMethodId}).',
      );
    }

    if (proposed.categoryId != null) {
      if (context.category == null ||
          context.category!.id != proposed.categoryId) {
        throw ValidationContextMismatchException(
          'Context category ID (${context.category?.id}) does not match '
          'proposed categoryId (${proposed.categoryId}).',
        );
      }
    } else if (context.category != null) {
      throw const ValidationContextMismatchException(
        'Context category must be null when proposed transaction has no categoryId.',
      );
    }

    if (proposed.counterPaymentMethodId != null) {
      if (context.counterPaymentMethod == null ||
          context.counterPaymentMethod!.id != proposed.counterPaymentMethodId) {
        throw ValidationContextMismatchException(
          'Context counterPaymentMethod ID (${context.counterPaymentMethod?.id}) '
          'does not match proposed counterPaymentMethodId (${proposed.counterPaymentMethodId}).',
        );
      }
    } else if (context.counterPaymentMethod != null) {
      throw const ValidationContextMismatchException(
        'Context counterPaymentMethod must be null when proposed counterPaymentMethodId is null.',
      );
    }
  }

  void _verifyResolvedSemantics(
    Transaction proposed,
    TransactionValidationContext context,
  ) {
    switch (proposed.type) {
      case TransactionType.income:
        if (context.category!.type != CategoryType.income) {
          throw const InvalidCategoryTypeException(
            'INCOME transactions require an INCOME category.',
          );
        }
      case TransactionType.expense:
        if (context.category!.type != CategoryType.expense) {
          throw const InvalidCategoryTypeException(
            'EXPENSE transactions require an EXPENSE category.',
          );
        }
      case TransactionType.transfer:
        final sourceKind = context.primaryPaymentMethod.kind;
        if (sourceKind != PaymentMethodKind.cash &&
            sourceKind != PaymentMethodKind.bank) {
          throw const InvalidTransferException(
            'Transfer source payment method must be CASH or BANK (ADR-008).',
          );
        }
        // linkedCreditCardId remains optional per ADR-015.
        if (context.counterPaymentMethod!.kind !=
            PaymentMethodKind.creditCard) {
          throw const InvalidTransferException(
            'Transfer destination payment method must be CREDIT_CARD (ADR-008).',
          );
        }
    }
  }

  void _verifyCurrencyLifecycle(
    Transaction proposed,
    TransactionValidationContext context,
    Transaction? existing,
  ) {
    final isUnchangedHistoricalCurrency =
        context.operation == TransactionValidationOperation.update &&
        existing != null &&
        proposed.currency == existing.currency;

    if (!isUnchangedHistoricalCurrency && !proposed.currency.isActive) {
      throw WithdrawnCurrencyException(
        proposed.currency.code,
        withdrawalDate: proposed.currency.withdrawalDate,
      );
    }
  }

  void _verifyReferenceLifecycles(
    Transaction proposed,
    TransactionValidationContext context,
    Transaction? existing,
  ) {
    final category = context.category;
    if (category != null) {
      final isUnchangedCategory =
          context.operation == TransactionValidationOperation.update &&
          existing?.categoryId != null &&
          proposed.categoryId == existing!.categoryId;
      if (!isUnchangedCategory) {
        _assertEntityActiveAndNotDeleted(
          label: 'Category',
          id: category.id,
          active: category.active,
          deletedAt: category.deletedAt,
        );
      }
    }

    final isUnchangedPrimaryPm =
        context.operation == TransactionValidationOperation.update &&
        existing != null &&
        proposed.paymentMethodId == existing.paymentMethodId;
    if (!isUnchangedPrimaryPm) {
      _assertEntityActiveAndNotDeleted(
        label: 'Primary payment method',
        id: context.primaryPaymentMethod.id,
        active: context.primaryPaymentMethod.active,
        deletedAt: context.primaryPaymentMethod.deletedAt,
      );
    }

    final counterPm = context.counterPaymentMethod;
    if (counterPm != null) {
      final isUnchangedCounterPm =
          context.operation == TransactionValidationOperation.update &&
          existing?.counterPaymentMethodId != null &&
          proposed.counterPaymentMethodId == existing!.counterPaymentMethodId;
      if (!isUnchangedCounterPm) {
        _assertEntityActiveAndNotDeleted(
          label: 'Counter payment method',
          id: counterPm.id,
          active: counterPm.active,
          deletedAt: counterPm.deletedAt,
        );
      }
    }
  }

  void _assertEntityActiveAndNotDeleted({
    required String label,
    required String id,
    required bool active,
    required int? deletedAt,
  }) {
    if (deletedAt != null) {
      throw DeletedReferenceException(
        '$label "$id" has been soft-deleted and cannot be assigned.',
      );
    }
    if (!active) {
      throw InactiveReferenceException(
        '$label "$id" is archived and cannot be assigned.',
      );
    }
  }
}
