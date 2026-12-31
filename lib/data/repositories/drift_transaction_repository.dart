import 'package:drift/drift.dart';

import '../../domain/common/financial_enums.dart';
import '../../domain/transaction/transaction.dart';
import '../../domain/transaction/transaction_exceptions.dart';
import '../../domain/transaction/transaction_query.dart';
import '../../domain/transaction/transaction_repository.dart';
import '../database/app_database.dart' as db;
import '../mappers/transaction_mapper.dart';

/// Drift-backed implementation of [TransactionRepository] operating against Schema v1.
class DriftTransactionRepository implements TransactionRepository {
  DriftTransactionRepository(this._database, {int Function()? clock})
    : _clock = clock ?? _defaultClock;

  final db.AppDatabase _database;
  final int Function() _clock;

  static int _defaultClock() => DateTime.now().toUtc().millisecondsSinceEpoch;

  @override
  Future<Transaction> create(Transaction transaction) async {
    if (transaction.deletedAt != null) {
      throw const InvalidTransactionStateException(
        'Cannot create a pre-deleted transaction.',
      );
    }

    return _database.transaction(() async {
      await _database
          .into(_database.transactions)
          .insert(
            TransactionMapper.toInsertCompanion(transaction),
            mode: InsertMode.insert,
          );
      final persisted = await (_database.select(
        _database.transactions,
      )..where((t) => t.id.equals(transaction.id))).getSingle();
      return TransactionMapper.toDomain(persisted);
    });
  }

  @override
  Future<Transaction?> getById(String id, {bool includeDeleted = false}) async {
    final query = _database.select(_database.transactions)
      ..where(
        (t) => includeDeleted
            ? t.id.equals(id)
            : (t.id.equals(id) & t.deletedAt.isNull()),
      );
    final row = await query.getSingleOrNull();
    return row == null ? null : TransactionMapper.toDomain(row);
  }

  @override
  Future<Transaction> update(
    Transaction transaction, {
    required int expectedVersion,
    int? updatedAt,
  }) async {
    if (transaction.deletedAt != null) {
      throw const InvalidTransactionStateException(
        'Cannot soft-delete via update; use softDeleteWithAttachments.',
      );
    }

    return _database.transaction(() async {
      final effectiveUpdatedAt = updatedAt ?? _clock();

      // Omit `id` and `createdAt` so SQLite preserves both immutable columns.
      final rowsAffected =
          await (_database.update(_database.transactions)..where(
                (t) =>
                    t.id.equals(transaction.id) &
                    t.version.equals(expectedVersion) &
                    t.deletedAt.isNull(),
              ))
              .write(
                db.TransactionsCompanion.custom(
                  type: Variable.withString(
                    const db.TransactionTypeConverter().toSql(transaction.type),
                  ),
                  amountMinorUnits: Variable.withInt(
                    transaction.amount.amountMinorUnits,
                  ),
                  currency: Variable.withString(
                    transaction.amount.currency.code,
                  ),
                  transactionDate: Variable.withInt(
                    transaction.transactionDate.toUtcMidnightMs(),
                  ),
                  categoryId: Variable<String>(transaction.categoryId),
                  paymentMethodId: Variable.withString(
                    transaction.paymentMethodId,
                  ),
                  counterPaymentMethodId: Variable<String>(
                    transaction.counterPaymentMethodId,
                  ),
                  merchant: Variable<String>(transaction.merchant),
                  description: Variable<String>(transaction.description),
                  notes: Variable<String>(transaction.notes),
                  isCreditCardBillPayment: Variable.withBool(
                    transaction.isCreditCardBillPayment,
                  ),
                  source: Variable.withString(
                    const db.TransactionSourceConverter().toSql(
                      transaction.source,
                    ),
                  ),
                  updatedAt: Variable.withInt(effectiveUpdatedAt),
                  syncStatus: Variable.withString(
                    const db.SyncStatusConverter().toSql(SyncStatus.pending),
                  ),
                  version: _database.transactions.version + const Constant(1),
                ),
              );

      if (rowsAffected == 0) {
        final existing = await (_database.select(
          _database.transactions,
        )..where((t) => t.id.equals(transaction.id))).getSingleOrNull();
        if (existing == null || existing.deletedAt != null) {
          throw TransactionNotFoundException(transaction.id);
        }
        throw StaleMutationException(
          entityType: 'Transaction',
          entityId: transaction.id,
          expectedVersion: expectedVersion,
          actualVersion: existing.version,
        );
      }

      final persisted = await (_database.select(
        _database.transactions,
      )..where((t) => t.id.equals(transaction.id))).getSingle();
      return TransactionMapper.toDomain(persisted);
    });
  }

