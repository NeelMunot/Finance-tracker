import 'package:drift/drift.dart';

import '../../domain/category/category.dart';
import '../../domain/common/financial_enums.dart';
import '../database/app_database.dart' as db;

/// Bidirectional mapper between Drift [db.Category] records and domain [Category] entities.
abstract final class CategoryMapper {
  static Category toDomain(db.Category row) {
    return Category(
      id: row.id,
      name: row.name,
      type: row.type,
      icon: row.icon,
      color: row.color,
      active: row.active,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
      syncStatus: row.syncStatus,
      version: row.version,
    );
  }

  /// Lossless 1-to-1 conversion to the Drift data class.
  static db.Category toDriftData(Category entity) {
    return db.Category(
      id: entity.id,
      name: entity.name,
      type: entity.type,
      icon: entity.icon,
      color: entity.color,
      active: entity.active,
      createdAt: entity.createdAt,
      updatedAt: entity.updatedAt,
      deletedAt: entity.deletedAt,
      syncStatus: entity.syncStatus,
      version: entity.version,
    );
  }

  /// Builds an insert companion enforcing initial local sync metadata (`pending`, version `1`).
  static db.CategoriesCompanion toInsertCompanion(Category entity) {
    return db.CategoriesCompanion.insert(
      id: entity.id,
      name: entity.name,
      type: entity.type,
      icon: Value(entity.icon),
      color: Value(entity.color),
      active: Value(entity.active),
      createdAt: entity.createdAt,
      updatedAt: entity.updatedAt,
      deletedAt: const Value(null),
      syncStatus: const Value(SyncStatus.pending),
      version: const Value(1),
    );
  }
}
