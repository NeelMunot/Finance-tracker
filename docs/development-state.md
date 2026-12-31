# Development State

Last updated: 2026-12-31

## Current phase
Phase 4 — Transactions: Slice 2 (Data Layer & Repository Implementation) implemented and verified. Awaiting review before proceeding to Slice 3 (Application Layer / Use Cases).

## Completed
- Product architecture baseline documented.
- AI-agent context structure defined.
- MCP strategy defined (filesystem, GitHub, Context7).
- Core architectural constraints documented.
- Foundational data decisions locked in: no Account/balance entity (ADR-008), integer
  minor-unit amounts (ADR-009), UUID/epoch-ms IDs & timestamps (ADR-010), SQLCipher
  local encryption (ADR-011), Firebase App Check from Phase 2 (ADR-012).
- Per-user local database isolation and lifecycle documented (ADR-013): one encrypted
  Drift database per authenticated user (`app_user_<hash>.db`), unique secure storage keys,
  lifecycle tied to `UserScope`, fail-closed verification, and OS auto-backup exclusion.
- Uniform persistence and synchronization metadata locked in across all 5 syncable entities
  (ADR-014): `createdAt`, `updatedAt`, `deletedAt`, `syncStatus`, `version`.
- Credit-card privacy and non-credential profile model documented (ADR-015): PAN, CVV,
  PINs prohibited; profile-only metadata; `CreditCard` table created in Phase 3 as
  schema-only infrastructure with domain logic deferred to Phase 5.
- Modern SQLCipher dependency plan resolved: Native bundling via `package:sqlite3` 3.x build
  hooks (`hooks.user_defines.sqlite3.source: sqlcipher`) with Drift (>= 2.32.0, using `^2.35.3`),
  retiring obsolete `sqlcipher_flutter_libs`.
- Android backup exclusion rules (`res/xml/backup_rules.xml` and `res/xml/data_extraction_rules.xml`)
  created and explicitly wired into `AndroidManifest.xml` (`android:fullBackupContent` and
  `android:dataExtractionRules`) to prevent device-bound Keystore disconnects.
- `DatabaseKeyManager` abstract interface and `SecureStorageDatabaseKeyManager` implemented with
  `flutter_secure_storage: ^11.2.0` (`storageNamespace: 'finance_tracker_vault'`), generating 256-bit
  cryptographically secure keys per user, sanitizing user IDs via SHA-256 (`app_user_<hash>.db`),
  strictly validating format, and preventing key leakage in logs or exceptions.
- `EncryptedDatabaseFactory` implemented with fail-closed runtime checks: enforces active SQLCipher
  binary (`PRAGMA cipher_version;`), applies 256-bit keys via `PRAGMA key = "x'<hex>'";`, verifies
  readability via `SELECT count(*) FROM sqlite_master;`, and strictly blocks plaintext SQLite fallback.
- Drift `AppDatabase` foundation instantiated and wired into Riverpod (`appDatabaseProvider`) scoped to
  `requiredUserScopeProvider` with lifecycle disposal on sign-out.
- Initial Schema Version 1 defined and generated for all five entities:
  - `Categories`: root income/expense taxonomy with `CategoryType` (`INCOME`/`EXPENSE`).
  - `CreditCards`: non-credential tracking profile with 4-digit numeric validation (`GLOB '[0-9][0-9][0-9][0-9]'`), statement day & due day range (1–31), and non-negative credit limit.
  - `PaymentMethods`: plain label table with no balance column (ADR-008), with `linkedCreditCardId` foreign key (`ON DELETE SET NULL`).
  - `Transactions`: mutable transaction record with strictly positive amount minor units (`CHECK (amount_minor_units > 0)`), 3-uppercase-ASCII currency code format (`CHECK (currency GLOB '[A-Z][A-Z][A-Z]')`), foreign keys to Category (`RESTRICT`) and PaymentMethod (`RESTRICT`), and default source `MANUAL`.
  - `Attachments`: receipt/document metadata with foreign key to Transaction (`ON DELETE CASCADE` for physical row deletion; soft-deletions handled by domain layer) and nullable `AiProcessingStatus`.
  - `SyncableTable`: uniform persistence mixin across all 5 tables (`createdAt`, `updatedAt`, `deletedAt`, `syncStatus`, `version`).
