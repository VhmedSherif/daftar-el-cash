import 'dart:convert';

import 'package:daftar_el_cash/models/backup_payload.dart';
import 'package:daftar_el_cash/models/cash_transaction.dart';
import 'package:daftar_el_cash/models/debt_account.dart';
import 'package:daftar_el_cash/services/legacy_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BackupPayload encode/decode & resilience', () {
    test('round-trips transactions and debts with logs cleanly', () {
      final DateTime dt = DateTime(2026, 12, 3, 15, 30);
      final BackupPayload original = BackupPayload(
        transactions: <CashTransaction>[
          CashTransaction.create(
            type: TxType.deposit,
            amount: 1200,
            profit: 15,
            timestamp: dt,
          ),
        ],
        debts: <DebtAccount>[
          DebtAccount(
            person: 'محمد علي',
            amount: 400,
            direction: 'on_me',
            note: 'بضاعة',
            updatedAt: dt,
            logs: <DebtLogEntry>[
              DebtLogEntry(
                kind: 'init',
                delta: 400,
                balanceAfter: 400,
                note: 'بضاعة',
                createdAt: dt,
              ),
            ],
          ),
        ],
      );

      final String jsonStr = original.encode();
      final BackupPayload restored = BackupPayload.decode(jsonStr);

      expect(restored.transactions.length, 1);
      expect(restored.transactions.first.amount, 1200);
      expect(restored.transactions.first.profit, 15);
      expect(restored.debts.length, 1);
      expect(restored.debts.first.person, 'محمد علي');
      expect(restored.debts.first.direction, 'on_me');
      expect(restored.debts.first.logs.length, 1);
    });

    test('coerces stringified numbers in JSON without throwing TypeError', () {
      final String externalJson = jsonEncode(<String, Object?>{
        'transactions': <Object?>[
          <String, Object?>{
            'type': 'deposit',
            'amount': '500.50',
            'profit': '5',
            'created_at': 1764760000000,
          },
        ],
        'debts': <Object?>[],
      });

      final BackupPayload decoded = BackupPayload.decode(externalJson);
      expect(decoded.transactions.length, 1);
      expect(decoded.transactions.first.amount, 500.5);
      expect(decoded.transactions.first.profit, 5.0);
    });
  });

  group('LegacyParser Accessibility frames & smart text', () {
    test('extracts daily transactions and customer debt logs from frames JSON', () {
      final String frames = jsonEncode(<Object?>[
        <String, Object?>{
          'ts': 1000,
          'nodes': <Object?>[
            <String, Object?>{'t': 'الخميس، 3 ديسمبر 2026', 'x': 500, 'y': 150, 'top': 130, 'bot': 170},
            <String, Object?>{'t': 'إيداع • 850 ج', 'x': 700, 'y': 300, 'top': 280, 'bot': 320},
            <String, Object?>{'t': '+10 ج', 'x': 200, 'y': 300, 'top': 280, 'bot': 320},
            <String, Object?>{'t': '2:15 م', 'x': 680, 'y': 340, 'top': 325, 'bot': 355},
          ],
        },
        <String, Object?>{
          'ts': 2000,
          'nodes': <Object?>[
            <String, Object?>{'t': 'سامح فوزي (ليا عنده)', 'x': 700, 'y': 240, 'top': 220, 'bot': 260},
            <String, Object?>{'t': 'المتبقي: 600 ج', 'x': 220, 'y': 245, 'top': 225, 'bot': 265},
            <String, Object?>{
              't': '• سداد جزء: 200 ج ← المتبقي: 600 ج • (نقدي) (3/12/2026)',
              'x': 500,
              'y': 310,
              'top': 295,
              'bot': 330,
            },
          ],
        },
      ]);

      final BackupPayload payload = LegacyParser.decodeExtractedFrames(frames);
      expect(payload.transactions.length, 1);
      expect(payload.transactions.first.amount, 850);
      expect(payload.transactions.first.profit, 10);
      expect(payload.debts.length, 1);
      expect(payload.debts.first.person, 'سامح فوزي');
      expect(payload.debts.first.amount, 600);
      expect(payload.debts.first.logs.first.kind, 'pay');
      expect(payload.debts.first.logs.first.note, 'نقدي');
    });
  });
}
