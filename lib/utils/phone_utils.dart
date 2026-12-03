import '../models/debt_account.dart';
import 'formatters.dart';

class PhoneUtils {
  PhoneUtils._();

  static final RegExp _egyptMobileRegex = RegExp(
    r'(?:\+20|0020|20|0)(1[0125]\d{8})\b',
  );

  /// Extracts a normalized WhatsApp-ready Egyptian mobile number (e.g. 201012345678) from text/notes.
  static String? extractWhatsAppPhone(String rawText) {
    if (rawText.trim().isEmpty) return null;
    final String normalized = Fmt.normalizeDigits(rawText)
        .replaceAll(RegExp(r'[\s\-\.\(\)\[\]]'), '');
    final RegExpMatch? match = _egyptMobileRegex.firstMatch(normalized);
    if (match == null) return null;
    return '20${match.group(1)}';
  }

  /// Builds a formatted Arabic customer debt statement suitable for WhatsApp and clipboard sharing.
  static String buildDebtStatement(DebtAccount debt) {
    final String dirLabel = debt.direction == 'for_me' ? 'ليا عنده' : 'عليا ليه';
    final StringBuffer sb = StringBuffer()
      ..writeln('📋 *كشف حساب - دفتر الكاش*')
      ..writeln('👤 العميل: ${debt.person} ($dirLabel)');

    if (debt.note.trim().isNotEmpty) {
      sb.writeln('📝 ملاحظة: ${debt.note.trim()}');
    }
    sb.writeln('─────────────');

    if (debt.logs.isNotEmpty) {
      sb.writeln('📌 *سجل الحركات:*');
      for (final DebtLogEntry ev in debt.logs.reversed) {
        final String lbl = DebtLogEntry.kindArabicLabel(ev.kind);
        final String noteSuffix =
            ev.note.trim().isNotEmpty ? ' • (${ev.note.trim()})' : '';
        sb.writeln(
          '• $lbl: ${Fmt.money(ev.delta)} ج ← المتبقي: ${Fmt.money(ev.balanceAfter)} ج$noteSuffix (${Fmt.shortDate(ev.createdAt)})',
        );
      }
      sb.writeln('─────────────');
    }

    if (debt.settled || Fmt.toPiastres(debt.amount) == 0) {
      sb.write('✅ *الحالة: خالص بالكامل (0 ج)*');
    } else {
      sb.write('💰 *الرصيد المتبقي ($dirLabel): ${Fmt.money(debt.amount)} ج*');
    }
    return sb.toString();
  }
}
