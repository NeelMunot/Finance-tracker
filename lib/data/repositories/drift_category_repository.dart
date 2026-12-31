import 'package:drift/drift.dart';

import '../../domain/category/category.dart';
import '../../domain/category/category_repository.dart';
import '../../domain/common/financial_enums.dart';
import '../../domain/transaction/transaction_exceptions.dart';
import '../database/app_database.dart' as db;
import '../mappers/category_mapper.dart';

/// Drift-backed implementation of [CategoryRepository] operating against Schema v1.
class DriftCategoryRepository implements CategoryRepository {
  DriftCategoryRepository(this._database, {int Function()? clock})
    : _clock = clock ?? _defaultClock;

  final db.AppDatabase _database;
  final int Function() _clock;

  static int _defaultClock() => DateTime.now().toUtc().millisecondsSinceEpoch;

  @override
  Future<Category> create(Category category) async {
    if (category.deletedAt != null) {
      throw const InvalidTransactionStateException(
        'Cannot create a pre-deleted category.',
      );
    }

    return _database.transaction(() async {
      await _database
          .into(_database.categories)
          .insert(
            CategoryMapper.toInsertCompanion(category),
            mode: InsertMode.insert,
          );
      final persisted = await (_database.select(
        _database.categories,
      )..where((c) => c.id.equals(category.id))).getSingle();
      return CategoryMapper.toDomain(persisted);
    });
  }

  @override
  Future<Category?> getById(String id) async {
    final row = await (_database.select(
      _database.categories,
    )..where((c) => c.id.equals(id) & c.deletedAt.isNull())).getSingleOrNull();
    return row == null ? null : CategoryMapper.toDomain(row);
  }

  @override
  Future<Category?> getByIdIncludeInactiveAndDeleted(String id) async {
    final row = await (_database.select(
      _database.categories,
    )..where((c) => c.id.equals(id))).getSingleOrNull();
    return row == null ? null : CategoryMapper.toDomain(row);
  }

  @override
  Future<List<Category>> getActive({CategoryType? type}) async {
    final rows = await _activeQuery(type: type).get();
    return rows.map(CategoryMapper.toDomain).toList(growable: false);
  }

  @override
  Stream<List<Category>> watchActive({CategoryType? type}) {
    return _activeQuery(type: type).watch().map(
      (rows) => rows.map(CategoryMapper.toDomain).toList(growable: false),
    );
  }

  @override
  Future<Category> update(
    Category category, {
    required int expectedVersion,
    int? updatedAt,
  }) async {
    if (category.deletedAt != null) {
      throw const InvalidTransactionStateException(
        'Cannot soft-delete via update; use softDelete.',
      );
    }

    return _database.transaction(() async {
      final effectiveUpdatedAt = updatedAt ?? _clock();
      final rowsAffected =
          await (_database.update(_database.categories)..where(
                (c) =>
                    c.id.equals(category.id) &
                    c.version.equals(expectedVersion) &
                    c.deletedAt.isNull(),
              ))
              .write(
                db.CategoriesCompanion.custom(
                  name: Variable.withString(category.name),
                  type: Variable.withString(
                    const db.CategoryTypeConverter().toSql(category.type),
                  ),
                  icon: Variable<String>(category.icon),
                  color: Variable<String>(category.color),
                  active: Variable.withBool(category.active),
                  updatedAt: Variable.withInt(effectiveUpdatedAt),
                  syncStatus: Variable.withString(
                    const db.SyncStatusConverter().toSql(SyncStatus.pending),
                  ),
                  version: _database.categories.version + const Constant(1),
                ),
              );

      if (rowsAffected == 0) {
        final existing = await (_database.select(
          _database.categories,
        )..where((c) => c.id.equals(category.id))).getSingleOrNull();
        if (existing == null || existing.deletedAt != null) {
          throw CategoryNotFoundException(category.id);
        }
        throw StaleMutationException(
          entityType: 'Category',
          entityId: category.id,
          expectedVersion: expectedVersion,
          actualVersion: existing.version,
        );
      }

      final persisted = await (_database.select(
        _database.categories,
      )..where((c) => c.id.equals(category.id))).getSingle();
      return CategoryMapper.toDomain(persisted);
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
          await (_database.update(_database.categories)..where(
                (c) =>
                    c.id.equals(id) &
                    c.version.equals(expectedVersion) &
                    c.deletedAt.isNull(),
              ))
              .write(
                db.CategoriesCompanion.custom(
                  deletedAt: Variable<int>(deletedAt),
                  updatedAt: Variable.withInt(deletedAt),
                  syncStatus: Variable.withString(
                    const db.SyncStatusConverter().toSql(SyncStatus.pending),
                  ),
                  version: _database.categories.version + const Constant(1),
                ),
              );

      if (rowsAffected == 0) {
        final existing = await (_database.select(
          _database.categories,
        )..where((c) => c.id.equals(id))).getSingleOrNull();
        if (existing == null || existing.deletedAt != null) {
          throw CategoryNotFoundException(id);
        }
        throw StaleMutationException(
          entityType: 'Category',
          entityId: id,
          expectedVersion: expectedVersion,
          actualVersion: existing.version,
        );
      }
    });
  }

  SimpleSelectStatement<db.$CategoriesTable, db.Category> _activeQuery({
    CategoryType? type,
  }) {
    return _database.select(_database.categories)
      ..where((c) {
        var predicate = c.active.equals(true) & c.deletedAt.isNull();
        if (type != null) {
          predicate = predicate & c.type.equalsValue(type);
        }
        return predicate;
      })
      ..orderBy([
        (c) => OrderingTerm.asc(c.name),
        (c) => OrderingTerm.asc(c.id),
      ]);
  }
}
