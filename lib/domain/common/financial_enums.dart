/// Type of category (income or expense).
enum CategoryType { income, expense }

/// Kind of payment method label (ADR-008: plain labels, no account balance).
enum PaymentMethodKind { cash, bank, creditCard, wallet, other }

/// Direction driver for transaction entries.
///
/// In v1, [transfer] is used exclusively for credit-card bill payments (ADR-008).
enum TransactionType { income, expense, transfer }

/// Audit/source indicator for transactions.
enum TransactionSource { manual, aiReceipt, aiNaturalLanguage, csvImport }

/// AI receipt processing status.
enum AiProcessingStatus { notProcessed, pending, done, failed }

/// Synchronization status with Cloud Firestore (ADR-014).
enum SyncStatus { pending, synced, conflict }
