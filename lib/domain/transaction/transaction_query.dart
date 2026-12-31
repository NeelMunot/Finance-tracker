import '../common/financial_enums.dart';
import 'currency.dart';
import 'transaction.dart';
import 'transaction_date.dart';
import 'transaction_exceptions.dart';

const Object _unset = Object();

/// Supported deterministic sort orders for transaction queries in Phase 4.
enum TransactionSortOption { dateDesc, dateAsc, amountDesc, amountAsc }

/// Base keyset pagination cursor for deterministic transaction listing.
sealed class TransactionCursor {
  TransactionCursor({required this.lastId}) {
    if (lastId.trim().isEmpty) {
      throw const InvalidQueryFilterException(
        'Cursor lastId must not be empty or blank.',
      );
    }
  }

  final String lastId;
}

/// Keyset cursor for `dateDesc` and `dateAsc` sort orders.
final class TransactionDateCursor extends TransactionCursor {
  TransactionDateCursor({required this.transactionDate, required super.lastId});

  final TransactionDate transactionDate;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TransactionDateCursor &&
          runtimeType == other.runtimeType &&
          transactionDate == other.transactionDate &&
          lastId == other.lastId);

  @override
  int get hashCode => Object.hash(transactionDate, lastId);
}

/// Keyset cursor for `amountDesc` and `amountAsc` sort orders (bound to a single [currency]).
final class TransactionAmountCursor extends TransactionCursor {
  TransactionAmountCursor({
    required this.currency,
    required this.amountMinorUnits,
    required super.lastId,
  }) {
    if (amountMinorUnits <= 0) {
      throw const InvalidQueryFilterException(
        'TransactionAmountCursor amountMinorUnits must be strictly positive.',
      );
    }
  }

  final Currency currency;
  final int amountMinorUnits;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TransactionAmountCursor &&
          runtimeType == other.runtimeType &&
          currency == other.currency &&
          amountMinorUnits == other.amountMinorUnits &&
          lastId == other.lastId);

  @override
  int get hashCode => Object.hash(currency, amountMinorUnits, lastId);
}

/// Immutable query filter and keyset pagination specification for transactions.
///
/// Enforces:
/// - Single-currency precondition for amount sorting and amount-range filtering.
/// - Dual-endpoint semantics for [paymentMethodIds] (`paymentMethodId` OR `counterPaymentMethodId`).
/// - Cursor/sort compatibility and amount-cursor currency consistency.
/// - Automatic cursor reset via [copyWith] whenever filter criteria or [sortOption] change.
class TransactionQueryFilter {
  TransactionQueryFilter({
    this.startDate,
    this.endDate,
    Iterable<TransactionType>? types,
    Iterable<String>? categoryIds,
    Iterable<String>? paymentMethodIds,
    this.currency,
    String? merchantQuery,
    this.minAmountMinorUnits,
    this.maxAmountMinorUnits,
    Iterable<TransactionSource>? sources,
    this.isCreditCardBillPayment,
    this.cursor,
    this.limit = 50,
    this.sortOption = TransactionSortOption.dateDesc,
  }) : types = types == null ? null : Set.unmodifiable(types),
       categoryIds = categoryIds == null ? null : Set.unmodifiable(categoryIds),
       paymentMethodIds = paymentMethodIds == null
           ? null
           : Set.unmodifiable(paymentMethodIds),
       merchantQuery = Transaction.normalizeOptionalText(merchantQuery),
       sources = sources == null ? null : Set.unmodifiable(sources) {
    _validate();
  }

  final TransactionDate? startDate;
  final TransactionDate? endDate;
  final Set<TransactionType>? types;
  final Set<String>? categoryIds;

  /// Matches either `paymentMethodId` OR `counterPaymentMethodId` (dual-endpoint).
  final Set<String>? paymentMethodIds;

  final Currency? currency;
  final String? merchantQuery;
  final int? minAmountMinorUnits;
  final int? maxAmountMinorUnits;
  final Set<TransactionSource>? sources;
  final bool? isCreditCardBillPayment;
  final TransactionCursor? cursor;
  final int limit;
  final TransactionSortOption sortOption;

  /// Inclusive UTC-midnight lower bound for half-open range queries.
  int? get startDateInclusiveUtcMs => startDate?.toUtcMidnightMs();

  /// Exclusive UTC-midnight upper bound (`dayAfterEndDate`) for half-open range queries.
  int? get endDateExclusiveUtcMs => endDate?.nextDayUtcMidnightMs;

