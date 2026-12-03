import 'package:daftar_el_cash/data/cash_database.dart';
import 'package:daftar_el_cash/models/backup_payload.dart';
import 'package:daftar_el_cash/models/cash_transaction.dart';
import 'package:daftar_el_cash/models/debt_account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late CashDatabase db;

  setUp(() {
    db = CashDatabase(
      dbFactory: databaseFactoryFfi,
      customPath: inMemoryDatabasePath,
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('inserts transactions, computes SQLite COUNT(*), and summarizes monthly rows', () async {
    final DateTime d1 = DateTime(2026, 12, 1, 10, 30);
    final DateTime d2 = DateTime(2026, 12, 1, 14, 0);

    await db.insertTx(
      CashTransaction.create(type: TxType.deposit, amount: 1000, profit: 10, timestamp: d1),
    );
    await db.insertTx(
      CashTransaction.create(type: TxType.withdraw, amount: 400, profit: 5, timestamp: d2),
    );

    expect(await db.getTransactionCount(), 2);

    final List<DailySummaryRow> monthly = await db.getMonthly('2026-12');
    expect(monthly.length, 1);
    expect(monthly.first.depositTotal, 1000);
    expect(monthly.first.withdrawTotal, 400);
    expect(monthly.first.profitTotal, 15);
  });

  test('executes atomic addOrMergeDebt, partial payment adjustDebt, settle, reopen, and cascade delete', () async {
    await db.addOrMergeDebt('عمرو خالد', 500, 'for_me', '01099887766');
    await db.addOrMergeDebt('عمرو خالد', 250, 'for_me', '');

    List<DebtAccount> debts = await db.getAllDebts();
    expect(debts.length, 1);
    expect(debts.first.amount, 750);
    expect(debts.first.logs.length, 2);

    // Partial payment ('سداد جزء')
    await db.adjustDebt(debts.first, false, 300, 'دفعة أولى');
    debts = await db.getAllDebts();
    expect(debts.first.amount, 450);
    expect(debts.first.settled, isFalse);

    // Full settlement & reopen
    await db.toggleSettleFull(debts.first);
    debts = await db.getAllDebts();
    expect(debts.first.settled, isTrue);
    expect(debts.first.amount, 0);

    await db.toggleSettleFull(debts.first);
    debts = await db.getAllDebts();
    expect(debts.first.settled, isFalse);
    expect(debts.first.amount, 450);

    // Cascade delete
    await db.deleteDebt(debts.first.id!);
    expect(await db.getAllDebts(), isEmpty);
  });

  test('merges newer debt logs during non-destructive backup restore', () async {
    final DateTime t1 = DateTime(2026, 12, 1, 10);
    final DateTime t2 = DateTime(2026, 12, 2, 12);

    await db.applyPayload(
      BackupPayload(
        transactions: const <CashTransaction>[],
        debts: <DebtAccount>[
          DebtAccount(
            person: 'كريم عادل',
            amount: 1000,
            direction: 'for_me',
            updatedAt: t1,
            logs: <DebtLogEntry>[
              DebtLogEntry(kind: 'init', delta: 1000, balanceAfter: 1000, note: '', createdAt: t1),
            ],
          ),
        ],
      ),
      replaceAll: false,
    );

    final ({int addedTx, int addedDebts}) mergeStats = await db.applyPayload(
      BackupPayload(
        transactions: const <CashTransaction>[],
        debts: <DebtAccount>[
          DebtAccount(
            person: 'كريم عادل',
            amount: 600,
            direction: 'for_me',
            updatedAt: t2,
            logs: <DebtLogEntry>[
              DebtLogEntry(kind: 'init', delta: 1000, balanceAfter: 1000, note: '', createdAt: t1),
              DebtLogEntry(kind: 'pay', delta: 400, balanceAfter: 600, note: 'سداد', createdAt: t2),
            ],
          ),
        ],
      ),
      replaceAll: false,
    );

    expect(mergeStats.addedDebts, 1);
    final List<DebtAccount> updated = await db.getAllDebts();
    expect(updated.single.amount, 600);
    expect(updated.single.logs.length, 2);
  });
}
