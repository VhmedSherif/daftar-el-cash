import 'package:flutter/material.dart';

import '../data/cash_database.dart';
import '../models/cash_transaction.dart';
import '../models/debt_account.dart';
import '../services/native_bridge.dart';
import '../utils/formatters.dart';
import 'tabs/backup_tab.dart';
import 'tabs/daily_tab.dart';
import 'tabs/debts_tab.dart';
import 'tabs/monthly_tab.dart';

class CashHomeScreen extends StatefulWidget {
  final CashDatabase database;
  final NativeBridge nativeBridge;

  const CashHomeScreen({
    super.key,
    required this.database,
    required this.nativeBridge,
  });

  @override
  State<CashHomeScreen> createState() => _CashHomeScreenState();
}

class _CashHomeScreenState extends State<CashHomeScreen> with WidgetsBindingObserver {
  int _tab = 0;
  DateTime _selectedDate = DateTime.now();
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _lastKnownToday = DateTime.now();

  List<CashTransaction> _dailyTx = const <CashTransaction>[];
  List<DailySummaryRow> _monthlyRows = const <DailySummaryRow>[];
  List<DebtAccount> _debts = const <DebtAccount>[];
  int _totalTxCount = 0;
  bool _extractorEnabled = false;
  bool _isConsuming = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshAll();
    _consumePendingExtractedData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Midnight rollover check: advance selectedDate if user was viewing "today" before midnight
      final DateTime now = DateTime.now();
      if (!Fmt.sameDay(now, _lastKnownToday) &&
          Fmt.sameDay(_selectedDate, _lastKnownToday)) {
        _selectedDate = now;
        _selectedMonth = DateTime(now.year, now.month);
      }
      _lastKnownToday = now;

      _consumePendingExtractedData();
      _refreshAll();
    }
  }

  Future<void> _consumePendingExtractedData() async {
    if (_isConsuming) return;
    _isConsuming = true;
    try {
      final String rawFrames = await widget.nativeBridge.readExtractedFrames();
      if (rawFrames.trim().isEmpty || rawFrames.trim() == '[]') return;

      final ({int addedTx, int addedDebts}) stats =
          await widget.database.restoreBackupJson(rawFrames, replaceAll: false);
      await widget.nativeBridge.clearExtractedFrames();
      await _refreshAll();

      if (!mounted) return;
      if (stats.addedTx > 0 || stats.addedDebts > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم سحب ${stats.addedTx} معاملة و ${stats.addedDebts} حساب آجل من النسخة القديمة',
            ),
          ),
        );
      }
    } on Exception catch (e) {
      debugPrint('Failed consuming extracted frames: $e');
    } finally {
      _isConsuming = false;
    }
  }

  Future<void> _refreshAll() async {
    final String dateKey = Fmt.toDateKey(_selectedDate);
    final String monthKey = Fmt.toMonthKey(_selectedMonth);

    final List<CashTransaction> dayTxs = await widget.database.getTxForDate(dateKey);
    final List<DailySummaryRow> monthRows = await widget.database.getMonthly(monthKey);
    final List<DebtAccount> debts = await widget.database.getAllDebts();
    final int txCount = await widget.database.getTransactionCount();
    final bool enabled = await widget.nativeBridge.isExtractorEnabled();

    if (!mounted) return;
    setState(() {
      _dailyTx = dayTxs;
      _monthlyRows = monthRows;
      _debts = debts;
      _totalTxCount = txCount;
      _extractorEnabled = enabled;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F766E),
        foregroundColor: Colors.white,
        title: const Text(
          'دفتر الكاش',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'النسخ الاحتياطي',
            icon: const Icon(Icons.backup_outlined),
            onPressed: () => setState(() => _tab = 3),
          ),
        ],
      ),
      body: IndexedStack(
        index: _tab,
        children: <Widget>[
          DailyTab(
            selectedDate: _selectedDate,
            transactions: _dailyTx,
            onDateChanged: (DateTime next) {
              setState(() => _selectedDate = next);
              _refreshAll();
            },
            onAddTransaction: (TxType type, double amount, double profit) async {
              final DateTime now = DateTime.now();
              final DateTime txTime = Fmt.sameDay(_selectedDate, now)
                  ? now
                  : DateTime(
                      _selectedDate.year,
                      _selectedDate.month,
                      _selectedDate.day,
                      now.hour,
                      now.minute,
                    );
              await widget.database.insertTx(
                CashTransaction.create(
                  type: type,
                  amount: amount,
                  profit: profit,
                  timestamp: txTime,
                ),
              );
              await _refreshAll();
            },
            onDeleteTransaction: (CashTransaction tx) async {
              if (tx.id != null) {
                await widget.database.deleteTx(tx.id!);
                await _refreshAll();
              }
            },
          ),
          DebtsTab(
            debts: _debts,
            nativeBridge: widget.nativeBridge,
            onAddDebt: (String p, double a, String d, String n) async {
              await widget.database.addOrMergeDebt(p, a, d, n);
              await _refreshAll();
            },
            onAdjustDebt: (DebtAccount d, bool inc, double delta, String n) async {
              await widget.database.adjustDebt(d, inc, delta, n);
              await _refreshAll();
            },
            onToggleSettle: (DebtAccount d) async {
              final String msg = await widget.database.toggleSettleFull(d);
              await _refreshAll();
              return msg;
            },
            onDeleteDebt: (DebtAccount d) async {
              if (d.id != null) {
                await widget.database.deleteDebt(d.id!);
                await _refreshAll();
              }
            },
          ),
          MonthlyTab(
            selectedMonth: _selectedMonth,
            rows: _monthlyRows,
            onMonthChanged: (DateTime next) {
              setState(() => _selectedMonth = next);
              _refreshAll();
            },
          ),
          BackupTab(
            database: widget.database,
            nativeBridge: widget.nativeBridge,
            totalTxCount: _totalTxCount,
            totalDebtCount: _debts.length,
            extractorEnabled: _extractorEnabled,
            onRefreshAll: _refreshAll,
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (int i) => setState(() => _tab = i),
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.bolt_rounded),
            label: 'اليومية',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_alt_rounded),
            label: 'الآجل والديون',
          ),
          NavigationDestination(
            icon: Icon(Icons.assessment_rounded),
            label: 'التقرير الشهري',
          ),
          NavigationDestination(
            icon: Icon(Icons.backup_rounded),
            label: 'نسخة احتياطية',
          ),
        ],
      ),
    );
  }
}