- Explicit Drift `TypeConverter` implementations for all domain and sync enums storing exact uppercase strings (`INCOME`, `EXPENSE`, `CASH`, `BANK`, `CREDIT_CARD`, `WALLET`, `OTHER`, `TRANSFER`, `MANUAL`, `AI_RECEIPT`, `AI_NATURAL_LANGUAGE`, `CSV_IMPORT`, `NOT_PROCESSED`, `PENDING`, `DONE`, `FAILED`) and lowercase sync status (`pending`, `synced`, `conflict`), failing closed with `ArgumentError` on unknown values.
- Schema v1 snapshot exported and checked into Git (`drift_schemas/drift_schema_v1.json`).
- Comprehensive schema unit test suite implemented (`test/database/schema_v1_test.dart`) covering table structure, uniform metadata, archive indicators, enum serialization/deserialization, default value emission, SQLite-level DDL constraint enforcement (positive amount, currency GLOB, statement/due day, credit limit, 4-digit card number), NOT NULL constraint enforcement, foreign key actions (`SET NULL`, `RESTRICT`, `CASCADE`), SQLCipher encryption at rest, and user database isolation (38/38 unit/widget tests passing).
- Phase 4 Slice 1 implemented (pure-Dart financial domain layer; zero Drift/Flutter imports, Schema Version 1 untouched):
  - Extracted shared financial enums to `lib/domain/common/financial_enums.dart` and re-exported them from `lib/data/database/converters/converters.dart` without altering Drift code generation.
  - Added typed domain exceptions in `lib/domain/transaction/transaction_exceptions.dart`.
  - Built reproducible SIX Group ISO 4217 generator (`tool/generate_iso4217_registry.dart`) consuming List One (`list-one.xml`), List Two (`list-two.doc`), and List Three (`list-three.xml`), emitting verified full 64-char SHA-256 checksums in `lib/domain/transaction/iso4217_manifest.dart` and bundled offline data in `lib/domain/transaction/iso4217_registry_data.dart` (155 active, 88 historical, 64 excluded; all 10 List Two registered funds plus historic funds `CHC`/`ECV` and 27 legacy unsupported-exponent codes excluded fail-closed without defaulting to exponent 2; `BGN` retained historically with withdrawal `2026-01` and exponent 2).
  - Implemented canonical registry-controlled `Currency` & `Iso4217Registry` (`lib/domain/transaction/currency.dart`), checked signed 64-bit `Money` with `BigInt` decimal formatting (`lib/domain/transaction/money.dart`), and timezone-safe `TransactionDate` years 1–9999 with UTC-midnight serialization (`lib/domain/transaction/transaction_date.dart`).
  - Added immutable domain models `Category` (`lib/domain/category/category.dart`), `PaymentMethod` (`lib/domain/payment_method/payment_method.dart`, no balance field), and `Transaction` (`lib/domain/transaction/transaction.dart`, privacy-safe `toString`).
  - Implemented `TransactionValidator` with `TransactionValidationOperation` (`create`, `update`) and `TransactionValidationContext` identity/lifecycle validation (`lib/domain/transaction/transaction_validation.dart`), enforcing strict ADR-008 credit-card-only `TRANSFER` rules, archived/soft-deleted historical reference retention on unchanged updates, and active-vs-historical currency lifecycle.
  - Implemented `TransactionQueryFilter` with typed keyset cursors (`TransactionDateCursor`, `TransactionAmountCursor`), single-currency preconditions for amount sorting/ranges, dual-endpoint payment-method matching, automatic cursor reset in `copyWith`, and pure-domain matching/ordering helpers (`lib/domain/transaction/transaction_query.dart`).
  - Amended ADR-009 in `docs/decisions.md`.
  - Added 47 new domain unit tests under `test/domain/transaction/`; full suite passing (85/85 tests).
