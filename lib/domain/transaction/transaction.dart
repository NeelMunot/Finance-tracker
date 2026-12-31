import '../common/financial_enums.dart';
import 'currency.dart';
import 'money.dart';
import 'transaction_date.dart';

const Object _unset = Object();

/// Immutable domain entity representing a financial transaction (ADR-008, ADR-009, ADR-010, ADR-014).
class Transaction {
  const Transaction({
    required this.id,
    required this.type,
    required this.amount,
    required this.transactionDate,
    this.categoryId,
    required this.paymentMethodId,
    this.counterPaymentMethodId,
    this.merchant,
    this.description,
    this.notes,
    this.isCreditCardBillPayment = false,
    this.source = TransactionSource.manual,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.syncStatus = SyncStatus.pending,
    this.version = 1,
  });

  final String id;
  final TransactionType type;
  final Money amount;
  final TransactionDate transactionDate;

  /// Required for `INCOME`/`EXPENSE`; must be `null` for `TRANSFER`.
  final String? categoryId;

  /// Primary payment method: destination for `INCOME`; source for `EXPENSE` and `TRANSFER`.
  final String paymentMethodId;

  /// Destination payment method for `TRANSFER` (credit-card bill payment) only.
  final String? counterPaymentMethodId;

  final String? merchant;
  final String? description;
  final String? notes;

  /// True only for a `TRANSFER` paying down a credit card (ADR-006, ADR-008).
  final bool isCreditCardBillPayment;
  final TransactionSource source;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final SyncStatus syncStatus;
  final int version;

  int get amountMinorUnits => amount.amountMinorUnits;
  Currency get currency => amount.currency;
  bool get isDeleted => deletedAt != null;

  /// Trims whitespace and converts empty strings to `null` without arbitrary length caps.
  static String? normalizeOptionalText(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Returns a copy with [merchant], [description], and [notes] normalized.
  Transaction normalizeText() => copyWith(
    merchant: normalizeOptionalText(merchant),
    description: normalizeOptionalText(description),
    notes: normalizeOptionalText(notes),
  );

  Transaction copyWith({
    String? id,
    TransactionType? type,
    Money? amount,
    TransactionDate? transactionDate,
    Object? categoryId = _unset,
    String? paymentMethodId,
    Object? counterPaymentMethodId = _unset,
    Object? merchant = _unset,
    Object? description = _unset,
    Object? notes = _unset,
    bool? isCreditCardBillPayment,
    TransactionSource? source,
    int? createdAt,
    int? updatedAt,
    Object? deletedAt = _unset,
    SyncStatus? syncStatus,
    int? version,
  }) {
    return Transaction(
      id: id ?? this.id,
      type: type ?? this.type,
      amount: amount ?? this.amount,
      transactionDate: transactionDate ?? this.transactionDate,
      categoryId: identical(categoryId, _unset)
          ? this.categoryId
          : categoryId as String?,
      paymentMethodId: paymentMethodId ?? this.paymentMethodId,
      counterPaymentMethodId: identical(counterPaymentMethodId, _unset)
          ? this.counterPaymentMethodId
          : counterPaymentMethodId as String?,
      merchant: identical(merchant, _unset)
          ? this.merchant
          : merchant as String?,
      description: identical(description, _unset)
          ? this.description
          : description as String?,
      notes: identical(notes, _unset) ? this.notes : notes as String?,
      isCreditCardBillPayment:
          isCreditCardBillPayment ?? this.isCreditCardBillPayment,
      source: source ?? this.source,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: identical(deletedAt, _unset)
          ? this.deletedAt
          : deletedAt as int?,
      syncStatus: syncStatus ?? this.syncStatus,
      version: version ?? this.version,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Transaction &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          type == other.type &&
          amount == other.amount &&
          transactionDate == other.transactionDate &&
          categoryId == other.categoryId &&
          paymentMethodId == other.paymentMethodId &&
          counterPaymentMethodId == other.counterPaymentMethodId &&
          merchant == other.merchant &&
          description == other.description &&
          notes == other.notes &&
          isCreditCardBillPayment == other.isCreditCardBillPayment &&
          source == other.source &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt &&
          deletedAt == other.deletedAt &&
          syncStatus == other.syncStatus &&
          version == other.version);

  @override
  int get hashCode => Object.hash(
    id,
    type,
    amount,
    transactionDate,
    categoryId,
    paymentMethodId,
    counterPaymentMethodId,
    merchant,
    description,
    notes,
    isCreditCardBillPayment,
    source,
    createdAt,
    updatedAt,
    deletedAt,
    syncStatus,
    version,
  );

  /// Privacy-safe summary omitting sensitive amounts, merchants, and notes.
  @override
  String toString() => 'Transaction(id: $id, type: $type, version: $version)';
}
