import 'dart:convert';

import '../services/legacy_parser.dart';
import 'cash_transaction.dart';
import 'debt_account.dart';

class BackupPayload {
  final List<CashTransaction> transactions;
  final List<DebtAccount> debts;

  const BackupPayload({
    required this.transactions,
    required this.debts,
  });

  bool get isEmpty => transactions.isEmpty && debts.isEmpty;

  String encode() {
    final Map<String, Object?> root = <String, Object?>{
      'app': 'daftar_el_cash',
      'version': 2,
      'exported_at': DateTime.now().toIso8601String(),
      'transactions': transactions.map((CashTransaction t) => t.toMap()).toList(),
      'debts': debts.map((DebtAccount d) => d.toJsonMap()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(root);
  }

  static BackupPayload decode(String rawInput, {DateTime? fallbackDate}) {
    final String cleaned = rawInput.replaceFirst('﻿', '').trim();
    if (cleaned.isEmpty) {
      throw const FormatException('بيانات النسخة الاحتياطية فارغة');
    }

    if (cleaned.startsWith('{') || cleaned.startsWith('[')) {
      final Object? decoded = jsonDecode(cleaned);

      if (decoded is List) {
        if (decoded.isEmpty) {
          return const BackupPayload(
            transactions: <CashTransaction>[],
            debts: <DebtAccount>[],
          );
        }
        final Object? first = decoded.first;
        if (first is Map && first.containsKey('nodes')) {
          return LegacyParser.decodeParsedFramesList(
            decoded,
            nowOverride: fallbackDate,
          );
        }

        final List<CashTransaction> txs = <CashTransaction>[];
        for (final Object? item in decoded) {
          if (item is Map) {
            txs.add(
              CashTransaction.fromMap(
                item.map((Object? k, Object? v) => MapEntry(k.toString(), v)),
                fallbackDate: fallbackDate,
              ),
            );
          }
        }
        return BackupPayload(transactions: txs, debts: const <DebtAccount>[]);
      }

      if (decoded is Map) {
        final Map<String, Object?> map =
            decoded.map((Object? k, Object? v) => MapEntry(k.toString(), v));
        if (!map.containsKey('transactions') && !map.containsKey('debts')) {
          throw const FormatException('ملف JSON لا يحتوي على مفاتيح transactions أو debts');
        }

        final List<CashTransaction> txs = <CashTransaction>[];
        final Object? rawTxs = map['transactions'];
        if (rawTxs is List) {
          for (final Object? item in rawTxs) {
            if (item is Map) {
              try {
                txs.add(
                  CashTransaction.fromMap(
                    item.map((Object? k, Object? v) => MapEntry(k.toString(), v)),
                    fallbackDate: fallbackDate,
                  ),
                );
              } on FormatException {
                // Skip malformed individual rows safely rather than aborting entire restore
              }
            }
          }
        } else if (rawTxs != null) {
          throw const FormatException('حقل transactions يجب أن يكون قائمة');
        }

        final List<DebtAccount> debts = <DebtAccount>[];
        final Object? rawDebts = map['debts'];
        if (rawDebts is List) {
          for (final Object? item in rawDebts) {
            if (item is Map) {
              try {
                debts.add(
                  DebtAccount.fromJsonMap(
                    item.map((Object? k, Object? v) => MapEntry(k.toString(), v)),
                    fallbackDate: fallbackDate,
                  ),
                );
              } on FormatException {
                // Skip invalid debt row safely
              }
            }
          }
        } else if (rawDebts != null) {
          throw const FormatException('حقل debts يجب أن يكون قائمة');
        }

        return BackupPayload(transactions: txs, debts: debts);
      }

      throw const FormatException('صيغة JSON غير مدعومة');
    }

    return LegacyParser.parseSmartText(cleaned, baseDate: fallbackDate);
  }
}
