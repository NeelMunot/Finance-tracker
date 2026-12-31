import 'dart:io';

import 'package:finance_tracker/data/database/app_database.dart' as db;
import 'package:finance_tracker/data/repositories/drift_category_repository.dart';
import 'package:finance_tracker/data/repositories/drift_payment_method_repository.dart';
import 'package:finance_tracker/data/repositories/drift_transaction_repository.dart';
import 'package:finance_tracker/domain/domain.dart';
import 'package:finance_tracker/infrastructure/database/encrypted_database_factory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('Android SQLCipher Transaction Repository Integration', () {
    const testKey =
        'a1b2c3d4e5f678901234567890abcdefa1b2c3d4e5f678901234567890abcdef';
    const baseTime = 1798718400000;

    late Directory documentsDir;
    late File testDbFile;

    Future<void> cleanUpTestFiles() async {
      final targets = [
        testDbFile,
        File('${testDbFile.path}-journal'),
        File('${testDbFile.path}-wal'),
        File('${testDbFile.path}-shm'),
      ];
      for (final file in targets) {
        try {
          if (await file.exists()) {
            await file.delete();
          }
        } on Object {
          // Ignore if already deleted.
        }
      }
    }

    setUp(() async {
      documentsDir = await getApplicationDocumentsDirectory();
      testDbFile = File(p.join(documentsDir.path, 'android_tx_repo_test.db'));
      await cleanUpTestFiles();
    });

    tearDown(() async {
      await cleanUpTestFiles();
    });

    tearDownAll(() async {
      await cleanUpTestFiles();
    });

    testWidgets(
      'executes CRUD, optimistic updates, atomic soft-delete, and keyset queries on encrypted Android DB',
      (tester) async {
        final executor = EncryptedDatabaseFactory.createEncryptedExecutor(
          file: testDbFile,
          encryptionKey: testKey,
          inBackground: true,
        );
        final appDb = db.AppDatabase.forTesting(executor);
        try {
          final catRepo = DriftCategoryRepository(appDb);
          final pmRepo = DriftPaymentMethodRepository(appDb);
          final txRepo = DriftTransactionRepository(appDb);

          await catRepo.create(
            const Category(
              id: 'cat-food',
              name: 'Food',
              type: CategoryType.expense,
              active: false,
              createdAt: baseTime,
              updatedAt: baseTime,
            ),
          );
          expect(
            await catRepo.getByIdIncludeInactiveAndDeleted('cat-food'),
            isNotNull,
          );
          expect(await catRepo.getActive(), isEmpty);

          await pmRepo.create(
            const PaymentMethod(
              id: 'pm-bank',
              name: 'Bank',
              kind: PaymentMethodKind.bank,
              createdAt: baseTime,
              updatedAt: baseTime,
            ),
          );
          await pmRepo.create(
            const PaymentMethod(
              id: 'pm-card',
              name: 'Card',
              kind: PaymentMethodKind.creditCard,
              createdAt: baseTime,
              updatedAt: baseTime,
            ),
          );

          final usd = Currency.fromActiveCode('USD');
          final purchase = await txRepo.create(
            Transaction(
              id: 'tx-1',
              type: TransactionType.expense,
              amount: Money(currency: usd, amountMinorUnits: 2500),
              transactionDate: TransactionDate(2026, 12, 10),
              categoryId: 'cat-food',
              paymentMethodId: 'pm-card',
              merchant: 'Android Cafe',
              createdAt: baseTime,
              updatedAt: baseTime,
            ),
          );
          final billPayment = await txRepo.create(
            Transaction(
              id: 'tx-2',
              type: TransactionType.transfer,
              amount: Money(currency: usd, amountMinorUnits: 2500),
              transactionDate: TransactionDate(2026, 12, 15),
              paymentMethodId: 'pm-bank',
              counterPaymentMethodId: 'pm-card',
              isCreditCardBillPayment: true,
              createdAt: baseTime,
              updatedAt: baseTime,
            ),
          );

          // Optimistic update increments version atomically
          final updated = await txRepo.update(
            purchase.copyWith(merchant: 'Android Cafe Updated'),
            expectedVersion: 1,
            updatedAt: baseTime + 100,
          );
          expect(updated.version, 2);
          expect(updated.createdAt, baseTime);

          // Dual-endpoint query matches both purchase and bill payment
          final cardResults = await txRepo.query(
            TransactionQueryFilter(paymentMethodIds: ['pm-card']),
          );
          expect(cardResults.map((t) => t.id), ['tx-2', 'tx-1']);

          // Atomic soft-delete tombstones transaction and active attachment
          await appDb
              .into(appDb.attachments)
              .insert(
                db.AttachmentsCompanion.insert(
                  id: 'att-1',
                  transactionId: billPayment.id,
                  storagePath: 'users/u/receipts/att-1.jpg',
                  fileName: 'att-1.jpg',
                  mimeType: 'image/jpeg',
                  sizeBytes: 1024,
                  createdAt: baseTime,
                  updatedAt: baseTime,
                ),
              );

          await txRepo.softDeleteWithAttachments(
            billPayment.id,
            expectedVersion: 1,
            deletedAt: baseTime + 200,
          );
          expect(await txRepo.getById(billPayment.id), isNull);
          final att = await (appDb.select(
            appDb.attachments,
          )..where((a) => a.id.equals('att-1'))).getSingle();
          expect(att.deletedAt, baseTime + 200);
          expect(att.version, 2);
          expect(att.syncStatus, SyncStatus.pending);
        } finally {
          await appDb.close();
        }

        // Verify encrypted file cannot be read without key
        final plain = sqlite.sqlite3.open(testDbFile.path);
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
