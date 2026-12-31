import 'package:drift/drift.dart';

import '../../domain/common/financial_enums.dart';
import '../../domain/payment_method/payment_method.dart';
import '../database/app_database.dart' as db;

/// Bidirectional mapper between Drift [db.PaymentMethod] records and domain [PaymentMethod] entities.
abstract final class PaymentMethodMapper {
  static PaymentMethod toDomain(db.PaymentMethod row) {
    return PaymentMethod(
      id: row.id,
      name: row.name,
      kind: row.kind,
      linkedCreditCardId: row.linkedCreditCardId,
      active: row.active,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
      syncStatus: row.syncStatus,
      version: row.version,
    );
  }

  /// Lossless 1-to-1 conversion to the Drift data class.
  static db.PaymentMethod toDriftData(PaymentMethod entity) {
    return db.PaymentMethod(
      id: entity.id,
      name: entity.name,
      kind: entity.kind,
      linkedCreditCardId: entity.linkedCreditCardId,
      active: entity.active,
      createdAt: entity.createdAt,
      updatedAt: entity.updatedAt,
      deletedAt: entity.deletedAt,
      syncStatus: entity.syncStatus,
      version: entity.version,
    );
  }

  /// Builds an insert companion enforcing initial local sync metadata (`pending`, version `1`).
  static db.PaymentMethodsCompanion toInsertCompanion(PaymentMethod entity) {
    return db.PaymentMethodsCompanion.insert(
      id: entity.id,
      name: entity.name,
      kind: entity.kind,
      linkedCreditCardId: Value(entity.linkedCreditCardId),
      active: Value(entity.active),
      createdAt: entity.createdAt,
      updatedAt: entity.updatedAt,
      deletedAt: const Value(null),
      syncStatus: const Value(SyncStatus.pending),
      version: const Value(1),
    );
  }
}