  void _validate() {
    final isAmountSort =
        sortOption == TransactionSortOption.amountAsc ||
        sortOption == TransactionSortOption.amountDesc;
    final hasAmountRange =
        minAmountMinorUnits != null || maxAmountMinorUnits != null;

    if ((isAmountSort || hasAmountRange) && currency == null) {
      throw const InvalidQueryFilterException(
        'Filtering by amount range or sorting by amount requires specifying a single currency.',
      );
    }

    if (minAmountMinorUnits != null && minAmountMinorUnits! < 0) {
      throw const InvalidQueryFilterException(
        'minAmountMinorUnits must not be negative.',
      );
    }
    if (maxAmountMinorUnits != null && maxAmountMinorUnits! <= 0) {
      throw const InvalidQueryFilterException(
        'maxAmountMinorUnits must be strictly positive.',
      );
    }
    if (minAmountMinorUnits != null &&
        maxAmountMinorUnits != null &&
        minAmountMinorUnits! > maxAmountMinorUnits!) {
      throw const InvalidQueryFilterException(
        'minAmountMinorUnits cannot be greater than maxAmountMinorUnits.',
      );
    }

    if (startDate != null && endDate != null && startDate! > endDate!) {
      throw const InvalidQueryFilterException(
        'startDate cannot be after endDate.',
      );
    }

    if (limit <= 0) {
      throw const InvalidQueryFilterException('limit must be greater than 0.');
    }

    if (types != null && types!.isEmpty) {
      throw const InvalidQueryFilterException(
        'types filter must not be empty when supplied.',
      );
    }
    if (sources != null && sources!.isEmpty) {
      throw const InvalidQueryFilterException(
        'sources filter must not be empty when supplied.',
      );
    }
    if (categoryIds != null) {
      if (categoryIds!.isEmpty || categoryIds!.any((id) => id.trim().isEmpty)) {
        throw const InvalidQueryFilterException(
          'categoryIds must be non-empty and contain no blank IDs.',
        );
      }
    }
    if (paymentMethodIds != null) {
      if (paymentMethodIds!.isEmpty ||
          paymentMethodIds!.any((id) => id.trim().isEmpty)) {
        throw const InvalidQueryFilterException(
          'paymentMethodIds must be non-empty and contain no blank IDs.',
        );
      }
    }

    final currentCursor = cursor;
    if (currentCursor != null) {
      if (isAmountSort) {
        if (currentCursor is! TransactionAmountCursor) {
          throw const InvalidQueryFilterException(
            'Amount sort orders require a TransactionAmountCursor.',
          );
        }
        if (currentCursor.currency != currency) {
          throw InvalidQueryFilterException(
            'TransactionAmountCursor currency (${currentCursor.currency.code}) '
            'does not match filter currency (${currency?.code}).',
          );
        }
      } else {
        if (currentCursor is! TransactionDateCursor) {
          throw const InvalidQueryFilterException(
            'Date sort orders require a TransactionDateCursor.',
          );
        }
      }
    }
  }

  /// Clears pagination cursor to restart from page 1.
  TransactionQueryFilter resetToFirstPage() => withCursor(null);

  /// Returns an equivalent filter attached to [nextCursor].
  TransactionQueryFilter withCursor(TransactionCursor? nextCursor) {
    return TransactionQueryFilter(
      startDate: startDate,
      endDate: endDate,
      types: types,
      categoryIds: categoryIds,
      paymentMethodIds: paymentMethodIds,
      currency: currency,
      merchantQuery: merchantQuery,
      minAmountMinorUnits: minAmountMinorUnits,
      maxAmountMinorUnits: maxAmountMinorUnits,
      sources: sources,
      isCreditCardBillPayment: isCreditCardBillPayment,
      cursor: nextCursor,
      limit: limit,
      sortOption: sortOption,
    );
  }

