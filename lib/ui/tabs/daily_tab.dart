import 'package:flutter/material.dart';

import '../../models/cash_transaction.dart';
import '../../utils/formatters.dart';
import '../widgets/summary_hero_box.dart';

class DailyTab extends StatefulWidget {
  final DateTime selectedDate;
  final List<CashTransaction> transactions;
  final ValueChanged<DateTime> onDateChanged;
  final Future<void> Function(TxType type, double amount, double profit) onAddTransaction;
  final Future<void> Function(CashTransaction tx) onDeleteTransaction;

  const DailyTab({
    super.key,
    required this.selectedDate,
    required this.transactions,
    required this.onDateChanged,
    required this.onAddTransaction,
    required this.onDeleteTransaction,
  });

  @override
  State<DailyTab> createState() => _DailyTabState();
}

class _DailyTabState extends State<DailyTab> {
  final TextEditingController _amtCtrl = TextEditingController();
  final TextEditingController _profCtrl = TextEditingController();
  TxType _selectedType = TxType.deposit;

  @override
  void dispose() {
    _amtCtrl.dispose();
    _profCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final double? amount = Fmt.parseNum(_amtCtrl.text);
    final double profit = _profCtrl.text.trim().isEmpty
        ? 0.0
        : (Fmt.parseNum(_profCtrl.text) ?? -1.0);

    if (amount == null || amount <= 0 || profit < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل مبلغاً صحيحاً أكبر من صفر وربحاً غير سالب')),
      );
      return;
    }

    if (profit > amount) {
      final bool? proceed = await showDialog<bool>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: const Text('تنبيه: الربح أكبر من المبلغ'),
          content: Text(
            'الربح المدخل (${Fmt.money(profit)} ج) أكبر من مبلغ العملية (${Fmt.money(amount)} ج). هل تريد التسجيل على أي حال؟',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('تعديل'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('تأكيد التسجيل'),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) return;
    }

    await widget.onAddTransaction(_selectedType, amount, profit);
    if (!mounted) return;
    _amtCtrl.clear();
    _profCtrl.clear();
  }

  Future<void> _confirmDelete(CashTransaction tx) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('حذف المعاملة؟'),
        content: Text(
          'سيتم حذف عملية ${tx.type.arabicLabel} بقيمة ${Fmt.money(tx.amount)} ج نهائياً.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await widget.onDeleteTransaction(tx);
    }
  }

  @override
  Widget build(BuildContext context) {
    double depSum = 0.0;
    int depCount = 0;
    double wdSum = 0.0;
    int wdCount = 0;
    double profitSum = 0.0;

    for (final CashTransaction tx in widget.transactions) {
      profitSum += tx.profit;
      if (tx.type == TxType.deposit) {
        depSum += tx.amount;
        depCount++;
      } else {
        wdSum += tx.amount;
        wdCount++;
      }
    }
    final double totalVolume = depSum + wdSum;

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
                    tooltip: 'اليوم السابق',
                    onPressed: () => widget.onDateChanged(
                      widget.selectedDate.subtract(const Duration(days: 1)),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      Fmt.fullArabicDate(widget.selectedDate),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15.5,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded, color: Colors.white),
                    tooltip: 'اليوم التالي',
                    onPressed: () => widget.onDateChanged(
                      widget.selectedDate.add(const Duration(days: 1)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: SummaryHeroBox(
                      label: 'ربح اليوم',
                      value: '+${Fmt.money(profitSum)} ج',
                      valueColor: const Color(0xFF86EFAC),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SummaryHeroBox(
                      label: 'حركة الكاش (${widget.transactions.length})',
                      value: '${Fmt.money(totalVolume)} ج',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: SummaryHeroBox(
                      label: 'مجموع الإيداع ($depCount)',
                      value: '${Fmt.money(depSum)} ج',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SummaryHeroBox(
                      label: 'مجموع السحب ($wdCount)',
                      value: '${Fmt.money(wdSum)} ج',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: <Widget>[
              SegmentedButton<TxType>(
                segments: const <ButtonSegment<TxType>>[
                  ButtonSegment<TxType>(
                    value: TxType.deposit,
                    label: Text('إيداع'),
                    icon: Icon(Icons.south_west_rounded),
                  ),
                  ButtonSegment<TxType>(
                    value: TxType.withdraw,
                    label: Text('سحب'),
                    icon: Icon(Icons.north_east_rounded),
                  ),
                ],
                selected: <TxType>{_selectedType},
                onSelectionChanged: (Set<TxType> s) {
                  setState(() => _selectedType = s.first);
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _amtCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'المبلغ (ج)',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _profCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'الربح (ج)',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0F766E),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: _submit,
                  icon: const Icon(Icons.add_circle_outline_rounded),
                  label: const Text('تسجيل العملية'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (widget.transactions.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text(
                'لا توجد معاملات مسجلة في هذا اليوم',
                style: TextStyle(color: Colors.black54),
              ),
            ),
          )
        else
          ...widget.transactions.map((CashTransaction tx) {
            final bool isDep = tx.type == TxType.deposit;
            final Color fg = isDep ? const Color(0xFF15803D) : const Color(0xFF1D4ED8);
            final Color bg = isDep ? const Color(0xFFDCFCE7) : const Color(0xFFDBEAFE);
            return Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: bg,
                  child: Icon(
                    isDep ? Icons.south_west_rounded : Icons.north_east_rounded,
                    color: fg,
                  ),
                ),
                title: Text(
                  '${tx.type.arabicLabel} • ${Fmt.money(tx.amount)} ج',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(Fmt.time12h(tx.createdAt)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (tx.profit > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDCFCE7),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '+${Fmt.money(tx.profit)} ج',
                          style: const TextStyle(
                            color: Color(0xFF15803D),
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                      onPressed: () => _confirmDelete(tx),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}
