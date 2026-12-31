import '../common/financial_enums.dart';
import 'category.dart';

/// Persistence contract for income and expense [Category] entities.
///
/// Normal active-list queries exclude both archived (`active = false`) and
/// soft-deleted (`deletedAt != null`) rows. Historical validation callers may
/// retrieve any record via [getByIdIncludeInactiveAndDeleted].
abstract interface class CategoryRepository {
  Future<Category> create(Category category);

  Future<Category> update(
    Category category, {
    required int expectedVersion,
    int? updatedAt,
  });

  Future<void> softDelete(
    String id, {
    required int expectedVersion,
    required int deletedAt,
  });

  /// Returns a non-deleted category (including archived ones), or `null`.
  Future<Category?> getById(String id);

  /// Returns a category by [id] regardless of archive (`active`) or soft-delete (`deletedAt`) state.
  Future<Category?> getByIdIncludeInactiveAndDeleted(String id);

  /// Returns active, non-deleted categories ordered by name and ID.
  Future<List<Category>> getActive({CategoryType? type});

  /// Watches active, non-deleted categories ordered by name and ID.
  Stream<List<Category>> watchActive({CategoryType? type});
}
