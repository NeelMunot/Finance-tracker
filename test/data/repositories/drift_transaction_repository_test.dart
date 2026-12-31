import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:finance_tracker/data/database/app_database.dart' as db;
import 'package:finance_tracker/data/repositories/drift_category_repository.dart';
import 'package:finance_tracker/data/repositories/drift_payment_method_repository.dart';
import 'package:finance_tracker/data/repositories/drift_transaction_repository.dart';
import 'package:finance_tracker/domain/domain.dart';
import 'package:finance_tracker/infrastructure/database/encrypted_database_factory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../../fakes/fake_database_key_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  const baseTime = 1798718400000;
  final usd = Currency.fromActiveCode('USD');
  final eur = Currency.fromActiveCode('EUR');
  final jpy = Currency.fromActiveCode('JPY');
  final kwd = Currency.fromActiveCode('KWD');
  final historicBgn = Currency.fromStoredCode('BGN');

  late Directory tempDir;
  late FakeDatabaseKeyManager keyManager;
  late db.AppDatabase database;
  late String dbPath;
  late DriftCategoryRepository categoryRepo;
  late DriftPaymentMethodRepository pmRepo;
  late DriftTransactionRepository txRepo;

  Future<void> seedReferences(
    DriftCategoryRepository catRepo,
    DriftPaymentMethodRepository methodRepo,
  ) async {
    await catRepo.create(
      const Category(
        id: 'cat-salary',
        name: 'Salary',
        type: CategoryType.income,
        createdAt: baseTime,
        updatedAt: baseTime,
      ),
    );
    await catRepo.create(
      const Category(
        id: 'cat-food',
        name: 'Food',
        type: CategoryType.expense,
        createdAt: baseTime,
        updatedAt: baseTime,
      ),
    );
    await catRepo.create(
      const Category(
        id: 'cat-travel',
        name: 'Travel',
        type: CategoryType.expense,
        createdAt: baseTime,
        updatedAt: baseTime,
      ),
    );
    await methodRepo.create(
      const PaymentMethod(
        id: 'pm-bank',
        name: 'Main Bank',
        kind: PaymentMethodKind.bank,
        createdAt: baseTime,
        updatedAt: baseTime,
      ),
    );
    await methodRepo.create(
      const PaymentMethod(
        id: 'pm-cash',
        name: 'Cash',
        kind: PaymentMethodKind.cash,
        createdAt: baseTime,
        updatedAt: baseTime,
      ),
    );
    await methodRepo.create(
      const PaymentMethod(
        id: 'pm-card',
        name: 'Rewards Card',
        kind: PaymentMethodKind.creditCard,
        createdAt: baseTime,
        updatedAt: baseTime,
      ),
    );
  }

  Future<void> insertAttachment({
    required db.AppDatabase targetDb,
    required String id,
    required String transactionId,
    int? deletedAt,
    SyncStatus syncStatus = SyncStatus.synced,
    int version = 1,
  }) async {
    await targetDb
        .into(targetDb.attachments)
        .insert(
          db.AttachmentsCompanion.insert(
            id: id,
            transactionId: transactionId,
            storagePath: 'users/u/receipts/$id.jpg',
            fileName: '$id.jpg',
            mimeType: 'image/jpeg',
            sizeBytes: 2048,
            createdAt: baseTime,
            updatedAt: baseTime,
            deletedAt: Value(deletedAt),
            syncStatus: Value(syncStatus),
            version: Value(version),
          ),
        );
  }

  Transaction makeTx({
    required String id,
    TransactionType type = TransactionType.expense,
    Currency? currency,
    int amountMinorUnits = 1000,
    TransactionDate? date,
    String? categoryId = 'cat-food',
    String paymentMethodId = 'pm-bank',
    String? counterPaymentMethodId,
    String? merchant = 'Coffee Shop',
    String? description,
    String? notes,
    bool isCreditCardBillPayment = false,
    TransactionSource source = TransactionSource.manual,
    int createdAt = baseTime,
    int updatedAt = baseTime,
  }) {
    return Transaction(
      id: id,
      type: type,
      amount: Money(
        currency: currency ?? usd,
        amountMinorUnits: amountMinorUnits,
      ),
      transactionDate: date ?? TransactionDate(2026, 12, 15),
      categoryId: categoryId,
      paymentMethodId: paymentMethodId,
      counterPaymentMethodId: counterPaymentMethodId,
      merchant: merchant,
      description: description,
      notes: notes,
      isCreditCardBillPayment: isCreditCardBillPayment,
      source: source,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'finance_tracker_tx_repo_test_',
    );
    keyManager = FakeDatabaseKeyManager();
    final key = await keyManager.getOrCreateKey('user_alice');
    dbPath = p.join(tempDir.path, 'tx_repo_test.db');
    final executor = EncryptedDatabaseFactory.createEncryptedExecutor(
      file: File(dbPath),
      encryptionKey: key,
      inBackground: false,
    );
    database = db.AppDatabase.forTesting(executor);
    categoryRepo = DriftCategoryRepository(database);
    pmRepo = DriftPaymentMethodRepository(database);
    txRepo = DriftTransactionRepository(database, clock: () => baseTime + 50);
    await seedReferences(categoryRepo, pmRepo);
  });

  tearDown(() async {
    await database.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('CRUD and domain/Drift round-trip mapping', () {
    test('creates and retrieves INCOME, EXPENSE, TRANSFER, and historical BGN', () async {
      final income = makeTx(
        id: 'tx-income',
        type: TransactionType.income,
        currency: usd,
        amountMinorUnits: 500000,
        categoryId: 'cat-salary',
        merchant: 'Employer',
        description: 'Monthly pay',
        notes: null,
        source: TransactionSource.manual,
      );
      final expenseJpy = makeTx(
        id: 'tx-jpy',
        type: TransactionType.expense,
        currency: jpy,
        amountMinorUnits: 1200,
        date: TransactionDate(2024, 2, 29),
        categoryId: 'cat-food',
        paymentMethodId: 'pm-card',
        merchant: 'Ramen Bar',
        source: TransactionSource.aiReceipt,
      );
      final transfer = makeTx(
        id: 'tx-transfer',
        type: TransactionType.transfer,
        currency: kwd,
        amountMinorUnits: 25500,
        categoryId: null,
        paymentMethodId: 'pm-bank',
        counterPaymentMethodId: 'pm-card',
        merchant: null,
        isCreditCardBillPayment: true,
        source: TransactionSource.csvImport,
      );

      expect(await txRepo.create(income), equals(income));
      expect(await txRepo.create(expenseJpy), equals(expenseJpy));
      expect(await txRepo.create(transfer), equals(transfer));

      expect(await txRepo.getById('tx-income'), equals(income));
      expect(await txRepo.getById('tx-jpy'), equals(expenseJpy));
      expect(await txRepo.getById('tx-transfer'), equals(transfer));

      // Persisted historical BGN row remains readable through TransactionMapper
      await database
          .into(database.transactions)
          .insert(
            db.TransactionsCompanion.insert(
              id: 'tx-bgn',
              type: TransactionType.expense,
              amountMinorUnits: 1250,
              currency: 'BGN',
              transactionDate: TransactionDate(2025, 11, 10).toUtcMidnightMs(),
              categoryId: const Value('cat-food'),
              paymentMethodId: 'pm-cash',
              createdAt: baseTime,
              updatedAt: baseTime,
            ),
          );
      final readBgn = await txRepo.getById('tx-bgn');
      expect(readBgn?.currency, equals(historicBgn));
      expect(readBgn?.currency.isHistorical, isTrue);
      expect(readBgn?.amount.formatWithCode(), '12.50 BGN');
    });
  });

  group('Optimistic concurrency updates', () {
    test(
      'increments version once, preserves id/createdAt, and resets syncStatus',
      () async {
        final created = await txRepo.create(
          makeTx(id: 'tx-u1', merchant: 'Initial', notes: 'v1 note'),
        );
        await (database.update(
          database.transactions,
        )..where((t) => t.id.equals('tx-u1'))).write(
          const db.TransactionsCompanion(syncStatus: Value(SyncStatus.synced)),
        );

        final updated = await txRepo.update(
          created.copyWith(
            merchant: 'Updated Merchant',
            notes: null,
            amount: Money(currency: eur, amountMinorUnits: 2500),
            createdAt: baseTime + 999999, // must remain immutable
          ),
          expectedVersion: 1,
          updatedAt: baseTime + 100,
        );

        expect(updated.id, 'tx-u1');
        expect(updated.merchant, 'Updated Merchant');
        expect(updated.notes, isNull);
        expect(updated.currency, equals(eur));
        expect(updated.amountMinorUnits, 2500);
        expect(updated.createdAt, baseTime);
        expect(updated.updatedAt, baseTime + 100);
        expect(updated.syncStatus, SyncStatus.pending);
        expect(updated.version, 2);

        final updatedAgain = await txRepo.update(
          updated.copyWith(merchant: 'Third'),
          expectedVersion: 2,
          updatedAt: baseTime + 200,
        );
        expect(updatedAgain.version, 3);
        expect(updatedAgain.createdAt, baseTime);
      },
    );

    test(
      'stale update throws StaleMutationException and modifies zero fields',
      () async {
        final created = await txRepo.create(
          makeTx(id: 'tx-stale', merchant: 'Original', amountMinorUnits: 1200),
        );
        final latest = await txRepo.update(
          created.copyWith(
            merchant: 'Winner',
            amount: Money(currency: usd, amountMinorUnits: 2400),
          ),
          expectedVersion: 1,
          updatedAt: baseTime + 100,
        );

        await expectLater(
          () => txRepo.update(
            created.copyWith(
              merchant: 'Loser',
              amount: Money(currency: usd, amountMinorUnits: 9999),
            ),
            expectedVersion: 1,
            updatedAt: baseTime + 200,
          ),
          throwsA(
            isA<StaleMutationException>()
                .having((e) => e.entityId, 'entityId', 'tx-stale')
                .having((e) => e.expectedVersion, 'expectedVersion', 1)
                .having((e) => e.actualVersion, 'actualVersion', 2),
          ),
        );

        expect(await txRepo.getById('tx-stale'), equals(latest));
      },
    );

    test(
      'missing and deleted transactions throw TransactionNotFoundException',
      () async {
        final tx = makeTx(id: 'tx-missing');
        await expectLater(
          () => txRepo.update(tx, expectedVersion: 1),
          throwsA(isA<TransactionNotFoundException>()),
        );

        await txRepo.create(makeTx(id: 'tx-del'));
        await txRepo.softDeleteWithAttachments(
          'tx-del',
          expectedVersion: 1,
          deletedAt: baseTime + 50,
        );
        await expectLater(
          () => txRepo.update(makeTx(id: 'tx-del'), expectedVersion: 2),
          throwsA(isA<TransactionNotFoundException>()),
        );
      },
    );
  });

  group('Atomic softDeleteWithAttachments', () {
    test('tombstones parent and active attachments and increments each version once', () async {
      await txRepo.create(makeTx(id: 'tx-parent'));
      await (database.update(
        database.transactions,
      )..where((t) => t.id.equals('tx-parent'))).write(
        const db.TransactionsCompanion(syncStatus: Value(SyncStatus.synced)),
      );
      await insertAttachment(
        targetDb: database,
        id: 'att-active-1',
        transactionId: 'tx-parent',
        version: 1,
      );
      await insertAttachment(
        targetDb: database,
        id: 'att-active-2',
        transactionId: 'tx-parent',
        version: 3,
      );
      await insertAttachment(
        targetDb: database,
        id: 'att-already-deleted',
        transactionId: 'tx-parent',
        deletedAt: baseTime - 500,
        syncStatus: SyncStatus.synced,
        version: 4,
      );

      const deleteTs = baseTime + 500;
      await txRepo.softDeleteWithAttachments(
        'tx-parent',
        expectedVersion: 1,
        deletedAt: deleteTs,
      );

      // Excluded from normal reads
      expect(await txRepo.getById('tx-parent'), isNull);
      final tombstoned = await txRepo.getById(
        'tx-parent',
        includeDeleted: true,
      );
      expect(tombstoned?.deletedAt, deleteTs);
      expect(tombstoned?.updatedAt, deleteTs);
      expect(tombstoned?.syncStatus, SyncStatus.pending);
      expect(tombstoned?.version, 2);

      // Active attachments tombstoned and version incremented exactly once
      final a1 = await (database.select(
        database.attachments,
      )..where((a) => a.id.equals('att-active-1'))).getSingle();
      expect(a1.deletedAt, deleteTs);
      expect(a1.updatedAt, deleteTs);
      expect(a1.syncStatus, SyncStatus.pending);
      expect(a1.version, 2);

      final a2 = await (database.select(
        database.attachments,
      )..where((a) => a.id.equals('att-active-2'))).getSingle();
      expect(a2.deletedAt, deleteTs);
      expect(a2.updatedAt, deleteTs);
      expect(a2.syncStatus, SyncStatus.pending);
      expect(a2.version, 4);

      // Already-deleted attachment left untouched
      final a3 = await (database.select(
        database.attachments,
      )..where((a) => a.id.equals('att-already-deleted'))).getSingle();
      expect(a3.deletedAt, baseTime - 500);
      expect(a3.syncStatus, SyncStatus.synced);
      expect(a3.version, 4);
    });

    test(
      'stale, missing, and already-deleted soft-deletes leave data untouched',
      () async {
        await txRepo.create(makeTx(id: 'tx-sd'));
        await insertAttachment(
          targetDb: database,
          id: 'att-sd',
          transactionId: 'tx-sd',
        );

        await expectLater(
          () => txRepo.softDeleteWithAttachments(
            'tx-sd',
            expectedVersion: 99,
            deletedAt: baseTime + 100,
          ),
          throwsA(isA<StaleMutationException>()),
        );

        expect(await txRepo.getById('tx-sd'), isNotNull);
        final att = await (database.select(
          database.attachments,
        )..where((a) => a.id.equals('att-sd'))).getSingle();
        expect(att.deletedAt, isNull);
        expect(att.version, 1);

        await expectLater(
          () => txRepo.softDeleteWithAttachments(
            'tx-nonexistent',
            expectedVersion: 1,
            deletedAt: baseTime + 100,
          ),
          throwsA(isA<TransactionNotFoundException>()),
        );

        await txRepo.softDeleteWithAttachments(
          'tx-sd',
          expectedVersion: 1,
          deletedAt: baseTime + 100,
        );
        await expectLater(
          () => txRepo.softDeleteWithAttachments(
            'tx-sd',
            expectedVersion: 2,
            deletedAt: baseTime + 200,
          ),
          throwsA(isA<TransactionNotFoundException>()),
        );
      },
    );

    test('rolls back parent and child tombstones/versions on attachment update failure', () async {
      await txRepo.create(makeTx(id: 'tx-rb'));
      await (database.update(
        database.transactions,
      )..where((t) => t.id.equals('tx-rb'))).write(
        const db.TransactionsCompanion(syncStatus: Value(SyncStatus.synced)),
      );
      await insertAttachment(
        targetDb: database,
        id: 'att-1',
        transactionId: 'tx-rb',
      );
      await insertAttachment(
        targetDb: database,
        id: 'att-2',
        transactionId: 'tx-rb',
      );

      await database.customStatement('''
        CREATE TEMP TRIGGER fail_second_attachment
        BEFORE UPDATE ON attachments
        WHEN NEW.id = 'att-2' AND NEW.deleted_at IS NOT NULL
        BEGIN
          SELECT RAISE(ABORT, 'simulated attachment tombstone failure');
        END;
      ''');

      await expectLater(
        () => txRepo.softDeleteWithAttachments(
          'tx-rb',
          expectedVersion: 1,
          deletedAt: baseTime + 900,
        ),
        throwsA(isA<sqlite.SqliteException>()),
      );

      final parent = await txRepo.getById('tx-rb', includeDeleted: true);
      expect(parent?.deletedAt, isNull);
      expect(parent?.updatedAt, baseTime);
      expect(parent?.syncStatus, SyncStatus.synced);
      expect(parent?.version, 1);

      for (final attId in ['att-1', 'att-2']) {
        final att = await (database.select(
          database.attachments,
        )..where((a) => a.id.equals(attId))).getSingle();
        expect(att.deletedAt, isNull);
        expect(att.updatedAt, baseTime);
        expect(att.syncStatus, SyncStatus.synced);
        expect(att.version, 1);
      }
    });
  });

  group('Query engine, dual-endpoint matching, and keyset pagination', () {
    setUp(() async {
      await txRepo.create(
        makeTx(
          id: 'tx-1',
          type: TransactionType.income,
          currency: usd,
          amountMinorUnits: 50000,
          date: TransactionDate(2026, 12, 1),
          categoryId: 'cat-salary',
          paymentMethodId: 'pm-bank',
          merchant: 'Acme Corp',
          source: TransactionSource.manual,
        ),
      );
      await txRepo.create(
        makeTx(
          id: 'tx-2',
          type: TransactionType.expense,
          currency: usd,
          amountMinorUnits: 2000,
          date: TransactionDate(2026, 12, 10),
          categoryId: 'cat-food',
          paymentMethodId: 'pm-card',
          merchant: 'Blue Tokai 100%_Cafe',
          source: TransactionSource.aiReceipt,
        ),
      );
      await txRepo.create(
        makeTx(
          id: 'tx-3',
          type: TransactionType.expense,
          currency: usd,
          amountMinorUnits: 2000,
          date: TransactionDate(2026, 12, 10),
          categoryId: 'cat-travel',
          paymentMethodId: 'pm-card',
          merchant: 'Metro Rail',
          source: TransactionSource.aiNaturalLanguage,
        ),
      );
      await txRepo.create(
        makeTx(
          id: 'tx-4',
          type: TransactionType.transfer,
          currency: usd,
          amountMinorUnits: 4000,
          date: TransactionDate(2026, 12, 15),
          categoryId: null,
          paymentMethodId: 'pm-bank',
          counterPaymentMethodId: 'pm-card',
          merchant: 'Card Bill Payment',
          isCreditCardBillPayment: true,
          source: TransactionSource.manual,
        ),
      );
      await txRepo.create(
        makeTx(
          id: 'tx-5',
          type: TransactionType.expense,
          currency: eur,
          amountMinorUnits: 1500,
          date: TransactionDate(2026, 12, 20),
          categoryId: 'cat-food',
          paymentMethodId: 'pm-cash',
          merchant: 'Paris Bistro',
          source: TransactionSource.csvImport,
        ),
      );
      await txRepo.create(
        makeTx(
          id: 'tx-deleted',
          type: TransactionType.expense,
          currency: usd,
          amountMinorUnits: 2000,
          date: TransactionDate(2026, 12, 10),
          categoryId: 'cat-food',
          paymentMethodId: 'pm-card',
          merchant: 'Deleted Merchant',
        ),
      );
      await txRepo.softDeleteWithAttachments(
        'tx-deleted',
        expectedVersion: 1,
        deletedAt: baseTime + 100,
      );
    });

    test('supports every filter dimension, LIKE escaping, and excludes soft-deleted', () async {
      // Half-open date range
      final byDate = await txRepo.query(
        TransactionQueryFilter(
          startDate: TransactionDate(2026, 12, 10),
          endDate: TransactionDate(2026, 12, 15),
        ),
      );
      expect(byDate.map((t) => t.id), ['tx-4', 'tx-3', 'tx-2']);

      // Multiple types
      final byTypes = await txRepo.query(
        TransactionQueryFilter(
          types: [TransactionType.income, TransactionType.transfer],
        ),
      );
      expect(byTypes.map((t) => t.id), ['tx-4', 'tx-1']);

      // Multiple categories
      final byCategories = await txRepo.query(
        TransactionQueryFilter(categoryIds: ['cat-food', 'cat-travel']),
      );
      expect(byCategories.map((t) => t.id), ['tx-5', 'tx-3', 'tx-2']);

      // Dual-endpoint payment method matching (card matches EXPENSE primary & TRANSFER counter)
      final byCard = await txRepo.query(
        TransactionQueryFilter(paymentMethodIds: ['pm-card']),
      );
      expect(byCard.map((t) => t.id), ['tx-4', 'tx-3', 'tx-2']);

      // Case-insensitive merchant search with literal % and _ characters
      final byMerchant = await txRepo.query(
        TransactionQueryFilter(merchantQuery: '100%_cafe'),
      );
      expect(byMerchant.map((t) => t.id), ['tx-2']);

      // Sources
      final bySources = await txRepo.query(
        TransactionQueryFilter(
          sources: [TransactionSource.aiReceipt, TransactionSource.csvImport],
        ),
      );
      expect(bySources.map((t) => t.id), ['tx-5', 'tx-2']);

      // Credit-card bill payment flag
      final billPayments = await txRepo.query(
        TransactionQueryFilter(isCreditCardBillPayment: true),
      );
      expect(billPayments.map((t) => t.id), ['tx-4']);

      // Currency and amount range
      final byAmountRange = await txRepo.query(
        TransactionQueryFilter(
          currency: usd,
          minAmountMinorUnits: 2000,
          maxAmountMinorUnits: 4000,
        ),
      );
      expect(byAmountRange.map((t) => t.id), ['tx-4', 'tx-3', 'tx-2']);

      // Combined filters + watchQuery
      final combined = TransactionQueryFilter(
        startDate: TransactionDate(2026, 12, 1),
        endDate: TransactionDate(2026, 12, 15),
        types: [TransactionType.expense],
        categoryIds: ['cat-food'],
        paymentMethodIds: ['pm-card'],
        currency: usd,
        minAmountMinorUnits: 1500,
        maxAmountMinorUnits: 2500,
        merchantQuery: 'tokai',
        sources: [TransactionSource.aiReceipt],
        isCreditCardBillPayment: false,
      );
      expect((await txRepo.query(combined)).map((t) => t.id), ['tx-2']);
      expect((await txRepo.watchQuery(combined).first).map((t) => t.id), [
        'tx-2',
      ]);
    });

    test('paginates deterministically across all 4 keyset sort orders with ID tie-breaker', () async {
      Future<List<String>> collectPages(
        TransactionQueryFilter baseFilter,
      ) async {
        final collected = <String>[];
        TransactionCursor? nextCursor;
        while (true) {
          final page = await txRepo.query(baseFilter, cursor: nextCursor);
          if (page.isEmpty) break;
          collected.addAll(page.map((t) => t.id));
          final last = page.last;
          nextCursor = switch (baseFilter.sortOption) {
            TransactionSortOption.dateDesc ||
            TransactionSortOption.dateAsc => TransactionDateCursor(
              transactionDate: last.transactionDate,
              lastId: last.id,
            ),
            TransactionSortOption.amountDesc ||
            TransactionSortOption.amountAsc => TransactionAmountCursor(
              currency: last.currency,
              amountMinorUnits: last.amountMinorUnits,
              lastId: last.id,
            ),
          };
          if (page.length < baseFilter.limit) break;
        }
        return collected;
      }

      expect(
        await collectPages(
          TransactionQueryFilter(
            sortOption: TransactionSortOption.dateDesc,
            limit: 2,
          ),
        ),
        ['tx-5', 'tx-4', 'tx-3', 'tx-2', 'tx-1'],
      );
      expect(
        await collectPages(
          TransactionQueryFilter(
            sortOption: TransactionSortOption.dateAsc,
            limit: 2,
          ),
        ),
        ['tx-1', 'tx-2', 'tx-3', 'tx-4', 'tx-5'],
      );
      expect(
        await collectPages(
          TransactionQueryFilter(
            currency: usd,
            sortOption: TransactionSortOption.amountDesc,
            limit: 2,
          ),
        ),
        ['tx-1', 'tx-4', 'tx-3', 'tx-2'],
      );
      expect(
        await collectPages(
          TransactionQueryFilter(
            currency: usd,
            sortOption: TransactionSortOption.amountAsc,
            limit: 2,
          ),
        ),
        ['tx-2', 'tx-3', 'tx-4', 'tx-1'],
      );
    });

    test(
      'rejects incompatible cursor/sort/currency overrides in query()',
      () async {
        final dateCursor = TransactionDateCursor(
          transactionDate: TransactionDate(2026, 12, 10),
          lastId: 'tx-2',
        );
        final eurAmountCursor = TransactionAmountCursor(
          currency: eur,
          amountMinorUnits: 1500,
          lastId: 'tx-5',
        );

        await expectLater(
          () => txRepo.query(
            TransactionQueryFilter(
              currency: usd,
              sortOption: TransactionSortOption.amountAsc,
            ),
            cursor: dateCursor,
          ),
          throwsA(isA<InvalidQueryFilterException>()),
        );
        await expectLater(
          () => txRepo.query(
            TransactionQueryFilter(
              currency: usd,
              sortOption: TransactionSortOption.amountAsc,
            ),
            cursor: eurAmountCursor,
          ),
          throwsA(isA<InvalidQueryFilterException>()),
        );
      },
    );
  });

  group('SQLCipher encryption and per-user database isolation', () {
    test(
      'isolates user A and user B databases without user_id column',
      () async {
        await txRepo.create(makeTx(id: 'tx-alice-secret'));

        final columns = await database
            .customSelect('PRAGMA table_info(transactions);')
            .get();
        final columnNames = columns.map((r) => r.read<String>('name')).toSet();
        expect(columnNames.contains('user_id'), isFalse);

        final fileB = await EncryptedDatabaseFactory.getDatabaseFileForUser(
          userId: 'user_bob',
          keyManager: keyManager,
          getDirectory: () async => tempDir,
        );
        final keyB = await keyManager.getOrCreateKey('user_bob');
        final dbB = db.AppDatabase.forTesting(
          EncryptedDatabaseFactory.createEncryptedExecutor(
            file: fileB,
            encryptionKey: keyB,
            inBackground: false,
          ),
        );
        try {
          final txRepoB = DriftTransactionRepository(dbB);
          expect(await txRepoB.getById('tx-alice-secret'), isNull);
          expect(await txRepoB.query(TransactionQueryFilter()), isEmpty);
        } finally {
          await dbB.close();
        }

        // Confirm alice's database file is encrypted on disk
        final plain = sqlite.sqlite3.open(dbPath);
        try {
          expect(
            () => plain.select('SELECT count(*) FROM sqlite_master;'),
            throwsA(
              isA<sqlite.SqliteException>().having(
                (e) => e.message,
                'message',
                contains('file is not a database'),
              ),
            ),
          );
        } finally {
          plain.close();
        }
      },
    );
  });
}
