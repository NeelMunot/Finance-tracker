import 'package:drift/drift.dart';

import '../../domain/common/financial_enums.dart';
import '../../domain/payment_method/payment_method.dart';
import '../../domain/payment_method/payment_method_repository.dart';
import '../../domain/transaction/transaction_exceptions.dart';
import '../database/app_database.dart' as db;
import '../mappers/payment_method_mapper.dart';

/// Drift-backed implementation of [PaymentMethodRepository] operating against Schema v1.
class DriftPaymentMethodRepository implements PaymentMethodRepository {
  DriftPaymentMethodRepository(this._database, {int Function()? clock})
    : _clock = clock ?? _defaultClock;

  final db.AppDatabase _database;
  final int Function() _clock;

  static int _defaultClock() => DateTime.now().toUtc().millisecondsSinceEpoch;

  @override
  Future<PaymentMethod> create(PaymentMethod paymentMethod) async {
    if (paymentMethod.deletedAt != null) {
      throw const InvalidTransactionStateException(
        'Cannot create a pre-deleted payment method.',
      );
    }

    return _database.transaction(() async {
      await _database
          .into(_database.paymentMethods)
          .insert(
            PaymentMethodMapper.toInsertCompanion(paymentMethod),
            mode: InsertMode.insert,
          );
      final persisted = await (_database.select(
        _database.paymentMethods,
      )..where((p) => p.id.equals(paymentMethod.id))).getSingle();
      return PaymentMethodMapper.toDomain(persisted);
    });
  }

  @override
  Future<PaymentMethod?> getById(String id) async {
    final row = await (_database.select(
      _database.paymentMethods,
    )..where((p) => p.id.equals(id) & p.deletedAt.isNull())).getSingleOrNull();
    return row == null ? null : PaymentMethodMapper.toDomain(row);
  }

  @override
  Future<PaymentMethod?> getByIdIncludeInactiveAndDeleted(String id) async {
    final row = await (_database.select(
      _database.paymentMethods,
    )..where((p) => p.id.equals(id))).getSingleOrNull();
    return row == null ? null : PaymentMethodMapper.toDomain(row);
  }

  @override
  Future<List<PaymentMethod>> getActive({PaymentMethodKind? kind}) async {
    final rows = await _activeQuery(kind: kind).get();
    return rows.map(PaymentMethodMapper.toDomain).toList(growable: false);
  }

  @override
  Stream<List<PaymentMethod>> watchActive({PaymentMethodKind? kind}) {
    return _activeQuery(kind: kind).watch().map(
      (rows) => rows.map(PaymentMethodMapper.toDomain).toList(growable: false),
    );
  }

  @override
  Future<PaymentMethod> update(
    PaymentMethod paymentMethod, {
    required int expectedVersion,
    int? updatedAt,
  }) async {
    if (paymentMethod.deletedAt != null) {
      throw const InvalidTransactionStateException(
        'Cannot soft-delete via update; use softDelete.',
      );
    }

    return _database.transaction(() async {
      final effectiveUpdatedAt = updatedAt ?? _clock();
      final rowsAffected =
          await (_database.update(_database.paymentMethods)..where(
                (p) =>
                    p.id.equals(paymentMethod.id) &
                    p.version.equals(expectedVersion) &
                    p.deletedAt.isNull(),
              ))
              .write(
                db.PaymentMethodsCompanion.custom(
                  name: Variable.withString(paymentMethod.name),
                  kind: Variable.withString(
                    const db.PaymentMethodKindConverter().toSql(
                      paymentMethod.kind,
                    ),
                  ),
                  linkedCreditCardId: Variable<String>(
                    paymentMethod.linkedCreditCardId,
                  ),
                  active: Variable.withBool(paymentMethod.active),
                  updatedAt: Variable.withInt(effectiveUpdatedAt),
                  syncStatus: Variable.withString(
                    const db.SyncStatusConverter().toSql(SyncStatus.pending),
                  ),
                  version: _database.paymentMethods.version + const Constant(1),
                ),
              );

      if (rowsAffected == 0) {
        final existing = await (_database.select(
          _database.paymentMethods,
        )..where((p) => p.id.equals(paymentMethod.id))).getSingleOrNull();
        if (existing == null || existing.deletedAt != null) {
          throw PaymentMethodNotFoundException(paymentMethod.id);
        }
        throw StaleMutationException(
          entityType: 'PaymentMethod',
          entityId: paymentMethod.id,
          expectedVersion: expectedVersion,
          actualVersion: existing.version,
        );
      }

      final persisted = await (_database.select(
        _database.paymentMethods,
      )..where((p) => p.id.equals(paymentMethod.id))).getSingle();
      return PaymentMethodMapper.toDomain(persisted);
    });
  }

  @override
  Future<void> softDelete(
    String id, {
    required int expectedVersion,
    required int deletedAt,
  }) async {
    await _database.transaction(() async {
      final rowsAffected =
          await (_database.update(_database.paymentMethods)..where(
                (p) =>
                    p.id.equals(id) &
                    p.version.equals(expectedVersion) &
                    p.deletedAt.isNull(),
              ))
              .write(
                db.PaymentMethodsCompanion.custom(
                  deletedAt: Variable<int>(deletedAt),
                  updatedAt: Variable.withInt(deletedAt),
                  syncStatus: Variable.withString(
                    const db.SyncStatusConverter().toSql(SyncStatus.pending),
                  ),
                  version: _database.paymentMethods.version + const Constant(1),
                ),
              );

      if (rowsAffected == 0) {
        final existing = await (_database.select(
          _database.paymentMethods,
        )..where((p) => p.id.equals(id))).getSingleOrNull();
        if (existing == null || existing.deletedAt != null) {
          throw PaymentMethodNotFoundException(id);
        }
        throw StaleMutationException(
          entityType: 'PaymentMethod',
          entityId: id,
          expectedVersion: expectedVersion,
          actualVersion: existing.version,
        );
      }
    });
  }

  SimpleSelectStatement<db.$PaymentMethodsTable, db.PaymentMethod>
  _activeQuery({PaymentMethodKind? kind}) {
    return _database.select(_database.paymentMethods)
      ..where((p) {
        var predicate = p.active.equals(true) & p.deletedAt.isNull();
        if (kind != null) {
          predicate = predicate & p.kind.equalsValue(kind);
        }
        return predicate;
      })
      ..orderBy([
        (p) => OrderingTerm.asc(p.name),
        (p) => OrderingTerm.asc(p.id),
      ]);
  }
}