  /// Returns an updated filter.
  ///
  /// Automatically resets [cursor] to `null` whenever any filter criterion or
  /// [sortOption] changes, unless a new [cursor] is explicitly supplied.
  TransactionQueryFilter copyWith({
    Object? startDate = _unset,
    Object? endDate = _unset,
    Object? types = _unset,
    Object? categoryIds = _unset,
    Object? paymentMethodIds = _unset,
    Object? currency = _unset,
    Object? merchantQuery = _unset,
    Object? minAmountMinorUnits = _unset,
    Object? maxAmountMinorUnits = _unset,
    Object? sources = _unset,
    Object? isCreditCardBillPayment = _unset,
    Object? cursor = _unset,
    int? limit,
    TransactionSortOption? sortOption,
  }) {
    final nextStartDate = identical(startDate, _unset)
        ? this.startDate
        : startDate as TransactionDate?;
    final nextEndDate = identical(endDate, _unset)
        ? this.endDate
        : endDate as TransactionDate?;
    final nextTypes = identical(types, _unset)
        ? this.types
        : types as Iterable<TransactionType>?;
    final nextCategoryIds = identical(categoryIds, _unset)
        ? this.categoryIds
        : categoryIds as Iterable<String>?;
    final nextPaymentMethodIds = identical(paymentMethodIds, _unset)
        ? this.paymentMethodIds
        : paymentMethodIds as Iterable<String>?;
    final nextCurrency = identical(currency, _unset)
        ? this.currency
        : currency as Currency?;
    final nextMerchantQuery = identical(merchantQuery, _unset)
        ? this.merchantQuery
        : merchantQuery as String?;
    final nextMinAmount = identical(minAmountMinorUnits, _unset)
        ? this.minAmountMinorUnits
        : minAmountMinorUnits as int?;
    final nextMaxAmount = identical(maxAmountMinorUnits, _unset)
        ? this.maxAmountMinorUnits
        : maxAmountMinorUnits as int?;
    final nextSources = identical(sources, _unset)
        ? this.sources
        : sources as Iterable<TransactionSource>?;
    final nextIsCcBill = identical(isCreditCardBillPayment, _unset)
        ? this.isCreditCardBillPayment
        : isCreditCardBillPayment as bool?;
    final nextSortOption = sortOption ?? this.sortOption;

    final queryShapeChanged =
        !identical(startDate, _unset) ||
        !identical(endDate, _unset) ||
        !identical(types, _unset) ||
        !identical(categoryIds, _unset) ||
        !identical(paymentMethodIds, _unset) ||
        !identical(currency, _unset) ||
        !identical(merchantQuery, _unset) ||
        !identical(minAmountMinorUnits, _unset) ||
        !identical(maxAmountMinorUnits, _unset) ||
        !identical(sources, _unset) ||
        !identical(isCreditCardBillPayment, _unset) ||
        (sortOption != null && sortOption != this.sortOption);

    final nextCursor = identical(cursor, _unset)
        ? (queryShapeChanged ? null : this.cursor)
        : cursor as TransactionCursor?;

    return TransactionQueryFilter(
      startDate: nextStartDate,
      endDate: nextEndDate,
      types: nextTypes,
      categoryIds: nextCategoryIds,
      paymentMethodIds: nextPaymentMethodIds,
      currency: nextCurrency,
      merchantQuery: nextMerchantQuery,
      minAmountMinorUnits: nextMinAmount,
      maxAmountMinorUnits: nextMaxAmount,
      sources: nextSources,
      isCreditCardBillPayment: nextIsCcBill,
      cursor: nextCursor,
      limit: limit ?? this.limit,
      sortOption: nextSortOption,
    );
  }

  /// Pure-domain predicate matching active (non-deleted) transactions against this filter.
  bool matches(Transaction tx) {
    if (tx.deletedAt != null) return false;

    final txDateMs = tx.transactionDate.toUtcMidnightMs();
    final minMs = startDateInclusiveUtcMs;
    if (minMs != null && txDateMs < minMs) return false;
    final maxExclusiveMs = endDateExclusiveUtcMs;
    if (maxExclusiveMs != null && txDateMs >= maxExclusiveMs) return false;

    if (types != null && !types!.contains(tx.type)) return false;

    if (categoryIds != null &&
        (tx.categoryId == null || !categoryIds!.contains(tx.categoryId))) {
      return false;
    }

    // Dual-endpoint matching: primary OR counter payment method.
    if (paymentMethodIds != null) {
      final matchesPrimary = paymentMethodIds!.contains(tx.paymentMethodId);
      final matchesCounter =
          tx.counterPaymentMethodId != null &&
          paymentMethodIds!.contains(tx.counterPaymentMethodId);
      if (!matchesPrimary && !matchesCounter) return false;
    }

    if (currency != null && tx.currency != currency) return false;

    if (minAmountMinorUnits != null &&
        tx.amountMinorUnits < minAmountMinorUnits!) {
      return false;
    }
    if (maxAmountMinorUnits != null &&
        tx.amountMinorUnits > maxAmountMinorUnits!) {
      return false;
    }

    if (merchantQuery != null) {
      final merchant = tx.merchant;
      if (merchant == null ||
          !merchant.toLowerCase().contains(merchantQuery!.toLowerCase())) {
        return false;
      }
    }

    if (sources != null && !sources!.contains(tx.source)) return false;

    if (isCreditCardBillPayment != null &&
        tx.isCreditCardBillPayment != isCreditCardBillPayment) {
      return false;
    }

    return true;
  }

