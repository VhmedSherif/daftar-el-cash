import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/backup_payload.dart';
import '../models/cash_transaction.dart';
import '../models/debt_account.dart';
import '../utils/formatters.dart';

class CashDatabase {
  static const String defaultDbName = 'daftar_el_cash_v2.db';
  static const int schemaVersion = 2;

  final DatabaseFactory? _customFactory;
  final String? _customPath;

  Database? _db;
  Future<Database>? _opening;

  CashDatabase({DatabaseFactory? dbFactory, String? customPath})
      : _customFactory = dbFactory,
        _customPath = customPath;

  static final CashDatabase instance = CashDatabase();

  /// Thread-safe / async-safe database getter preventing concurrent openDatabase races.
  Future<Database> get database {
    if (_db != null) return Future<Database>.value(_db!);
    return _opening ??= _initDb().then((Database opened) {
      _db = opened;
      return opened;
    }).catchError((Object err) {
      _opening = null;
      throw err;
    });
  }

  Future<Database> _initDb() async {
    final DatabaseFactory factory = _customFactory ?? databaseFactory;
    final String dbPath = _customPath ??
        p.join(await factory.getDatabasesPath(), defaultDbName);

    return factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (Database db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (Database db, int version) async {
          await db.execute('''
            CREATE TABLE transactions(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              type TEXT NOT NULL,
              amount REAL NOT NULL,
              profit REAL NOT NULL,
              date_key TEXT NOT NULL,
              month_key TEXT NOT NULL,
              created_at TEXT NOT NULL
            )
          ''');
          await db.execute('CREATE INDEX idx_tx_date ON transactions(date_key)');
          await db.execute('CREATE INDEX idx_tx_month ON transactions(month_key)');

          await db.execute('''
            CREATE TABLE debts(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              person TEXT NOT NULL,
              amount REAL NOT NULL,
              last_cleared REAL NOT NULL DEFAULT 0,
              direction TEXT NOT NULL,
              note TEXT NOT NULL DEFAULT "",
              settled INTEGER NOT NULL DEFAULT 0,
              updated_at TEXT NOT NULL
            )
          ''');
          await db.execute(
            'CREATE INDEX idx_debts_person_dir ON debts(person, direction)',
          );

          await db.execute('''
            CREATE TABLE debt_logs(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              debt_id INTEGER NOT NULL,
              kind TEXT NOT NULL,
              delta REAL NOT NULL,
              balance_after REAL NOT NULL,
              note TEXT NOT NULL DEFAULT "",
              created_at TEXT NOT NULL,
              FOREIGN KEY(debt_id) REFERENCES debts(id) ON DELETE CASCADE
            )
          ''');
          await db.execute(
            'CREATE INDEX idx_debt_logs_debt_id ON debt_logs(debt_id)',
          );
        },
        onUpgrade: (Database db, int oldVersion, int newVersion) async {
          if (oldVersion < 2) {
            await db.execute(
              'CREATE INDEX IF NOT EXISTS idx_debts_person_dir ON debts(person, direction)',
            );
            await db.execute(
              'CREATE INDEX IF NOT EXISTS idx_debt_logs_debt_id ON debt_logs(debt_id)',
            );
          }
        },
      ),
    );
  }

  Future<void> close() async {
    final Database? current = _db;
    _db = null;
    _opening = null;
    if (current != null) {
      await current.close();
    }
  }

  Future<int> insertTx(CashTransaction tx) async {
    final Database db = await database;
    return db.insert('transactions', tx.toMap());
  }

  Future<void> deleteTx(int id) async {
    final Database db = await database;
    await db.delete('transactions', where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// Lightweight SQL COUNT(*) avoiding loading the entire transactions table into RAM.
  Future<int> getTransactionCount() async {
    final Database db = await database;
    final List<Map<String, Object?>> rows =
        await db.rawQuery('SELECT COUNT(*) AS cnt FROM transactions');
    if (rows.isEmpty) return 0;
    final Object? val = rows.first['cnt'];
    return (val is int) ? val : (val is num ? val.toInt() : 0);
  }

  Future<List<CashTransaction>> getTxForDate(String dateKey) async {
    final Database db = await database;
    final List<Map<String, Object?>> rows = await db.query(
      'transactions',
      where: 'date_key = ?',
      whereArgs: <Object?>[dateKey],
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(CashTransaction.fromMap).toList();
  }

  Future<List<CashTransaction>> getAllTransactions() async {
    final Database db = await database;
    final List<Map<String, Object?>> rows = await db.query(
      'transactions',
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(CashTransaction.fromMap).toList();
  }

  Future<List<DailySummaryRow>> getMonthly(String monthKey) async {
    final Database db = await database;
    final List<Map<String, Object?>> rows = await db.rawQuery('''
      SELECT
        date_key,
        COUNT(*) AS tx_count,
        COALESCE(SUM(CASE WHEN type = 'deposit' THEN amount ELSE 0 END), 0) AS dep_sum,
        COALESCE(SUM(CASE WHEN type = 'withdraw' THEN amount ELSE 0 END), 0) AS wd_sum,
        COALESCE(SUM(profit), 0) AS prof_sum
      FROM transactions
      WHERE month_key = ?
      GROUP BY date_key
      ORDER BY date_key DESC
    ''', <Object?>[monthKey]);

    return rows.map((Map<String, Object?> r) {
      return DailySummaryRow(
        dateKey: (r['date_key'] ?? '').toString(),
        txCount: (r['tx_count'] as num?)?.toInt() ?? 0,
        depositTotal: Fmt.roundMoney((r['dep_sum'] as num?)?.toDouble() ?? 0.0),
        withdrawTotal: Fmt.roundMoney((r['wd_sum'] as num?)?.toDouble() ?? 0.0),
        profitTotal: Fmt.roundMoney((r['prof_sum'] as num?)?.toDouble() ?? 0.0),
      );
    }).toList();
  }

  Future<List<DebtAccount>> getAllDebts() async {
    final Database db = await database;
    final List<Map<String, Object?>> debtRows = await db.query(
      'debts',
      orderBy: 'settled ASC, updated_at DESC, id DESC',
    );
    if (debtRows.isEmpty) return <DebtAccount>[];

    final List<Map<String, Object?>> allLogRows = await db.query(
      'debt_logs',
      orderBy: 'created_at DESC, id DESC',
    );
    final Map<int, List<DebtLogEntry>> logsByDebtId = <int, List<DebtLogEntry>>{};
    for (final Map<String, Object?> lr in allLogRows) {
      final DebtLogEntry entry = DebtLogEntry.fromMap(lr);
      final int? did = entry.debtId;
      if (did != null) {
        logsByDebtId.putIfAbsent(did, () => <DebtLogEntry>[]).add(entry);
      }
    }

    return debtRows.map((Map<String, Object?> dr) {
      final int id = (dr['id'] as num).toInt();
      return DebtAccount(
        id: id,
        person: (dr['person'] ?? '').toString(),
        amount: Fmt.roundMoney((dr['amount'] as num?)?.toDouble() ?? 0.0),
        lastCleared: Fmt.roundMoney((dr['last_cleared'] as num?)?.toDouble() ?? 0.0),
        direction: (dr['direction'] ?? 'for_me').toString(),
        note: (dr['note'] ?? '').toString(),
        settled: ((dr['settled'] as num?)?.toInt() ?? 0) == 1,
        updatedAt: DateTime.tryParse((dr['updated_at'] ?? '').toString())?.toLocal() ??
            DateTime.now(),
        logs: logsByDebtId[id] ?? const <DebtLogEntry>[],
      );
    }).toList();
  }

  /// Atomic debt creation or merge wrapped in db.transaction.
  Future<void> addOrMergeDebt(
    String person,
    double amount,
    String direction,
    String note,
  ) async {
    final String cleanPerson = person.trim();
    final double cleanAmount = Fmt.roundMoney(amount);
    if (cleanPerson.isEmpty || cleanAmount <= 0) return;

    final Database db = await database;
    final String nowIso = DateTime.now().toIso8601String();

    await db.transaction((Transaction txn) async {
      final List<Map<String, Object?>> existing = await txn.query(
        'debts',
        where: 'person = ? AND direction = ?',
        whereArgs: <Object?>[cleanPerson, direction],
        limit: 1,
      );

      if (existing.isEmpty) {
        final int debtId = await txn.insert('debts', <String, Object?>{
          'person': cleanPerson,
          'amount': cleanAmount,
          'last_cleared': 0.0,
          'direction': direction,
          'note': note.trim(),
          'settled': 0,
          'updated_at': nowIso,
        });
        await txn.insert('debt_logs', <String, Object?>{
          'debt_id': debtId,
          'kind': 'init',
          'delta': cleanAmount,
          'balance_after': cleanAmount,
          'note': note.trim(),
          'created_at': nowIso,
        });
      } else {
        final Map<String, Object?> row = existing.first;
        final int debtId = (row['id'] as num).toInt();
        final bool wasSettled = ((row['settled'] as num?)?.toInt() ?? 0) == 1;
        final double oldAmt = wasSettled
            ? 0.0
            : Fmt.roundMoney((row['amount'] as num?)?.toDouble() ?? 0.0);
        final double newBalance = Fmt.roundMoney(oldAmt + cleanAmount);
        final String mergedNote = note.trim().isNotEmpty
            ? note.trim()
            : (row['note'] ?? '').toString();

        await txn.update(
          'debts',
          <String, Object?>{
            'amount': newBalance,
            'note': mergedNote,
            'settled': 0,
            'updated_at': nowIso,
          },
          where: 'id = ?',
          whereArgs: <Object?>[debtId],
        );
        await txn.insert('debt_logs', <String, Object?>{
          'debt_id': debtId,
          'kind': 'add',
          'delta': cleanAmount,
          'balance_after': newBalance,
          'note': note.trim(),
          'created_at': nowIso,
        });
      }
    });
  }

  /// Atomic partial payment ('pay') or debt increase ('add') using exact piastres math.
  Future<void> adjustDebt(
    DebtAccount debt,
    bool isIncrease,
    double delta,
    String note,
  ) async {
    final int? debtId = debt.id;
    final int deltaPiastres = Fmt.toPiastres(delta);
    if (debtId == null || deltaPiastres <= 0) return;

    final int currentPiastres = debt.settled ? 0 : Fmt.toPiastres(debt.amount);
    final int nextPiastres = isIncrease
        ? currentPiastres + deltaPiastres
        : (currentPiastres > deltaPiastres ? currentPiastres - deltaPiastres : 0);

    if (nextPiastres == currentPiastres && !isIncrease) return;

    final double nextBalance = nextPiastres / 100.0;
    final bool nowSettled = nextPiastres == 0;
    final String nowIso = DateTime.now().toIso8601String();

    final Database db = await database;
    await db.transaction((Transaction txn) async {
      await txn.update(
        'debts',
        <String, Object?>{
          'amount': nextBalance,
          'last_cleared': nowSettled ? debt.amount : debt.lastCleared,
          'settled': nowSettled ? 1 : 0,
          'updated_at': nowIso,
        },
        where: 'id = ?',
        whereArgs: <Object?>[debtId],
      );
      await txn.insert('debt_logs', <String, Object?>{
        'debt_id': debtId,
        'kind': isIncrease ? 'add' : (nowSettled ? 'settle' : 'pay'),
        'delta': deltaPiastres / 100.0,
        'balance_after': nextBalance,
        'note': note.trim(),
        'created_at': nowIso,
      });
    });
  }

  /// Atomic full settlement or reopen of a debt account.
  Future<String> toggleSettleFull(DebtAccount debt) async {
    final int? debtId = debt.id;
    if (debtId == null) return '';

    final Database db = await database;
    final String nowIso = DateTime.now().toIso8601String();

    if (!debt.settled && Fmt.toPiastres(debt.amount) > 0) {
      final double cleared = Fmt.roundMoney(debt.amount);
      await db.transaction((Transaction txn) async {
        await txn.update(
          'debts',
          <String, Object?>{
            'amount': 0.0,
            'last_cleared': cleared,
            'settled': 1,
            'updated_at': nowIso,
          },
          where: 'id = ?',
          whereArgs: <Object?>[debtId],
        );
        await txn.insert('debt_logs', <String, Object?>{
          'debt_id': debtId,
          'kind': 'settle',
          'delta': cleared,
          'balance_after': 0.0,
          'note': 'تسوية الرصيد بالكامل',
          'created_at': nowIso,
        });
      });
      return 'تمت تسوية حساب ${debt.person} بالكامل';
    } else {
      final double restored = Fmt.toPiastres(debt.lastCleared) > 0
          ? Fmt.roundMoney(debt.lastCleared)
          : 0.0;
      await db.transaction((Transaction txn) async {
        await txn.update(
          'debts',
          <String, Object?>{
            'amount': restored,
            'settled': 0,
            'updated_at': nowIso,
          },
          where: 'id = ?',
          whereArgs: <Object?>[debtId],
        );
        await txn.insert('debt_logs', <String, Object?>{
          'debt_id': debtId,
          'kind': 'reopen',
          'delta': restored,
          'balance_after': restored,
          'note': 'إعادة فتح الحساب',
          'created_at': nowIso,
        });
      });
      return 'تمت إعادة فتح حساب ${debt.person}';
    }
  }

  /// Atomic deletion of both debt_logs and the parent debt row (safe even for upgraded v1 tables).
  Future<void> deleteDebt(int id) async {
    final Database db = await database;
    await db.transaction((Transaction txn) async {
      await txn.delete('debt_logs', where: 'debt_id = ?', whereArgs: <Object?>[id]);
      await txn.delete('debts', where: 'id = ?', whereArgs: <Object?>[id]);
    });
  }

  Future<String> exportFullBackupJson() async {
    final List<CashTransaction> allTxs = await getAllTransactions();
    final List<DebtAccount> allDebts = await getAllDebts();
    return BackupPayload(transactions: allTxs, debts: allDebts).encode();
  }

  Future<BackupPayload> _readExternalSqlitePayload(String filePath) async {
    final DatabaseFactory factory = _customFactory ?? databaseFactory;
    Database? extDb;
    try {
      extDb = await factory.openDatabase(
        filePath,
        options: OpenDatabaseOptions(readOnly: true),
      );
      final List<Map<String, Object?>> tables = await extDb.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final Set<String> tableNames =
          tables.map((Map<String, Object?> r) => (r['name'] ?? '').toString()).toSet();

      final List<CashTransaction> txs = <CashTransaction>[];
      if (tableNames.contains('transactions')) {
        final List<Map<String, Object?>> rows =
            await extDb.query('transactions', orderBy: 'id ASC');
        for (final Map<String, Object?> r in rows) {
          try {
            txs.add(CashTransaction.fromMap(r));
          } on FormatException {
            // Skip invalid rows
          }
        }
      }

      final Map<int, List<DebtLogEntry>> logsByDebt = <int, List<DebtLogEntry>>{};
      if (tableNames.contains('debt_logs')) {
        final List<Map<String, Object?>> logRows =
            await extDb.query('debt_logs', orderBy: 'id ASC');
        for (final Map<String, Object?> lr in logRows) {
          final DebtLogEntry entry = DebtLogEntry.fromMap(lr);
          if (entry.debtId != null) {
            logsByDebt.putIfAbsent(entry.debtId!, () => <DebtLogEntry>[]).add(entry);
          }
        }
      }

      final List<DebtAccount> debts = <DebtAccount>[];
      if (tableNames.contains('debts')) {
        final List<Map<String, Object?>> debtRows =
            await extDb.query('debts', orderBy: 'id ASC');
        for (final Map<String, Object?> dr in debtRows) {
          final int? id = (dr['id'] as num?)?.toInt();
          final DebtAccount parsed = DebtAccount.fromJsonMap(dr);
          debts.add(
            DebtAccount(
              person: parsed.person,
              amount: parsed.amount,
              lastCleared: parsed.lastCleared,
              direction: parsed.direction,
              note: parsed.note,
              settled: parsed.settled,
              updatedAt: parsed.updatedAt,
              logs: id != null ? (logsByDebt[id] ?? const <DebtLogEntry>[]) : const <DebtLogEntry>[],
            ),
          );
        }
      }

      return BackupPayload(transactions: txs, debts: debts);
    } finally {
      await extDb?.close();
      // Security fix: delete temporary SQLite copy from cacheDir immediately after import
      if (filePath.contains('import_legacy_')) {
        try {
          final File f = File(filePath);
          if (await f.exists()) {
            await f.delete();
          }
        } on Exception {
          // Ignore file deletion OS errors
        }
      }
    }
  }

  /// Applies a BackupPayload atomically inside a single transaction, using piastres-accurate dedup and smart log merging.
  Future<({int addedTx, int addedDebts})> applyPayload(
    BackupPayload payload, {
    required bool replaceAll,
  }) async {
    final Database db = await database;
    int addedTx = 0;
    int addedDebts = 0;

    await db.transaction((Transaction txn) async {
      if (replaceAll) {
        await txn.delete('debt_logs');
        await txn.delete('debts');
        await txn.delete('transactions');
      }

      for (final CashTransaction tx in payload.transactions) {
        if (!replaceAll) {
          final int amtPiastres = Fmt.toPiastres(tx.amount);
          final int profPiastres = Fmt.toPiastres(tx.profit);
          final List<Map<String, Object?>> dup = await txn.rawQuery('''
            SELECT id FROM transactions
            WHERE type = ?
              AND ROUND(amount * 100) = ?
              AND ROUND(profit * 100) = ?
              AND created_at = ?
            LIMIT 1
          ''', <Object?>[
            tx.type.dbValue,
            amtPiastres,
            profPiastres,
            tx.createdAt.toIso8601String(),
          ]);
          if (dup.isNotEmpty) continue;
        }
        await txn.insert('transactions', tx.toMap());
        addedTx++;
      }

      for (final DebtAccount d in payload.debts) {
        final List<Map<String, Object?>> existing = replaceAll
            ? const <Map<String, Object?>>[]
            : await txn.query(
                'debts',
                where: 'person = ? AND direction = ?',
                whereArgs: <Object?>[d.person, d.direction],
                limit: 1,
              );

        if (existing.isEmpty) {
          final int newDebtId = await txn.insert('debts', <String, Object?>{
            'person': d.person,
            'amount': Fmt.roundMoney(d.amount),
            'last_cleared': Fmt.roundMoney(d.lastCleared),
            'direction': d.direction,
            'note': d.note,
            'settled': d.settled ? 1 : 0,
            'updated_at': d.updatedAt.toIso8601String(),
          });

          final List<DebtLogEntry> logsToInsert = d.logs.isNotEmpty
              ? d.logs
              : <DebtLogEntry>[
                  DebtLogEntry(
                    kind: d.settled ? 'settle' : 'init',
                    delta: d.amount,
                    balanceAfter: d.settled ? 0.0 : d.amount,
                    note: d.note,
                    createdAt: d.updatedAt,
                  ),
                ];

          for (final DebtLogEntry ev in logsToInsert) {
            await txn.insert('debt_logs', <String, Object?>{
              'debt_id': newDebtId,
              'kind': ev.kind,
              'delta': Fmt.roundMoney(ev.delta),
              'balance_after': Fmt.roundMoney(ev.balanceAfter),
              'note': ev.note,
              'created_at': ev.createdAt.toIso8601String(),
            });
          }
          addedDebts++;
        } else {
          // Smart Merge: append any missing debt_logs and update balance if incoming record is newer
          final Map<String, Object?> exRow = existing.first;
          final int debtId = (exRow['id'] as num).toInt();
          final DateTime? exUpdated =
              DateTime.tryParse((exRow['updated_at'] ?? '').toString())?.toLocal();

          int insertedLogsForExisting = 0;
          for (final DebtLogEntry ev in d.logs) {
            final List<Map<String, Object?>> logDup = await txn.rawQuery('''
              SELECT id FROM debt_logs
              WHERE debt_id = ?
                AND kind = ?
                AND ROUND(delta * 100) = ?
                AND created_at = ?
              LIMIT 1
            ''', <Object?>[
              debtId,
              ev.kind,
              Fmt.toPiastres(ev.delta),
              ev.createdAt.toIso8601String(),
            ]);
            if (logDup.isEmpty) {
              await txn.insert('debt_logs', <String, Object?>{
                'debt_id': debtId,
                'kind': ev.kind,
                'delta': Fmt.roundMoney(ev.delta),
                'balance_after': Fmt.roundMoney(ev.balanceAfter),
                'note': ev.note,
                'created_at': ev.createdAt.toIso8601String(),
              });
              insertedLogsForExisting++;
            }
          }

          final bool incomingIsNewer =
              exUpdated == null || d.updatedAt.isAfter(exUpdated);
          if (incomingIsNewer || insertedLogsForExisting > 0) {
            await txn.update(
              'debts',
              <String, Object?>{
                if (incomingIsNewer) 'amount': Fmt.roundMoney(d.amount),
                if (incomingIsNewer) 'settled': d.settled ? 1 : 0,
                if (incomingIsNewer) 'updated_at': d.updatedAt.toIso8601String(),
                if ((exRow['note'] ?? '').toString().trim().isEmpty &&
                    d.note.trim().isNotEmpty)
                  'note': d.note.trim(),
              },
              where: 'id = ?',
              whereArgs: <Object?>[debtId],
            );
            if (insertedLogsForExisting > 0) {
              addedDebts++;
            }
          }
        }
      }
    });

    return (addedTx: addedTx, addedDebts: addedDebts);
  }

  Future<({int addedTx, int addedDebts})> restoreBackupJson(
    String rawInput, {
    required bool replaceAll,
    DateTime? fallbackDate,
  }) async {
    const String sqlitePrefix = '__SQLITE_FILE__:';
    if (rawInput.startsWith(sqlitePrefix)) {
      final String filePath = rawInput.substring(sqlitePrefix.length).trim();
      final BackupPayload payload = await _readExternalSqlitePayload(filePath);
      return applyPayload(payload, replaceAll: replaceAll);
    }
    final BackupPayload payload =
        BackupPayload.decode(rawInput, fallbackDate: fallbackDate);
    return applyPayload(payload, replaceAll: replaceAll);
  }
}
