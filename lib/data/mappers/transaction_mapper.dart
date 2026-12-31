import 'package:drift/drift.dart';

import '../../domain/common/financial_enums.dart';
import '../../domain/transaction/currency.dart';
import '../../domain/transaction/money.dart';
import '../../domain/transaction/transaction.dart';
import '../../domain/transaction/transaction_date.dart';
import '../database/app_database.dart' as db;

/// Bidirectional mapper between Drift [db.Transaction] records and domain [Transaction] entities.
abstract final class TransactionMapper {
  static Transaction toDomain(db.Transaction row) {
    // Use stored-code lookup so historical withdrawn currencies (e.g. BGN) remain readable.
    final currency = Currency.fromStoredCode(row.currency);
    final amount = Money(
      currency: currency,
      amountMinorUnits: row.amountMinorUnits,
    );
    final date = TransactionDate.fromUtcMidnightMs(row.transactionDate);

    return Transaction(
      id: row.id,
      type: row.type,
      amount: amount,
      transactionDate: date,
      categoryId: row.categoryId,
      paymentMethodId: row.paymentMethodId,
      counterPaymentMethodId: row.counterPaymentMethodId,
      merchant: row.merchant,
      description: row.description,
      notes: row.notes,
      isCreditCardBillPayment: row.isCreditCardBillPayment,
      source: row.source,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
      syncStatus: row.syncStatus,
      version: row.version,
    );
  }

  /// Lossless 1-to-1 conversion to the Drift data class.
  static db.Transaction toDriftData(Transaction entity) {
    return db.Transaction(
      id: entity.id,
      type: entity.type,
      amountMinorUnits: entity.amount.amountMinorUnits,
      currency: entity.amount.currency.code,
      transactionDate: entity.transactionDate.toUtcMidnightMs(),
      categoryId: entity.categoryId,
      paymentMethodId: entity.paymentMethodId,
      counterPaymentMethodId: entity.counterPaymentMethodId,
      merchant: entity.merchant,
      description: entity.description,
      notes: entity.notes,
      isCreditCardBillPayment: entity.isCreditCardBillPayment,
      source: entity.source,
      createdAt: entity.createdAt,
      updatedAt: entity.updatedAt,
      deletedAt: entity.deletedAt,
      syncStatus: entity.syncStatus,
      version: entity.version,
    );
  }

  /// Builds an insert companion enforcing initial local sync metadata (`pending`, version `1`).
  static db.TransactionsCompanion toInsertCompanion(Transaction entity) {
    return db.TransactionsCompanion.insert(
      id: entity.id,
      type: entity.type,
      amountMinorUnits: entity.amount.amountMinorUnits,
      currency: entity.amount.currency.code,
      transactionDate: entity.transactionDate.toUtcMidnightMs(),
      categoryId: Value(entity.categoryId),
      paymentMethodId: entity.paymentMethodId,
      counterPaymentMethodId: Value(entity.counterPaymentMethodId),
      merchant: Value(entity.merchant),
      description: Value(entity.description),
      notes: Value(entity.notes),
      isCreditCardBillPayment: Value(entity.isCreditCardBillPayment),
      source: Value(entity.source),
      createdAt: entity.createdAt,
      updatedAt: entity.updatedAt,
      deletedAt: const Value(null),
      syncStatus: const Value(SyncStatus.pending),
      version: const Value(1),
    );
  }
}
