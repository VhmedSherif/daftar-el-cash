import '../utils/formatters.dart';

enum TxType {
  deposit,
  withdraw;

  String get dbValue => name;

  String get arabicLabel => this == TxType.deposit ? 'إيداع' : 'سحب';

  static TxType fromString(String raw) {
    final String v = raw.trim().toLowerCase();
    if (v == 'deposit' || v.contains('إيداع') || v.contains('ايداع')) {
      return TxType.deposit;
    }
    if (v == 'withdraw' || v.contains('سحب')) {
      return TxType.withdraw;
    }
    throw FormatException('Unsupported transaction type: $raw');
  }
}

class CashTransaction {
  final int? id;
  final TxType type;
  final double amount;
  final double profit;
  final String dateKey;
  final String monthKey;
  final DateTime createdAt;

  const CashTransaction({
    this.id,
    required this.type,
    required this.amount,
    required this.profit,
    required this.dateKey,
    required this.monthKey,
    required this.createdAt,
  });

  factory CashTransaction.create({
    required TxType type,
    required double amount,
    required double profit,
    required DateTime timestamp,
  }) {
    final DateTime local = timestamp.toLocal();
    return CashTransaction(
      type: type,
      amount: Fmt.roundMoney(amount),
      profit: Fmt.roundMoney(profit),
      dateKey: Fmt.toDateKey(local),
      monthKey: Fmt.toMonthKey(local),
      createdAt: local,
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) {
    return <String, Object?>{
      if (includeId && id != null) 'id': id,
      'type': type.dbValue,
      'amount': Fmt.roundMoney(amount),
      'profit': Fmt.roundMoney(profit),
      'date_key': dateKey,
      'month_key': monthKey,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory CashTransaction.fromMap(Map<String, Object?> map, {DateTime? fallbackDate}) {
    final Object? rawType = map['type'];
    if (rawType == null) {
      throw const FormatException('Missing transaction type');
    }
    final TxType parsedType = TxType.fromString(rawType.toString());

    final double? parsedAmount = _coerceDouble(map['amount']);
    if (parsedAmount == null || parsedAmount <= 0) {
      throw FormatException('Invalid transaction amount: ${map['amount']}');
    }

    final double parsedProfit = (_coerceDouble(map['profit']) ?? 0.0).clamp(0.0, double.infinity);

    final DateTime parsedCreated = _coerceDateTime(map['created_at']) ??
        _parseDateKeyFallback(map['date_key']?.toString()) ??
        (fallbackDate ?? DateTime.now()).toLocal();

    final String resolvedDateKey = (map['date_key']?.toString().trim().isNotEmpty ?? false)
        ? map['date_key'].toString().trim()
        : Fmt.toDateKey(parsedCreated);

    final String resolvedMonthKey = (map['month_key']?.toString().trim().isNotEmpty ?? false)
        ? map['month_key'].toString().trim()
        : (resolvedDateKey.length >= 7 ? resolvedDateKey.substring(0, 7) : Fmt.toMonthKey(parsedCreated));

    return CashTransaction(
      id: _coerceInt(map['id']),
      type: parsedType,
      amount: Fmt.roundMoney(parsedAmount),
      profit: Fmt.roundMoney(parsedProfit),
      dateKey: resolvedDateKey,
      monthKey: resolvedMonthKey,
      createdAt: parsedCreated,
    );
  }

  static double? _coerceDouble(Object? val) {
    if (val == null) return null;
    if (val is num) return val.toDouble();
    return Fmt.parseNum(val.toString());
  }

  static int? _coerceInt(Object? val) {
    if (val == null) return null;
    if (val is int) return val;
    if (val is num) return val.toInt();
    return int.tryParse(val.toString().trim());
  }

  static DateTime? _coerceDateTime(Object? val) {
    if (val == null) return null;
    if (val is int) {
      return DateTime.fromMillisecondsSinceEpoch(val).toLocal();
    }
    final DateTime? dt = DateTime.tryParse(val.toString().trim());
    return dt?.toLocal();
  }

  static DateTime? _parseDateKeyFallback(String? key) {
    if (key == null || key.trim().isEmpty) return null;
    final DateTime? dt = DateTime.tryParse(key.trim());
    return dt?.toLocal();
  }
}

class DailySummaryRow {
  final String dateKey;
  final int txCount;
  final double depositTotal;
  final double withdrawTotal;
  final double profitTotal;

  const DailySummaryRow({
    required this.dateKey,
    required this.txCount,
    required this.depositTotal,
    required this.withdrawTotal,
    required this.profitTotal,
  });

  double get totalVolume => Fmt.roundMoney(depositTotal + withdrawTotal);
}