- Phase 4 Slice 2 implemented (Data Layer & Repository Implementation; Schema Version 1 untouched, zero Drift/Flutter imports in `lib/domain/`):
  - Added pure-domain repository contracts: `CategoryRepository` (`lib/domain/category/category_repository.dart`), `PaymentMethodRepository` (`lib/domain/payment_method/payment_method_repository.dart`), and `TransactionRepository` (`lib/domain/transaction/transaction_repository.dart`), including `getByIdIncludeInactiveAndDeleted(String id)` for historical validation.
  - Added persistence and optimistic-concurrency exceptions (`TransactionNotFoundException`, `CategoryNotFoundException`, `PaymentMethodNotFoundException`, `StaleMutationException`) to `lib/domain/transaction/transaction_exceptions.dart`.
  - Implemented bidirectional mappers (`CategoryMapper`, `PaymentMethodMapper`, `TransactionMapper`) under `lib/data/mappers/`, preserving enum converters, UTC-midnight `TransactionDate`, UTC audit timestamps, nullable references, and historical currency readability via `Currency.fromStoredCode`.
  - Implemented `DriftCategoryRepository`, `DriftPaymentMethodRepository`, and `DriftTransactionRepository` under `lib/data/repositories/` with optimistic concurrency (`WHERE id = ? AND version = ? AND deleted_at IS NULL`, atomic SQL `version = version + 1`, immutable `id`/`createdAt`, `syncStatus = 'pending'`), atomic `softDeleteWithAttachments` (parent + active `Attachments` tombstoned and version-incremented in one Drift transaction with full rollback on failure), all `TransactionQueryFilter` predicates (including escaped case-insensitive `merchant` search and dual-endpoint `paymentMethodIds`), soft-delete exclusion, and all four keyset cursor sort orders.
  - Exported new contracts from `lib/domain/domain.dart` and mappers/repositories from `lib/data/data.dart`.
  - Added 23 new unit/SQLCipher repository & mapper tests (`test/data/mappers/entity_mappers_test.dart`, `test/data/repositories/drift_category_and_payment_method_repository_test.dart`, `test/data/repositories/drift_transaction_repository_test.dart`) and Android runtime SQLCipher test (`integration_test/transaction_repository_android_test.dart`).
  - Verification passing: `flutter test` 108/108, Android 16 (API 36) `encrypted_database_android_test.dart` 7/7, `transaction_repository_android_test.dart` 1/1.

## In progress
- Phase 4 Slice 2 review checkpoint before starting Slice 3 (Application Layer / Use Cases).

## Next (Phase 4 — Transactions)
1. Centralize transaction mutation use cases (`CreateTransactionUseCase`, `UpdateTransactionUseCase`, `DeleteTransactionUseCase`) and read/query use cases.
2. Wire Riverpod providers scoped to `requiredUserScopeProvider`.
3. Build presentation layer for transaction creation, editing, filtering, and list display.

## Known issues
- Local `android/app/google-services.json` is required and ignored by Git; it must
  be supplied from the existing Firebase project configuration.
- Firebase Console must have Google provider enabled and the generated App Check
  debug token registered after the first local run.
- Android emulator integration tests passed 6/6 tests on Android 16 (API 36) on 2026-10-27.
- `flutter analyze` passed with no issues on 2026-10-27.
- `flutter test` passed with 21 unit/widget tests on 2026-10-27.
- Local `android/app/google-services.json` is required and ignored by Git; it must
  be supplied from the existing Firebase project configuration.
- Firebase Console must have Google provider enabled and the generated App Check
  debug token registered after the first local run.

## Deferred (see `docs/roadmap.md` "Deferred / Not Scheduled")
- Bank-account balance tracking (only if v1 usage shows it's actually needed).
- Recurring transactions.
- Full investment tracking.
- Android App Functions / on-device agent integration (platform still in preview).
- Advanced portfolio analytics.
- Automated UI testing with Playwright.

## Agent notes
Update this file after meaningful implementation work. Prefer concise dated updates.
Before starting a new session's work, re-read this file plus `docs/decisions.md` —
do not rely on prior chat history as the source of truth.
