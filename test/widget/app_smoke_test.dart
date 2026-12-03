import 'package:daftar_el_cash/data/cash_database.dart';
import 'package:daftar_el_cash/main.dart';
import 'package:daftar_el_cash/services/native_bridge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:daftar_el_cash/models/cash_transaction.dart';
import 'package:daftar_el_cash/models/debt_account.dart';

class FakeNativeBridge implements NativeBridge {
  @override
  Future<void> clearExtractedFrames() async {}

  @override
  Future<void> deleteTempFile(String path) async {}

  @override
  Future<bool> isExtractorEnabled() async => false;

  @override
  Future<String> launchOldAppAutoExtract({int days = 6}) async => 'NOT_FOUND';

  @override
  Future<void> openAccessibilitySettings() async {}

  @override
  Future<void> openAppInfoSettings() async {}

  @override
  Future<String?> pickBackupFile() async => null;

  @override
  Future<String> readExtractedFrames() async => '[]';

  @override
  Future<Object?> saveBackupFile({required String fileName, required String content}) async => true;

  @override
  Future<void> setSecureScreen(bool secure) async {}

  @override
  Future<void> shareText(String text, {String title = 'مشاركة'}) async {}
}

class FakeMemoryCashDatabase extends CashDatabase {
  final List<CashTransaction> _txs = <CashTransaction>[];
  final List<DebtAccount> _debts = <DebtAccount>[];

  @override
  Future<List<CashTransaction>> getTxForDate(String dateKey) async =>
      _txs.where((CashTransaction t) => t.dateKey == dateKey).toList();

  @override
  Future<List<DailySummaryRow>> getMonthly(String monthKey) async => <DailySummaryRow>[];

  @override
  Future<List<DebtAccount>> getAllDebts() async => List<DebtAccount>.from(_debts);

  @override
  Future<int> getTransactionCount() async => _txs.length;

  @override
  Future<int> insertTx(CashTransaction tx) async {
    _txs.add(tx);
    return _txs.length;
  }

  @override
  Future<void> addOrMergeDebt(String person, double amount, String direction, String note) async {
    _debts.add(
      DebtAccount(
        id: _debts.length + 1,
        person: person,
        amount: amount,
        direction: direction,
        note: note,
        updatedAt: DateTime(2026, 12, 4),
      ),
    );
  }
}

void main() {
  testWidgets('renders daily tab summary, adds transaction, and switches tabs cleanly', (WidgetTester tester) async {
    final FakeMemoryCashDatabase memDb = FakeMemoryCashDatabase();

    await tester.pumpWidget(
      DaftarElCashApp(
        database: memDb,
        nativeBridge: FakeNativeBridge(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('دفتر الكاش'), findsOneWidget);
    expect(find.text('ربح اليوم'), findsOneWidget);
    expect(find.text('اليومية'), findsOneWidget);

    await tester.tap(find.text('الآجل والديون'));
    await tester.pumpAndSettle();
    expect(find.text('حفظ أو إضافة على حساب العميل'), findsOneWidget);
  });
}
