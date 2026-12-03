import 'package:daftar_el_cash/models/debt_account.dart';
import 'package:daftar_el_cash/utils/formatters.dart';
import 'package:daftar_el_cash/utils/phone_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Fmt financial formatting & parsing', () {
    test('preserves negative signs and formats whole vs fractional amounts', () {
      expect(Fmt.money(0), '0');
      expect(Fmt.money(-0.0001), '0');
      expect(Fmt.money(1250), '1,250');
      expect(Fmt.money(1250.5), '1,250.5');
      expect(Fmt.money(1250.75), '1,250.75');
      expect(Fmt.money(-340.25), '-340.25');
      expect(Fmt.money(0.1 + 0.2), '0.3');
    });

    test('parses Arabic-Indic digits, thousands separator ٬, and decimal ٫', () {
      expect(Fmt.parseNum('١٬٢٥٠٫٥٠'), 1250.5);
      expect(Fmt.parseNum('٢٥٠٠'), 2500.0);
      expect(Fmt.parseNum('1,500.25'), 1500.25);
      expect(Fmt.parseNum('12,5'), 12.5);
      expect(Fmt.parseNum('abc'), isNull);
    });
  });

  group('PhoneUtils WhatsApp extraction & statement builder', () {
    test('extracts Egyptian numbers in local, +20, 0020, 20, and Arabic formats', () {
      expect(PhoneUtils.extractWhatsAppPhone('01012345678'), '201012345678');
      expect(PhoneUtils.extractWhatsAppPhone('+20 111-222-3344'), '201112223344');
      expect(PhoneUtils.extractWhatsAppPhone('00201234567890'), '201234567890');
      expect(PhoneUtils.extractWhatsAppPhone('201555666777'), '201555666777');
      expect(PhoneUtils.extractWhatsAppPhone('فودافون (٠١٠٩٨٧٦٥٤٣٢)'), '201098765432');
      expect(PhoneUtils.extractWhatsAppPhone('بدون رقم هاتف'), isNull);
    });

    test('builds formatted Arabic customer statement', () {
      final DebtAccount debt = DebtAccount(
        person: 'أحمد محمود',
        amount: 350,
        direction: 'for_me',
        note: '01012345678',
        updatedAt: DateTime(2026, 12, 3, 14),
        logs: <DebtLogEntry>[
          DebtLogEntry(
            kind: 'pay',
            delta: 150,
            balanceAfter: 350,
            note: 'دفعة كاش',
            createdAt: DateTime(2026, 12, 3, 14),
          ),
          DebtLogEntry(
            kind: 'init',
            delta: 500,
            balanceAfter: 500,
            note: '',
            createdAt: DateTime(2026, 12, 1, 12),
          ),
        ],
      );

      final String text = PhoneUtils.buildDebtStatement(debt);
      expect(text, contains('أحمد محمود (ليا عنده)'));
      expect(text, contains('سداد جزء: 150 ج ← المتبقي: 350 ج'));
      expect(text, contains('الرصيد المتبقي (ليا عنده): 350 ج'));
    });
  });
}
