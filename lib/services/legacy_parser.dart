import 'dart:convert';
import 'dart:math' as math;

import '../models/backup_payload.dart';
import '../models/cash_transaction.dart';
import '../models/debt_account.dart';
import '../utils/formatters.dart';

class _ScreenNode {
  final String text;
  final int x;
  final int y;
  final int top;
  final int bot;

  const _ScreenNode({
    required this.text,
    required this.x,
    required this.y,
    required this.top,
    required this.bot,
  });
}

class LegacyParser {
  LegacyParser._();

  static const Map<String, int> _monthLookup = <String, int>{
    'يناير': 1,
    'فبراير': 2,
    'مارس': 3,
    'أبريل': 4,
    'ابريل': 4,
    'مايو': 5,
    'يونيو': 6,
    'يوليو': 7,
    'أغسطس': 8,
    'اغسطس': 8,
    'سبتمبر': 9,
    'أكتوبر': 10,
    'اكتوبر': 10,
    'نوفمبر': 11,
    'ديسمبر': 12,
  };

  /// Decodes raw JSON string of AccessibilityService frames in a single JSON parse pass.
  static BackupPayload decodeExtractedFrames(
    String rawFramesJson, {
    DateTime? nowOverride,
  }) {
    final Object? parsed = jsonDecode(rawFramesJson);
    if (parsed is! List) {
      return const BackupPayload(
        transactions: <CashTransaction>[],
        debts: <DebtAccount>[],
      );
    }
    return decodeParsedFramesList(parsed, nowOverride: nowOverride);
  }

