import '../common/financial_enums.dart';

const Object _unset = Object();

/// Immutable domain model representing an income or expense category.
class Category {
  const Category({
    required this.id,
    required this.name,
    required this.type,
    this.icon,
    this.color,
    this.active = true,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.syncStatus = SyncStatus.pending,
    this.version = 1,
  });

  final String id;
  final String name;
  final CategoryType type;
  final String? icon;
  final String? color;

  /// User-facing archive toggle (distinct from [deletedAt] tombstone per ADR-014).
  final bool active;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final SyncStatus syncStatus;
  final int version;

  bool get isDeleted => deletedAt != null;
  bool get isSelectableForNewTransaction => active && !isDeleted;

  Category copyWith({
    String? id,
    String? name,
    CategoryType? type,
    Object? icon = _unset,
    Object? color = _unset,
    bool? active,
    int? createdAt,
    int? updatedAt,
    Object? deletedAt = _unset,
    SyncStatus? syncStatus,
    int? version,
  }) {
    return Category(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      icon: identical(icon, _unset) ? this.icon : icon as String?,
      color: identical(color, _unset) ? this.color : color as String?,
      active: active ?? this.active,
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
      (other is Category &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          type == other.type &&
          icon == other.icon &&
          color == other.color &&
          active == other.active &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt &&
          deletedAt == other.deletedAt &&
          syncStatus == other.syncStatus &&
          version == other.version);

  @override
  int get hashCode => Object.hash(
    id,
    name,
    type,
    icon,
    color,
    active,
    createdAt,
    updatedAt,
    deletedAt,
    syncStatus,
    version,
  );

  @override
  String toString() =>
      'Category(id: $id, type: $type, active: $active, deleted: $isDeleted)';
}
