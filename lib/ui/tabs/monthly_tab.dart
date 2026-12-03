import 'package:flutter/material.dart';

import '../../models/cash_transaction.dart';
import '../../utils/formatters.dart';

class MonthlyTab extends StatelessWidget {
  final DateTime selectedMonth;
  final List<DailySummaryRow> rows;
  final ValueChanged<DateTime> onMonthChanged;

  const MonthlyTab({
    super.key,
    required this.selectedMonth,
    required this.rows,
    required this.onMonthChanged,
  });

  @override
  Widget build(BuildContext context) {
    double monthProfit = 0.0;
    double monthVolume = 0.0;
    for (final DailySummaryRow r in rows) {
      monthProfit += r.profitTotal;
      monthVolume += r.totalVolume;
    }

    final String monthTitle =
        '${Fmt.arabicMonths[selectedMonth.month - 1]} ${selectedMonth.year}';

    return ListView(
      padding: const EdgeInsets.all(14),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF0F766E),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded, color: Colors.white),
                    onPressed: () => onMonthChanged(
                      DateTime(selectedMonth.year, selectedMonth.month - 1),
                    ),
                  ),
                  Text(
                    monthTitle,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded, color: Colors.white),
                    onPressed: () => onMonthChanged(
                      DateTime(selectedMonth.year, selectedMonth.month + 1),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'إجمالي ربح الشهر: +${Fmt.money(monthProfit)} ج  |  إجمالي الحركة: ${Fmt.money(monthVolume)} ج',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (rows.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 36),
            child: Center(child: Text('لا توجد معاملات مسجلة في هذا الشهر')),
          )
        else
          ...rows.map((DailySummaryRow r) {
            return Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                title: Text(
                  '${r.dateKey} (${r.txCount} عملية)',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  'إيداع: ${Fmt.money(r.depositTotal)} ج • سحب: ${Fmt.money(r.withdrawTotal)} ج',
                ),
                trailing: Text(
                  '+${Fmt.money(r.profitTotal)} ج',
                  style: const TextStyle(
                    color: Color(0xFF15803D),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}