  @override
  Future<void> softDeleteWithAttachments(
    String id, {
    required int expectedVersion,
    required int deletedAt,
  }) async {
    await _database.transaction(() async {
      // 1. Atomically tombstone parent transaction with optimistic version check.
      final parentRowsAffected =
          await (_database.update(_database.transactions)..where(
                (t) =>
                    t.id.equals(id) &
                    t.version.equals(expectedVersion) &
                    t.deletedAt.isNull(),
              ))
              .write(
                db.TransactionsCompanion.custom(
                  deletedAt: Variable<int>(deletedAt),
                  updatedAt: Variable.withInt(deletedAt),
                  syncStatus: Variable.withString(
                    const db.SyncStatusConverter().toSql(SyncStatus.pending),
                  ),
                  version: _database.transactions.version + const Constant(1),
                ),
              );

      if (parentRowsAffected == 0) {
        final existing = await (_database.select(
          _database.transactions,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        if (existing == null || existing.deletedAt != null) {
          throw TransactionNotFoundException(id);
        }
        throw StaleMutationException(
          entityType: 'Transaction',
          entityId: id,
          expectedVersion: expectedVersion,
          actualVersion: existing.version,
        );
      }

      // 2. Atomically tombstone all active child attachments in Schema v1 `Attachments`.
      await (_database.update(
        _database.attachments,
      )..where((a) => a.transactionId.equals(id) & a.deletedAt.isNull())).write(
        db.AttachmentsCompanion.custom(
          deletedAt: Variable<int>(deletedAt),
          updatedAt: Variable.withInt(deletedAt),
          syncStatus: Variable.withString(
            const db.SyncStatusConverter().toSql(SyncStatus.pending),
          ),
          version: _database.attachments.version + const Constant(1),
        ),
      );
    });
  }

  @override
  Future<List<Transaction>> query(
    TransactionQueryFilter filter, {
    TransactionCursor? cursor,
  }) async {
    final effectiveFilter = cursor != null ? filter.withCursor(cursor) : filter;
    final rows = await _buildQuerySelect(effectiveFilter).get();
    return rows.map(TransactionMapper.toDomain).toList(growable: false);
  }

  @override
  Stream<List<Transaction>> watchQuery(
    TransactionQueryFilter filter, {
    TransactionCursor? cursor,
  }) {
    final effectiveFilter = cursor != null ? filter.withCursor(cursor) : filter;
    return _buildQuerySelect(effectiveFilter).watch().map(
      (rows) => rows.map(TransactionMapper.toDomain).toList(growable: false),
    );
  }

  SimpleSelectStatement<db.$TransactionsTable, db.Transaction>
  _buildQuerySelect(TransactionQueryFilter filter) {
    final t = _database.transactions;
    Expression<bool> predicate = t.deletedAt.isNull();

    final startMs = filter.startDateInclusiveUtcMs;
    if (startMs != null) {
      predicate = predicate & t.transactionDate.isBiggerOrEqualValue(startMs);
    }

    final endExclusiveMs = filter.endDateExclusiveUtcMs;
    if (endExclusiveMs != null) {
      predicate =
          predicate & t.transactionDate.isSmallerThanValue(endExclusiveMs);
    }

    final types = filter.types;
    if (types != null) {
      predicate = predicate & t.type.isInValues(types);
    }

    final categoryIds = filter.categoryIds;
    if (categoryIds != null) {
      predicate = predicate & t.categoryId.isIn(categoryIds);
    }

    // Dual-endpoint matching: primary OR counter payment method.
    final paymentMethodIds = filter.paymentMethodIds;
    if (paymentMethodIds != null) {
      predicate =
          predicate &
          (t.paymentMethodId.isIn(paymentMethodIds) |
              t.counterPaymentMethodId.isIn(paymentMethodIds));
    }

    final currency = filter.currency;
    if (currency != null) {
      predicate = predicate & t.currency.equals(currency.code);
    }

    final minAmount = filter.minAmountMinorUnits;
    if (minAmount != null) {
      predicate =
          predicate & t.amountMinorUnits.isBiggerOrEqualValue(minAmount);
    }

    final maxAmount = filter.maxAmountMinorUnits;
    if (maxAmount != null) {
      predicate =
          predicate & t.amountMinorUnits.isSmallerOrEqualValue(maxAmount);
    }

    final merchantQuery = filter.merchantQuery;
    if (merchantQuery != null) {
      final escaped = _escapeLikePattern(merchantQuery.toLowerCase());
      predicate =
          predicate & t.merchant.lower().like('%$escaped%', escapeChar: r'\');
    }

    final sources = filter.sources;
    if (sources != null) {
      predicate = predicate & t.source.isInValues(sources);
    }

    final isCcBill = filter.isCreditCardBillPayment;
    if (isCcBill != null) {
      predicate = predicate & t.isCreditCardBillPayment.equals(isCcBill);
    }

    final currentCursor = filter.cursor;
    if (currentCursor != null) {
      predicate =
          predicate & _cursorPredicate(t, filter.sortOption, currentCursor);
    }

    return (_database.select(t)
      ..where((_) => predicate)
      ..orderBy(_orderTerms(t, filter.sortOption))
      ..limit(filter.limit));
  }

  Expression<bool> _cursorPredicate(
    db.$TransactionsTable t,
    TransactionSortOption sortOption,
    TransactionCursor cursor,
  ) {
    return switch (sortOption) {
      TransactionSortOption.dateDesc => () {
        final c = cursor as TransactionDateCursor;
        final d = c.transactionDate.toUtcMidnightMs();
        return t.transactionDate.isSmallerThanValue(d) |
            (t.transactionDate.equals(d) & t.id.isSmallerThanValue(c.lastId));
      }(),
      TransactionSortOption.dateAsc => () {
        final c = cursor as TransactionDateCursor;
        final d = c.transactionDate.toUtcMidnightMs();
        return t.transactionDate.isBiggerThanValue(d) |
            (t.transactionDate.equals(d) & t.id.isBiggerThanValue(c.lastId));
      }(),
      TransactionSortOption.amountDesc => () {
        final c = cursor as TransactionAmountCursor;
        return t.amountMinorUnits.isSmallerThanValue(c.amountMinorUnits) |
            (t.amountMinorUnits.equals(c.amountMinorUnits) &
                t.id.isSmallerThanValue(c.lastId));
      }(),
      TransactionSortOption.amountAsc => () {
        final c = cursor as TransactionAmountCursor;
        return t.amountMinorUnits.isBiggerThanValue(c.amountMinorUnits) |
            (t.amountMinorUnits.equals(c.amountMinorUnits) &
                t.id.isBiggerThanValue(c.lastId));
      }(),
    };
  }

  List<OrderingTerm Function(db.$TransactionsTable)> _orderTerms(
    db.$TransactionsTable t,
    TransactionSortOption sortOption,
  ) {
    return switch (sortOption) {
      TransactionSortOption.dateDesc => [
        (tbl) => OrderingTerm.desc(tbl.transactionDate),
        (tbl) => OrderingTerm.desc(tbl.id),
      ],
      TransactionSortOption.dateAsc => [
        (tbl) => OrderingTerm.asc(tbl.transactionDate),
        (tbl) => OrderingTerm.asc(tbl.id),
      ],
      TransactionSortOption.amountDesc => [
        (tbl) => OrderingTerm.desc(tbl.amountMinorUnits),
        (tbl) => OrderingTerm.desc(tbl.id),
      ],
      TransactionSortOption.amountAsc => [
        (tbl) => OrderingTerm.asc(tbl.amountMinorUnits),
        (tbl) => OrderingTerm.asc(tbl.id),
      ],
    };
  }

  static String _escapeLikePattern(String input) {
    return input
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
  }
}
