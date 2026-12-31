import '../common/financial_enums.dart';
import 'payment_method.dart';

/// Persistence contract for [PaymentMethod] label entities (ADR-008).
///
/// Normal active-list queries exclude both archived (`active = false`) and
/// soft-deleted (`deletedAt != null`) rows. Historical validation callers may
/// retrieve any record via [getByIdIncludeInactiveAndDeleted].
abstract interface class PaymentMethodRepository {
  Future<PaymentMethod> create(PaymentMethod paymentMethod);

  Future<PaymentMethod> update(
    PaymentMethod paymentMethod, {
    required int expectedVersion,
    int? updatedAt,
  });

  Future<void> softDelete(
    String id, {
    required int expectedVersion,
    required int deletedAt,
  });

  /// Returns a non-deleted payment method (including archived ones), or `null`.
  Future<PaymentMethod?> getById(String id);

  /// Returns a payment method by [id] regardless of archive (`active`) or soft-delete (`deletedAt`) state.
  Future<PaymentMethod?> getByIdIncludeInactiveAndDeleted(String id);

  /// Returns active, non-deleted payment methods ordered by name and ID.
  Future<List<PaymentMethod>> getActive({PaymentMethodKind? kind});

  /// Watches active, non-deleted payment methods ordered by name and ID.
  Stream<List<PaymentMethod>> watchActive({PaymentMethodKind? kind});
}
