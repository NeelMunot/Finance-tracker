import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:finance_tracker/data/database/app_database.dart' as db;
import 'package:finance_tracker/data/repositories/drift_category_repository.dart';
import 'package:finance_tracker/data/repositories/drift_payment_method_repository.dart';
import 'package:finance_tracker/domain/domain.dart';
import 'package:finance_tracker/infrastructure/database/encrypted_database_factory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../fakes/fake_database_key_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  const baseTime = 1798718400000;

  late Directory tempDir;
  late db.AppDatabase database;
  late DriftCategoryRepository categoryRepo;
  late DriftPaymentMethodRepository pmRepo;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'finance_tracker_ref_repo_test_',
    );
    final keyManager = FakeDatabaseKeyManager();
    final key = await keyManager.getOrCreateKey('ref_repo_test_user');
    final executor = EncryptedDatabaseFactory.createEncryptedExecutor(
      file: File(p.join(tempDir.path, 'ref_repo_test.db')),
      encryptionKey: key,
      inBackground: false,
    );
    database = db.AppDatabase.forTesting(executor);
    categoryRepo = DriftCategoryRepository(database, clock: () => baseTime + 5);
    pmRepo = DriftPaymentMethodRepository(database, clock: () => baseTime + 5);
  });

  tearDown(() async {
    await database.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('DriftCategoryRepository', () {
    test(
      'supports active filtering, historical lookup, and watchActive',
      () async {
        final activeExp = await categoryRepo.create(
          const Category(
            id: 'cat-exp-active',
            name: 'Groceries',
            type: CategoryType.expense,
            icon: 'shopping_cart',
            color: '#11AA22',
            createdAt: baseTime,
            updatedAt: baseTime,
          ),
        );
        await categoryRepo.create(
          const Category(
            id: 'cat-inc-active',
            name: 'Salary',
            type: CategoryType.income,
            createdAt: baseTime,
            updatedAt: baseTime,
          ),
        );
        await categoryRepo.create(
          const Category(
            id: 'cat-exp-archived',
            name: 'Old Subscriptions',
            type: CategoryType.expense,
            active: false,
            createdAt: baseTime,
            updatedAt: baseTime,
          ),
        );
        await categoryRepo.create(
          const Category(
            id: 'cat-exp-deleted',
            name: 'Deleted Cat',
            type: CategoryType.expense,
            createdAt: baseTime,
            updatedAt: baseTime,
          ),
        );
        await categoryRepo.softDelete(
          'cat-exp-deleted',
          expectedVersion: 1,
          deletedAt: baseTime + 100,
        );

        // Normal active list excludes archived and deleted
        final allActive = await categoryRepo.getActive();
        expect(allActive.map((c) => c.id), [
          'cat-exp-active',
          'cat-inc-active',
        ]);

        final expenseActive = await categoryRepo.getActive(
          type: CategoryType.expense,
        );
        expect(expenseActive.map((c) => c.id), ['cat-exp-active']);

        // getById returns active & archived, null for deleted
        expect(await categoryRepo.getById('cat-exp-active'), equals(activeExp));
        expect(await categoryRepo.getById('cat-exp-archived'), isNotNull);
        expect(await categoryRepo.getById('cat-exp-deleted'), isNull);

        // getByIdIncludeInactiveAndDeleted retrieves all three states
        expect(
          await categoryRepo.getByIdIncludeInactiveAndDeleted(
            'cat-exp-archived',
          ),
          isA<Category>().having((c) => c.active, 'active', isFalse),
        );
        expect(
          await categoryRepo.getByIdIncludeInactiveAndDeleted(
            'cat-exp-deleted',
          ),
          isA<Category>().having((c) => c.isDeleted, 'isDeleted', isTrue),
        );

        // watchActive emits active rows only
        final watched = await categoryRepo
            .watchActive(type: CategoryType.income)
            .first;
        expect(watched.map((c) => c.id), ['cat-inc-active']);
      },
    );

    test(
      'enforces optimistic concurrency and preserves createdAt on update',
      () async {
        final created = await categoryRepo.create(
          const Category(
            id: 'cat-1',
            name: 'Food',
            type: CategoryType.expense,
            createdAt: baseTime,
            updatedAt: baseTime,
          ),
        );
        // Mark synced in DB to prove update flips it back to pending
        await (database.update(
          database.categories,
        )..where((c) => c.id.equals('cat-1'))).write(
          const db.CategoriesCompanion(syncStatus: Value(SyncStatus.synced)),
        );

        final updated = await categoryRepo.update(
          created.copyWith(
            name: 'Dining Out',
            active: false,
            createdAt: baseTime + 9999, // must be ignored
          ),
          expectedVersion: 1,
          updatedAt: baseTime + 50,
        );

        expect(updated.name, 'Dining Out');
        expect(updated.active, isFalse);
        expect(updated.createdAt, baseTime);
        expect(updated.updatedAt, baseTime + 50);
        expect(updated.version, 2);
        expect(updated.syncStatus, SyncStatus.pending);

        // Stale update throws and leaves persisted row unchanged
        await expectLater(
          () => categoryRepo.update(
            updated.copyWith(name: 'Should Not Persist'),
            expectedVersion: 1,
          ),
          throwsA(
            isA<StaleMutationException>()
                .having((e) => e.expectedVersion, 'expectedVersion', 1)
                .having((e) => e.actualVersion, 'actualVersion', 2),
          ),
        );
        expect((await categoryRepo.getById('cat-1'))?.name, 'Dining Out');

        // Missing and soft-deleted throw CategoryNotFoundException
        await expectLater(
          () => categoryRepo.softDelete(
            'cat-missing',
            expectedVersion: 1,
            deletedAt: baseTime + 60,
          ),
          throwsA(isA<CategoryNotFoundException>()),
        );
        await categoryRepo.softDelete(
          'cat-1',
          expectedVersion: 2,
          deletedAt: baseTime + 70,
        );
        await expectLater(
          () => categoryRepo.update(updated, expectedVersion: 3),
          throwsA(isA<CategoryNotFoundException>()),
        );
      },
    );
  });

  group('DriftPaymentMethodRepository', () {
    test(
      'supports linked/unlinked cards, historical lookup, and watchActive',
      () async {
        await database
            .into(database.creditCards)
            .insert(
              db.CreditCardsCompanion.insert(
                id: 'cc-1',
                name: 'Millennia',
                issuer: 'HDFC',
                statementDay: 15,
                dueDay: 5,
                createdAt: baseTime,
                updatedAt: baseTime,
              ),
            );

        await pmRepo.create(
          const PaymentMethod(
            id: 'pm-bank',
            name: 'HDFC Bank',
            kind: PaymentMethodKind.bank,
            createdAt: baseTime,
            updatedAt: baseTime,
          ),
        );
        await pmRepo.create(
          const PaymentMethod(
            id: 'pm-card-linked',
            name: 'Millennia Card',
            kind: PaymentMethodKind.creditCard,
            linkedCreditCardId: 'cc-1',
            createdAt: baseTime,
            updatedAt: baseTime,
          ),
        );
        await pmRepo.create(
          const PaymentMethod(
            id: 'pm-card-archived',
            name: 'Old Card',
            kind: PaymentMethodKind.creditCard,
            active: false,
            createdAt: baseTime,
            updatedAt: baseTime,
          ),
        );
        await pmRepo.create(
          const PaymentMethod(
            id: 'pm-cash-deleted',
            name: 'Deleted Wallet',
            kind: PaymentMethodKind.cash,
            createdAt: baseTime,
            updatedAt: baseTime,
          ),
        );
        await pmRepo.softDelete(
          'pm-cash-deleted',
          expectedVersion: 1,
          deletedAt: baseTime + 100,
        );

        final allActive = await pmRepo.getActive();
        expect(allActive.map((p) => p.id), ['pm-bank', 'pm-card-linked']);

        final activeCards = await pmRepo.getActive(
          kind: PaymentMethodKind.creditCard,
        );
        expect(activeCards.map((p) => p.id), ['pm-card-linked']);
        expect(activeCards.first.linkedCreditCardId, 'cc-1');

        expect(await pmRepo.getById('pm-card-archived'), isNotNull);
        expect(await pmRepo.getById('pm-cash-deleted'), isNull);
        expect(
          await pmRepo.getByIdIncludeInactiveAndDeleted('pm-card-archived'),
          isA<PaymentMethod>().having((p) => p.active, 'active', isFalse),
        );
        expect(
          await pmRepo.getByIdIncludeInactiveAndDeleted('pm-cash-deleted'),
          isA<PaymentMethod>().having((p) => p.isDeleted, 'isDeleted', isTrue),
        );

        final watched = await pmRepo
            .watchActive(kind: PaymentMethodKind.bank)
            .first;
        expect(watched.map((p) => p.id), ['pm-bank']);
      },
    );

    test(
      'enforces optimistic concurrency and version increment on update/delete',
      () async {
        final created = await pmRepo.create(
          const PaymentMethod(
            id: 'pm-1',
            name: 'Wallet',
            kind: PaymentMethodKind.wallet,
            createdAt: baseTime,
            updatedAt: baseTime,
          ),
        );

        final updated = await pmRepo.update(
          created.copyWith(name: 'UPI Wallet', createdAt: baseTime + 5555),
          expectedVersion: 1,
          updatedAt: baseTime + 20,
        );
        expect(updated.version, 2);
        expect(updated.createdAt, baseTime);
        expect(updated.updatedAt, baseTime + 20);
        expect(updated.syncStatus, SyncStatus.pending);

        await expectLater(
          () => pmRepo.update(
            updated.copyWith(name: 'Stale'),
            expectedVersion: 1,
          ),
          throwsA(isA<StaleMutationException>()),
        );
        expect((await pmRepo.getById('pm-1'))?.name, 'UPI Wallet');

        await expectLater(
          () => pmRepo.softDelete(
            'pm-1',
            expectedVersion: 1,
            deletedAt: baseTime + 30,
          ),
          throwsA(isA<StaleMutationException>()),
        );
        expect(await pmRepo.getById('pm-1'), isNotNull);

        await pmRepo.softDelete(
          'pm-1',
          expectedVersion: 2,
          deletedAt: baseTime + 40,
        );
        final deletedRow = await pmRepo.getByIdIncludeInactiveAndDeleted(
          'pm-1',
        );
        expect(deletedRow?.deletedAt, baseTime + 40);
        expect(deletedRow?.version, 3);
        expect(deletedRow?.syncStatus, SyncStatus.pending);
      },
    );
  });
}