  /// Parses an already-decoded List of Accessibility frames without re-decoding JSON.
  static BackupPayload decodeParsedFramesList(
    List<Object?> framesList, {
    DateTime? nowOverride,
  }) {
    final DateTime fallbackNow = (nowOverride ?? DateTime.now()).toLocal();
    DateTime activeDate = DateTime(fallbackNow.year, fallbackNow.month, fallbackNow.day, 12);

    final Map<String, int> txMaxCountBySig = <String, int>{};
    final Map<String, CashTransaction> txTemplateBySig = <String, CashTransaction>{};
    final Map<String, DebtAccount> mergedDebts = <String, DebtAccount>{};

    final RegExp txRegex = RegExp(r'^(إيداع|ايداع|سحب)\s*[•·\-]?\s*([\d,.]+)\s*ج');
    final RegExp profitRegex = RegExp(r'^\+\s*([\d,.]+)\s*ج');
    final RegExp timeRegex = RegExp(r'^(\d{1,2}):(\d{2})\s*(ص|م)$');
    final RegExp custRe = RegExp(r'^(.+?)\s*\(\s*(ليا عنده|عليا ليه)\s*\)$');
    final RegExp remRe = RegExp(r'(?:المتبقي|الرصيد)?\s*:?\s*([\d,.]+)\s*ج');
    final RegExp logRe = RegExp(
      r'^([^:•]+):\s*([\d,.]+)\s*ج?\s*←\s*[^:]+:\s*([\d,.]+)\s*ج?(.*)$',
    );
    final RegExp noteInLogRe = RegExp(r'•\s*\(([^)]+)\)');

    for (final Object? frameObj in framesList) {
      if (frameObj is! Map) continue;
      final Object? rawNodes = frameObj['nodes'];
      if (rawNodes is! List) continue;

      final Set<String> seenNodeKeys = <String>{};
      final List<_ScreenNode> nodes = <_ScreenNode>[];
      int bottomCutoff = 99999;

      for (final Object? n in rawNodes) {
        if (n is! Map) continue;
        final String rawT = (n['t'] ?? '').toString().trim();
        if (rawT.isEmpty) continue;
        final String normT = Fmt.normalizeDigits(rawT);
        final int x = (n['x'] is num) ? (n['x'] as num).toInt() : 0;
        final int y = (n['y'] is num) ? (n['y'] as num).toInt() : 0;
        final int top = (n['top'] is num) ? (n['top'] as num).toInt() : y;
        final int bot = (n['bot'] is num) ? (n['bot'] as num).toInt() : y;

        final String dedupKey = '$normT|${x ~/ 16}|${y ~/ 16}';
        if (!seenNodeKeys.add(dedupKey)) continue;

        if (y > 400 &&
            (normT == 'اليومية' ||
                normT == 'الآجل والديون' ||
                normT == 'التقرير الشهري' ||
                normT == 'نسخة احتياطية')) {
          bottomCutoff = math.min(bottomCutoff, top - 8);
        }

        nodes.add(_ScreenNode(text: normT, x: x, y: y, top: top, bot: bot));
      }

      nodes.sort((_ScreenNode a, _ScreenNode b) {
        if ((a.y - b.y).abs() < 26) {
          return b.x.compareTo(a.x); // RTL order on same horizontal line
        }
        return a.y.compareTo(b.y);
      });

      // 1. Check day header in this frame
      for (final _ScreenNode n in nodes) {
        if (n.y >= bottomCutoff) continue;
        final DateTime? headerDate = _tryParseArabicDayHeader(n.text, fallbackNow);
        if (headerDate != null) {
          activeDate = headerDate;
          break;
        }
      }

      // 2. Extract daily transactions visible in this frame
      final Map<String, int> frameTxCounts = <String, int>{};
      for (final _ScreenNode n in nodes) {
        if (n.y >= bottomCutoff) continue;
        final RegExpMatch? m = txRegex.firstMatch(n.text);
        if (m == null) continue;

        final TxType type = TxType.fromString(m.group(1)!);
        final double? amount = Fmt.parseNum(m.group(2)!);
        if (amount == null || amount <= 0) continue;

        double profit = 0.0;
        DateTime txTime = activeDate;

        for (final _ScreenNode near in nodes) {
          if (near.y >= bottomCutoff || (near.y - n.y).abs() > 90) continue;
          final RegExpMatch? pm = profitRegex.firstMatch(near.text);
          if (pm != null) {
            profit = Fmt.parseNum(pm.group(1)!) ?? 0.0;
          }
          final RegExpMatch? tm = timeRegex.firstMatch(near.text);
          if (tm != null) {
            int hour = int.tryParse(tm.group(1)!) ?? 12;
            final int minute = int.tryParse(tm.group(2)!) ?? 0;
            final String amPm = tm.group(3)!;
            if (amPm == 'م' && hour < 12) hour += 12;
            if (amPm == 'ص' && hour == 12) hour = 0;
            txTime = DateTime(activeDate.year, activeDate.month, activeDate.day, hour, minute);
          }
        }

        final CashTransaction tx = CashTransaction.create(
          type: type,
          amount: amount,
          profit: profit,
          timestamp: txTime,
        );
        final String sig =
            '${tx.dateKey}|${tx.type.dbValue}|${Fmt.toPiastres(tx.amount)}|${Fmt.toPiastres(tx.profit)}|${txTime.hour}:${txTime.minute}';
        final int countInFrame = (frameTxCounts[sig] ?? 0) + 1;
        frameTxCounts[sig] = countInFrame;
        if (countInFrame > (txMaxCountBySig[sig] ?? 0)) {
          txMaxCountBySig[sig] = countInFrame;
          txTemplateBySig[sig] = tx;
        }
      }

      // 3. Extract customer debt cards visible in this frame
      final List<({_ScreenNode node, String person, String dir})> anchors =
          <({_ScreenNode node, String person, String dir})>[];
      for (final _ScreenNode n in nodes) {
        if (n.y >= bottomCutoff) continue;
        final RegExpMatch? cm = custRe.firstMatch(n.text);
        if (cm != null) {
          final String person = cm.group(1)!.trim();
          final String dir = cm.group(2)!.contains('عليا') ? 'on_me' : 'for_me';
          anchors.add((node: n, person: person, dir: dir));
        }
      }

      for (int i = 0; i < anchors.length; i++) {
        final ({_ScreenNode node, String person, String dir}) anc = anchors[i];
        final int minY = anc.node.top - 28;
        final int maxY = (i + 1 < anchors.length)
            ? anchors[i + 1].node.top - 10
            : bottomCutoff;

        double amount = 0.0;
        bool settled = false;
        String cardNote = '';
        final List<DebtLogEntry> cardLogs = <DebtLogEntry>[];

        for (final _ScreenNode item in nodes) {
          if (item.y < minY || item.y >= maxY || item == anc.node) continue;
          final String line = item.text.replaceFirst(RegExp(r'^[•·\-]\s*'), '').trim();

          if (line.contains('←')) {
            final RegExpMatch? lm = logRe.firstMatch(line);
            if (lm != null) {
              final String kind = _mapArabicKind(lm.group(1)!);
              final double delta = Fmt.parseNum(lm.group(2)!) ?? 0.0;
              final double balAfter = Fmt.parseNum(lm.group(3)!) ?? 0.0;
              final String tail = lm.group(4) ?? '';
              final String logNote = noteInLogRe.firstMatch(tail)?.group(1)?.trim() ?? '';
              final DateTime logDate = _parseShortDateOrFallback(tail, fallbackNow);
              cardLogs.add(
                DebtLogEntry(
                  kind: kind,
                  delta: delta,
                  balanceAfter: balAfter,
                  note: logNote,
                  createdAt: logDate,
                ),
              );
            }
          } else {
            if (line.contains('خالص') || (line.contains('0 ج') && line.contains('تسوية'))) {
              settled = true;
              amount = 0.0;
            } else {
              final RegExpMatch? rm = remRe.firstMatch(line);
              if (rm != null) {
                amount = Fmt.parseNum(rm.group(1)!) ?? amount;
              } else if (cardNote.isEmpty &&
                  !line.contains('سداد') &&
                  !line.contains('زيادة') &&
                  !line.contains('الحركات')) {
                cardNote = line;
              }
            }
          }
        }

        final String debtKey = '${anc.person}|${anc.dir}';
        final DebtAccount candidate = DebtAccount(
          person: anc.person,
          amount: settled ? 0.0 : amount,
          direction: anc.dir,
          note: cardNote,
          settled: settled,
          updatedAt: fallbackNow,
          logs: cardLogs,
        );

        final DebtAccount? existing = mergedDebts[debtKey];
        if (existing == null || candidate.logs.length > existing.logs.length) {
          mergedDebts[debtKey] = DebtAccount(
            person: candidate.person,
            amount: candidate.amount > 0 || candidate.settled
                ? candidate.amount
                : (existing?.amount ?? 0.0),
            direction: candidate.direction,
            note: candidate.note.isNotEmpty ? candidate.note : (existing?.note ?? ''),
            settled: candidate.settled || (existing?.settled ?? false),
            updatedAt: fallbackNow,
            logs: candidate.logs.isNotEmpty ? candidate.logs : (existing?.logs ?? <DebtLogEntry>[]),
          );
        }
      }
    }

    final List<CashTransaction> outTxs = <CashTransaction>[];
    txMaxCountBySig.forEach((String sig, int count) {
      final CashTransaction? tpl = txTemplateBySig[sig];
      if (tpl != null) {
        for (int i = 0; i < count; i++) {
          outTxs.add(tpl);
        }
      }
    });

    return BackupPayload(
      transactions: outTxs,
      debts: mergedDebts.values.toList(),
    );
  }