  /// Deterministic ordering comparator using `(sortKey, id)` tie-breaker.
  int compareTransactions(Transaction a, Transaction b) {
    switch (sortOption) {
      case TransactionSortOption.dateDesc:
        final cmp = b.transactionDate.compareTo(a.transactionDate);
        return cmp != 0 ? cmp : b.id.compareTo(a.id);
      case TransactionSortOption.dateAsc:
        final cmp = a.transactionDate.compareTo(b.transactionDate);
        return cmp != 0 ? cmp : a.id.compareTo(b.id);
      case TransactionSortOption.amountDesc:
        final cmp = b.amount.compareTo(a.amount);
        return cmp != 0 ? cmp : b.id.compareTo(a.id);
      case TransactionSortOption.amountAsc:
        final cmp = a.amount.compareTo(b.amount);
        return cmp != 0 ? cmp : a.id.compareTo(b.id);
    }
  }

  /// Keyset cursor predicate returning `true` when [tx] lies strictly after [cursor].
  bool isStrictlyAfterCursor(Transaction tx) {
    final currentCursor = cursor;
    if (currentCursor == null) return true;

    switch (sortOption) {
      case TransactionSortOption.dateDesc:
        final c = currentCursor as TransactionDateCursor;
        final dateCmp = tx.transactionDate.compareTo(c.transactionDate);
        return dateCmp < 0 || (dateCmp == 0 && tx.id.compareTo(c.lastId) < 0);
      case TransactionSortOption.dateAsc:
        final c = currentCursor as TransactionDateCursor;
        final dateCmp = tx.transactionDate.compareTo(c.transactionDate);
        return dateCmp > 0 || (dateCmp == 0 && tx.id.compareTo(c.lastId) > 0);
      case TransactionSortOption.amountDesc:
        final c = currentCursor as TransactionAmountCursor;
        final amountCmp = tx.amountMinorUnits.compareTo(c.amountMinorUnits);
        return amountCmp < 0 ||
            (amountCmp == 0 && tx.id.compareTo(c.lastId) < 0);
      case TransactionSortOption.amountAsc:
        final c = currentCursor as TransactionAmountCursor;
        final amountCmp = tx.amountMinorUnits.compareTo(c.amountMinorUnits);
        return amountCmp > 0 ||
            (amountCmp == 0 && tx.id.compareTo(c.lastId) > 0);
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TransactionQueryFilter &&
          runtimeType == other.runtimeType &&
          startDate == other.startDate &&
          endDate == other.endDate &&
          _setEquals(types, other.types) &&
          _setEquals(categoryIds, other.categoryIds) &&
          _setEquals(paymentMethodIds, other.paymentMethodIds) &&
          currency == other.currency &&
          merchantQuery == other.merchantQuery &&
          minAmountMinorUnits == other.minAmountMinorUnits &&
          maxAmountMinorUnits == other.maxAmountMinorUnits &&
          _setEquals(sources, other.sources) &&
          isCreditCardBillPayment == other.isCreditCardBillPayment &&
          cursor == other.cursor &&
          limit == other.limit &&
          sortOption == other.sortOption);

  @override
  int get hashCode => Object.hash(
    startDate,
    endDate,
    types == null ? null : Object.hashAllUnordered(types!),
    categoryIds == null ? null : Object.hashAllUnordered(categoryIds!),
    paymentMethodIds == null
        ? null
        : Object.hashAllUnordered(paymentMethodIds!),
    currency,
    merchantQuery,
    minAmountMinorUnits,
    maxAmountMinorUnits,
    sources == null ? null : Object.hashAllUnordered(sources!),
    isCreditCardBillPayment,
    cursor,
    limit,
    sortOption,
  );

  static bool _setEquals<T>(Set<T>? a, Set<T>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    return a.containsAll(b);
  }
}
