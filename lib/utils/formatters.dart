class Fmt {
  Fmt._();

  static const List<String> arabicMonths = <String>[
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  static const List<String> arabicWeekdays = <String>[
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  /// Converts a double amount to integer piastres (1 EGP = 100 piastres) to avoid IEEE-754 drift.
  static int toPiastres(double value) => (value * 100).round();

  /// Normalizes a floating-point monetary amount to 2 decimal places cleanly.
  static double roundMoney(double value) => toPiastres(value) / 100.0;

  /// Formats a monetary value preserving negative signs and stripping trailing .00 when whole.
  static String money(double value) {
    final int piastres = toPiastres(value);
    if (piastres == 0) return '0';

    final String sign = piastres < 0 ? '-' : '';
    final int absPiastres = piastres.abs();
    final int whole = absPiastres ~/ 100;
    final int frac = absPiastres % 100;

    final String formattedWhole = _addThousandsSeparators(whole.toString());
    if (frac == 0) {
      return '$sign$formattedWhole';
    }
    final String fracStr = frac % 10 == 0
        ? (frac ~/ 10).toString()
        : frac.toString().padLeft(2, '0');
    return '$sign$formattedWhole.$fracStr';
  }

  static String _addThousandsSeparators(String digits) {
    final RegExp reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return digits.replaceAllMapped(reg, (Match m) => '${m[1]},');
  }

  /// Normalizes Arabic-Indic (٠-٩) and Extended Arabic-Indic (۰-۹) digits and separators.
  static String normalizeDigits(String input) {
    final StringBuffer buf = StringBuffer();
    for (final int rune in input.runes) {
      if (rune >= 0x0660 && rune <= 0x0669) {
        buf.writeCharCode(0x30 + (rune - 0x0660));
      } else if (rune >= 0x06F0 && rune <= 0x06F9) {
        buf.writeCharCode(0x30 + (rune - 0x06F0));
      } else if (rune == 0x066B) {
        // Arabic decimal separator ٫
        buf.write('.');
      } else if (rune == 0x066C) {
        // Arabic thousands separator ٬ -> strip cleanly
        continue;
      } else {
        buf.writeCharCode(rune);
      }
    }
    return buf.toString();
  }

  /// Parses user-entered or imported numbers supporting Arabic digits, thousands commas, and decimals.
  static double? parseNum(String raw) {
    String s = normalizeDigits(raw).trim();
    if (s.isEmpty) return null;
    s = s.replaceAll(' ', '');

    // Distinguish thousands comma (e.g. 1,250 or 1,250.5) from decimal comma (e.g. 12,5)
    if (s.contains(',') && s.contains('.')) {
      s = s.replaceAll(',', '');
    } else if (s.contains(',')) {
      final List<String> parts = s.split(',');
      if (parts.length == 2 && parts[1].length <= 2) {
        s = '${parts[0]}.${parts[1]}';
      } else {
        s = s.replaceAll(',', '');
      }
    }

    final double? parsed = double.tryParse(s);
    if (parsed == null || parsed.isNaN || parsed.isInfinite) return null;
    return roundMoney(parsed);
  }

  static String toDateKey(DateTime dt) {
    final DateTime local = dt.toLocal();
    final String y = local.year.toString().padLeft(4, '0');
    final String m = local.month.toString().padLeft(2, '0');
    final String d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String toMonthKey(DateTime dt) {
    final DateTime local = dt.toLocal();
    final String y = local.year.toString().padLeft(4, '0');
    final String m = local.month.toString().padLeft(2, '0');
    return '$y-$m';
  }

  static bool sameDay(DateTime a, DateTime b) {
    final DateTime la = a.toLocal();
    final DateTime lb = b.toLocal();
    return la.year == lb.year && la.month == lb.month && la.day == lb.day;
  }

  static String fullArabicDate(DateTime dt) {
    final DateTime local = dt.toLocal();
    final String weekday = arabicWeekdays[local.weekday - 1];
    final String month = arabicMonths[local.month - 1];
    return '$weekday، ${local.day} $month ${local.year}';
  }

  static String shortDate(DateTime dt) {
    final DateTime local = dt.toLocal();
    return '${local.day}/${local.month}/${local.year}';
  }

  static String time12h(DateTime dt) {
    final DateTime local = dt.toLocal();
    final bool isPm = local.hour >= 12;
    int h = local.hour % 12;
    if (h == 0) h = 12;
    final String m = local.minute.toString().padLeft(2, '0');
    return '$h:$m ${isPm ? "م" : "ص"}';
  }
}