  /// Smart plain-text importer for pasted WhatsApp statements and OCR text blocks.
  static BackupPayload parseSmartText(String rawText, {DateTime? baseDate}) {
    final DateTime fallback = (baseDate ?? DateTime.now()).toLocal();
    final String normalized = Fmt.normalizeDigits(rawText);
    final List<String> lines = normalized
        .split(RegExp(r'\r?\n'))
        .map((String l) => l.trim())
        .where((String l) => l.isNotEmpty)
        .toList();

    final List<CashTransaction> txs = <CashTransaction>[];
    final Map<String, DebtAccount> debts = <String, DebtAccount>{};

    final RegExp txLineRe = RegExp(
      r'^(إيداع|ايداع|سحب)\s*[•·:\-]?\s*([\d,.]+)\s*ج?(?:.*?\+\s*([\d,.]+))?',
    );
    final RegExp statementPersonRe = RegExp(
      r'(?:العميل\s*:?\s*)?([^()\n]+?)\s*\(\s*(ليا عنده|عليا ليه)\s*\)',
    );
    final RegExp balanceLineRe = RegExp(
      r'الرصيد المتبقي[^:]*:\s*([\d,.]+)\s*ج',
    );

    String? currentPerson;
    String currentDir = 'for_me';
    String currentNote = '';
    double currentBalance = 0.0;
    bool currentSettled = false;
    final List<DebtLogEntry> currentLogs = <DebtLogEntry>[];

    void flushDebt() {
      final String? p = currentPerson;
      if (p == null || p.isEmpty) return;
      debts['$p|$currentDir'] = DebtAccount(
        person: p,
        amount: currentSettled ? 0.0 : currentBalance,
        direction: currentDir,
        note: currentNote,
        settled: currentSettled,
        updatedAt: fallback,
        logs: List<DebtLogEntry>.from(currentLogs),
      );
      currentPerson = null;
      currentNote = '';
      currentBalance = 0.0;
      currentSettled = false;
      currentLogs.clear();
    }

    for (final String line in lines) {
      final String clean = line.replaceAll('*', '').trim();

      final RegExpMatch? pm = statementPersonRe.firstMatch(clean);
      if (pm != null && !clean.contains('الرصيد المتبقي')) {
        flushDebt();
        currentPerson = pm.group(1)!.replaceFirst(RegExp(r'^👤\s*'), '').trim();
        currentDir = pm.group(2)!.contains('عليا') ? 'on_me' : 'for_me';
        continue;
      }

      if (currentPerson != null) {
        if (clean.contains('ملاحظة:')) {
          currentNote = clean.split('ملاحظة:').last.trim();
          continue;
        }
        if (clean.contains('خالص بالكامل')) {
          currentSettled = true;
          currentBalance = 0.0;
          continue;
        }
        final RegExpMatch? bm = balanceLineRe.firstMatch(clean);
        if (bm != null) {
          currentBalance = Fmt.parseNum(bm.group(1)!) ?? 0.0;
          continue;
        }
      }

      final RegExpMatch? tm = txLineRe.firstMatch(clean);
      if (tm != null) {
        final TxType type = TxType.fromString(tm.group(1)!);
        final double? amt = Fmt.parseNum(tm.group(2)!);
        final double prof = tm.group(3) != null ? (Fmt.parseNum(tm.group(3)!) ?? 0.0) : 0.0;
        if (amt != null && amt > 0) {
          txs.add(
            CashTransaction.create(
              type: type,
              amount: amt,
              profit: prof,
              timestamp: fallback,
            ),
          );
        }
      }
    }
    flushDebt();

    return BackupPayload(
      transactions: txs,
      debts: debts.values.toList(),
    );
  }

