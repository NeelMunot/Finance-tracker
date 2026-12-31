import '../common/financial_enums.dart';

const Object _unset = Object();

/// Immutable domain model representing a payment-method label (ADR-008).
///
/// Intentionally carries no balance field. For `CREDIT_CARD` methods,
/// [linkedCreditCardId] remains optional per ADR-015.
class PaymentMethod {
  const PaymentMethod({
    required this.id,
    required this.name,
    required this.kind,
    this.linkedCreditCardId,
    this.active = true,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.syncStatus = SyncStatus.pending,
    this.version = 1,
  });

  final String id;
  final String name;
  final PaymentMethodKind kind;
  final String? linkedCreditCardId;

  /// User-facing archive toggle (distinct from [deletedAt] tombstone per ADR-014).
  final bool active;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final SyncStatus syncStatus;
  final int version;

  bool get isDeleted => deletedAt != null;
  bool get isSelectableForNewTransaction => active && !isDeleted;

  PaymentMethod copyWith({
    String? id,
    String? name,
    PaymentMethodKind? kind,
    Object? linkedCreditCardId = _unset,
    bool? active,
    int? createdAt,
    int? updatedAt,
    Object? deletedAt = _unset,
    SyncStatus? syncStatus,
    int? version,
  }) {
    return PaymentMethod(
      id: id ?? this.id,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      linkedCreditCardId: identical(linkedCreditCardId, _unset)
          ? this.linkedCreditCardId
          : linkedCreditCardId as String?,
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
      (other is PaymentMethod &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          kind == other.kind &&
          linkedCreditCardId == other.linkedCreditCardId &&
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
    kind,
    linkedCreditCardId,
    active,
    createdAt,
    updatedAt,
    deletedAt,
    syncStatus,
    version,
  );

  @override
  String toString() =>
      'PaymentMethod(id: $id, kind: $kind, active: $active, deleted: $isDeleted)';
}
