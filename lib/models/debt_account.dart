import '../utils/formatters.dart';

class DebtLogEntry {
  final int? id;
  final int? debtId;
  final String kind;
  final double delta;
  final double balanceAfter;
  final String note;
  final DateTime createdAt;

  const DebtLogEntry({
    this.id,
    this.debtId,
    required this.kind,
    required this.delta,
    required this.balanceAfter,
    required this.note,
    required this.createdAt,
  });

  static String kindArabicLabel(String kind) {
    switch (kind) {
      case 'pay':
        return 'سداد جزء';
      case 'add':
        return 'زيادة';
      case 'settle':
        return 'تسوية كاملة';
      case 'reopen':
        return 'إعادة فتح';
      case 'init':
      default:
        return 'رصيد مبدئي';
    }
  }

  Map<String, Object?> toJsonMap() {
    return <String, Object?>{
      'kind': kind,
      'delta': Fmt.roundMoney(delta),
      'balance_after': Fmt.roundMoney(balanceAfter),
      'note': note,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory DebtLogEntry.fromMap(Map<String, Object?> map, {DateTime? fallbackDate}) {
    final String rawKind = (map['kind'] ?? 'init').toString().trim();
    final double delta = _asDouble(map['delta']) ?? 0.0;
    final double balanceAfter =
        _asDouble(map['balance_after'] ?? map['balanceAfter']) ?? 0.0;
    final String note = (map['note'] ?? '').toString();
    final DateTime created = _asDateTime(map['created_at'] ?? map['createdAt']) ??
        (fallbackDate ?? DateTime.now()).toLocal();

    return DebtLogEntry(
      id: _asInt(map['id']),
      debtId: _asInt(map['debt_id']),
      kind: rawKind.isEmpty ? 'init' : rawKind,
      delta: Fmt.roundMoney(delta),
      balanceAfter: Fmt.roundMoney(balanceAfter),
      note: note,
      createdAt: created,
    );
  }

  static double? _asDouble(Object? v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return Fmt.parseNum(v.toString());
  }

  static int? _asInt(Object? v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString().trim());
  }

  static DateTime? _asDateTime(Object? v) {
    if (v == null) return null;
    if (v is int) return DateTime.fromMillisecondsSinceEpoch(v).toLocal();
    return DateTime.tryParse(v.toString().trim())?.toLocal();
  }
}

class DebtAccount {
  final int? id;
  final String person;
  final double amount;
  final double lastCleared;
  final String direction; // 'for_me' | 'on_me'
  final String note;
  final bool settled;
  final DateTime updatedAt;
  final List<DebtLogEntry> logs;

  const DebtAccount({
    this.id,
    required this.person,
    required this.amount,
    this.lastCleared = 0.0,
    required this.direction,
    this.note = '',
    this.settled = false,
    required this.updatedAt,
    this.logs = const <DebtLogEntry>[],
  });

  Map<String, Object?> toJsonMap() {
    return <String, Object?>{
      'person': person,
      'amount': Fmt.roundMoney(amount),
      'last_cleared': Fmt.roundMoney(lastCleared),
      'direction': direction,
      'note': note,
      'settled': settled ? 1 : 0,
      'updated_at': updatedAt.toIso8601String(),
      'logs': logs.map((DebtLogEntry e) => e.toJsonMap()).toList(),
    };
  }

  factory DebtAccount.fromJsonMap(Map<String, Object?> map, {DateTime? fallbackDate}) {
    final String person = (map['person'] ?? map['name'] ?? '').toString().trim();
    if (person.isEmpty) {
      throw const FormatException('Debt record missing person name');
    }

    final String rawDir = (map['direction'] ?? 'for_me').toString().trim();
    final String direction =
        (rawDir == 'on_me' || rawDir.contains('عليا')) ? 'on_me' : 'for_me';

    final double amount = DebtLogEntry._asDouble(map['amount']) ?? 0.0;
    final double lastCleared = DebtLogEntry._asDouble(
          map['last_cleared'] ?? map['lastClearedAmount'] ?? map['originalAmount'],
        ) ??
        0.0;
    final String note = (map['note'] ?? '').toString();
    final Object? rawSettled = map['settled'];
    final bool settled = rawSettled == true ||
        rawSettled == 1 ||
        rawSettled?.toString() == '1' ||
        rawSettled?.toString().toLowerCase() == 'true';

    final DateTime updatedAt = DebtLogEntry._asDateTime(
          map['updated_at'] ?? map['createdAt'],
        ) ??
        (fallbackDate ?? DateTime.now()).toLocal();

    final Object? rawLogs = map['logs'] ?? map['history'];
    final List<DebtLogEntry> parsedLogs = <DebtLogEntry>[];
    if (rawLogs is List) {
      for (final Object? item in rawLogs) {
        if (item is Map) {
          parsedLogs.add(
            DebtLogEntry.fromMap(
              item.map((Object? k, Object? v) => MapEntry(k.toString(), v)),
              fallbackDate: updatedAt,
            ),
          );
        }
      }
    }

    return DebtAccount(
      id: DebtLogEntry._asInt(map['id']),
      person: person,
      amount: Fmt.roundMoney(amount),
      lastCleared: Fmt.roundMoney(lastCleared),
      direction: direction,
      note: note,
      settled: settled,
      updatedAt: updatedAt,
      logs: parsedLogs,
    );
  }
}