  static String _mapArabicKind(String label) {
    if (label.contains('سداد')) return 'pay';
    if (label.contains('زيادة')) return 'add';
    if (label.contains('تسوية')) return 'settle';
    if (label.contains('فتح')) return 'reopen';
    return 'init';
  }

  static DateTime? _tryParseArabicDayHeader(String text, DateTime fallback) {
    for (final MapEntry<String, int> entry in _monthLookup.entries) {
      if (text.contains(entry.key)) {
        final RegExpMatch? dm = RegExp('(\\d{1,2})\\s+${entry.key}(?:\\s+(\\d{4}))?')
            .firstMatch(text);
        if (dm != null) {
          final int day = int.tryParse(dm.group(1)!) ?? fallback.day;
          final int year = dm.group(2) != null
              ? (int.tryParse(dm.group(2)!) ?? fallback.year)
              : fallback.year;
          return DateTime(year, entry.value, day, 12);
        }
      }
    }
    final RegExpMatch? slash = RegExp(r'(\d{1,2})/(\d{1,2})/(\d{4})').firstMatch(text);
    if (slash != null) {
      final int d = int.tryParse(slash.group(1)!) ?? fallback.day;
      final int m = int.tryParse(slash.group(2)!) ?? fallback.month;
      final int y = int.tryParse(slash.group(3)!) ?? fallback.year;
      return DateTime(y, m, d, 12);
    }
    return null;
  }

  static DateTime _parseShortDateOrFallback(String tail, DateTime fallback) {
    final RegExpMatch? m = RegExp(r'(\d{1,2})/(\d{1,2})/(\d{4})').firstMatch(tail);
    if (m != null) {
      final int day = int.tryParse(m.group(1)!) ?? fallback.day;
      final int month = int.tryParse(m.group(2)!) ?? fallback.month;
      final int year = int.tryParse(m.group(3)!) ?? fallback.year;
      return DateTime(year, month, day, 12);
    }
    return fallback;
  }
}
