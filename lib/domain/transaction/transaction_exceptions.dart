/// Base exception for all transaction domain validation and currency errors.
class TransactionValidationException implements Exception {
  const TransactionValidationException(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Thrown when the validation context does not match the operation or proposed transaction.
class ValidationContextMismatchException
    extends TransactionValidationException {
  const ValidationContextMismatchException(super.message);
}

/// Thrown when a transaction ID is blank or otherwise invalid.
class InvalidTransactionIdException extends TransactionValidationException {
  const InvalidTransactionIdException(super.message);
}

/// Thrown when a persisted transaction amount is not strictly positive.
class InvalidTransactionAmountException extends TransactionValidationException {
  const InvalidTransactionAmountException(super.message);
}

/// Thrown when a transaction violates field-shape rules for its transaction type.
class InvalidTransactionTypeException extends TransactionValidationException {
  const InvalidTransactionTypeException(super.message);
}

/// Thrown when a category reference is missing or malformed for a transaction.
class InvalidCategoryReferenceException extends TransactionValidationException {
  const InvalidCategoryReferenceException(super.message);
}

/// Thrown when a category's type does not match the transaction's type.
class InvalidCategoryTypeException extends TransactionValidationException {
  const InvalidCategoryTypeException(super.message);
}

/// Thrown when a payment-method reference is missing or malformed.
class InvalidPaymentMethodReferenceException
    extends TransactionValidationException {
  const InvalidPaymentMethodReferenceException(super.message);
}

/// Thrown when a TRANSFER transaction violates v1 credit-card bill-payment rules (ADR-008).
class InvalidTransferException extends TransactionValidationException {
  const InvalidTransferException(super.message);
}

/// Thrown when a new or replacement reference points to an archived (`active = false`) entity.
class InactiveReferenceException extends TransactionValidationException {
  const InactiveReferenceException(super.message);
}

/// Thrown when a new or replacement reference points to a soft-deleted (`deletedAt != null`) entity.
class DeletedReferenceException extends TransactionValidationException {
  const DeletedReferenceException(super.message);
}

/// Thrown when an update attempts to alter an immutable transaction field (e.g. `createdAt`).
class ImmutableTransactionFieldException
    extends TransactionValidationException {
  const ImmutableTransactionFieldException(super.message);
}

/// Thrown when transaction bookkeeping timestamps are invalid.
class InvalidTransactionTimestampException
    extends TransactionValidationException {
  const InvalidTransactionTimestampException(super.message);
}

/// Thrown when a transaction carries an invalid lifecycle state (e.g. deleted or version < 1).
class InvalidTransactionStateException extends TransactionValidationException {
  const InvalidTransactionStateException(super.message);
}

/// Reason a code present in official SIX ISO 4217 lists is excluded from v1 transaction currencies.
enum ExcludedCurrencyReason {
  registeredFund,
  preciousMetal,
  specialPurpose,
  unsupportedMinorUnit,
  historicFundOrSpecial,
}

/// Base exception for ISO 4217 currency validation failures.
class CurrencyException extends TransactionValidationException {
  const CurrencyException(super.message);
}

/// Thrown when a currency string does not match the 3-uppercase-ASCII-letter shape.
class InvalidCurrencyCodeException extends CurrencyException {
  const InvalidCurrencyCodeException(this.code)
    : super(
        'Invalid ISO 4217 currency code format "$code". '
        'Expected exactly three uppercase ASCII letters (A-Z).',
      );

  final String code;
}

/// Thrown when a 3-letter code is absent from all SIX ISO 4217 lists.
class UnknownCurrencyException extends CurrencyException {
  const UnknownCurrencyException(this.code)
    : super('Unknown ISO 4217 currency code "$code".');

  final String code;
}

/// Thrown when a withdrawn historical currency is used for active lookup, creation, or replacement.
class WithdrawnCurrencyException extends CurrencyException {
  const WithdrawnCurrencyException(this.code, {this.withdrawalDate})
    : super(
        withdrawalDate == null
            ? 'Currency "$code" has been withdrawn from active ISO 4217 circulation '
                  'and cannot be used for new transactions or replacements.'
            : 'Currency "$code" was withdrawn effective $withdrawalDate '
                  'and cannot be used for new transactions or replacements.',
      );

  final String code;
  final String? withdrawalDate;
}

/// Thrown when an ISO 4217 code is intentionally excluded from ordinary transaction currencies.
class UnsupportedCurrencyException extends CurrencyException {
  const UnsupportedCurrencyException(this.code, {required this.reason})
    : super(
        'Currency code "$code" is not supported for transactions: $reason.',
      );

  final String code;
  final ExcludedCurrencyReason reason;
}

/// Thrown when an operation or comparison mixes two different currencies.
class CurrencyMismatchException implements Exception {
  const CurrencyMismatchException(this.message);

  final String message;

  @override
  String toString() => 'CurrencyMismatchException: $message';
}

/// Thrown when checked signed 64-bit [Money] arithmetic overflows or underflows.
class MoneyOverflowException implements Exception {
  const MoneyOverflowException(this.message);

  final String message;

  @override
  String toString() => 'MoneyOverflowException: $message';
}

/// Thrown when constructing or deserializing an invalid or out-of-range [TransactionDate].
class InvalidTransactionDateException implements Exception {
  const InvalidTransactionDateException(this.message);

  final String message;

  @override
  String toString() => 'InvalidTransactionDateException: $message';
}

/// Thrown when a transaction query filter or pagination cursor is invalid or incompatible.
class InvalidQueryFilterException implements Exception {
  const InvalidQueryFilterException(this.message);

  final String message;

  @override
  String toString() => 'InvalidQueryFilterException: $message';
}

/// Thrown when an expected active (non-deleted) transaction cannot be found.
class TransactionNotFoundException implements Exception {
  const TransactionNotFoundException(this.transactionId);

  final String transactionId;

  String get message => 'Active transaction "$transactionId" was not found.';

  @override
  String toString() => 'TransactionNotFoundException: $message';
}

/// Thrown when an expected non-deleted category cannot be found.
class CategoryNotFoundException implements Exception {
  const CategoryNotFoundException(this.categoryId);

  final String categoryId;

  String get message => 'Non-deleted category "$categoryId" was not found.';

  @override
  String toString() => 'CategoryNotFoundException: $message';
}

/// Thrown when an expected non-deleted payment method cannot be found.
class PaymentMethodNotFoundException implements Exception {
  const PaymentMethodNotFoundException(this.paymentMethodId);

  final String paymentMethodId;

  String get message =>
      'Non-deleted payment method "$paymentMethodId" was not found.';

  @override
  String toString() => 'PaymentMethodNotFoundException: $message';
}

/// Thrown when an optimistic-concurrency mutation encounters a version mismatch.
class StaleMutationException implements Exception {
  const StaleMutationException({
    required this.entityId,
    required this.expectedVersion,
    this.actualVersion,
    this.entityType = 'Transaction',
  });

  final String entityType;
  final String entityId;
  final int expectedVersion;
  final int? actualVersion;

  @override
  String toString() =>
      'StaleMutationException: Stale mutation on $entityType "$entityId" '
      '(expected version $expectedVersion, actual version ${actualVersion ?? 'unknown'}).';
}
