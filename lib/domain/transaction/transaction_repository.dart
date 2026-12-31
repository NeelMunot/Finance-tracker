import 'transaction.dart';
import 'transaction_query.dart';

/// Persistence contract for [Transaction] entities (ADR-003, ADR-014).
///
/// Implementations must:
/// - Enforce optimistic concurrency using `expectedVersion` and increment `version`
///   atomically in SQL.
/// - Preserve `id` and `createdAt` across updates while resetting `syncStatus` to `pending`.
/// - Atomically tombstone the transaction and its active child attachments during
///   [softDeleteWithAttachments].
/// - Exclude soft-deleted rows from normal queries.
abstract interface class TransactionRepository {
  Future<Transaction> create(Transaction transaction);

  Future<Transaction?> getById(String id, {bool includeDeleted = false});

  Future<Transaction> update(
    Transaction transaction, {
    required int expectedVersion,
    int? updatedAt,
  });

  Future<void> softDeleteWithAttachments(
    String id, {
    required int expectedVersion,
    required int deletedAt,
  });

  Future<List<Transaction>> query(
    TransactionQueryFilter filter, {
    TransactionCursor? cursor,
  });

  Stream<List<Transaction>> watchQuery(
    TransactionQueryFilter filter, {
    TransactionCursor? cursor,
  });
}
