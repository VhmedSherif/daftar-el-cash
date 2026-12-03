import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/debt_account.dart';
import '../../services/native_bridge.dart';
import '../../utils/formatters.dart';
import '../../utils/phone_utils.dart';

class DebtsTab extends StatefulWidget {
  final List<DebtAccount> debts;
  final NativeBridge nativeBridge;
  final Future<void> Function(String person, double amount, String direction, String note) onAddDebt;
  final Future<void> Function(DebtAccount debt, bool isIncrease, double delta, String note) onAdjustDebt;
  final Future<String> Function(DebtAccount debt) onToggleSettle;
  final Future<void> Function(DebtAccount debt) onDeleteDebt;

  const DebtsTab({
    super.key,
    required this.debts,
    required this.nativeBridge,
    required this.onAddDebt,
    required this.onAdjustDebt,
    required this.onToggleSettle,
    required this.onDeleteDebt,
  });

  @override
  State<DebtsTab> createState() => _DebtsTabState();
}

class _DebtsTabState extends State<DebtsTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _personCtrl = TextEditingController();
  final TextEditingController _debtAmtCtrl = TextEditingController();
  final TextEditingController _debtNoteCtrl = TextEditingController();

  String _direction = 'for_me';
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    _personCtrl.dispose();
    _debtAmtCtrl.dispose();
    _debtNoteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitNewDebt() async {
    final String person = _personCtrl.text.trim();
    final double? amount = Fmt.parseNum(_debtAmtCtrl.text);
    if (person.isEmpty || amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل اسم العميل ومبلغاً صحيحاً أكبر من صفر')),
      );
      return;
    }

    await widget.onAddDebt(person, amount, _direction, _debtNoteCtrl.text.trim());
    if (!mounted) return;
    _personCtrl.clear();
    _debtAmtCtrl.clear();
    _debtNoteCtrl.clear();
  }

  Future<void> _openAdjustDialog(DebtAccount debt, {required bool isIncrease}) async {
    final TextEditingController cAmt = TextEditingController();
    final TextEditingController cNote = TextEditingController();
    try {
      final bool? saved = await showDialog<bool>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: Text(isIncrease ? 'زيادة رصيد: ${debt.person}' : 'سداد جزء: ${debt.person}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: cAmt,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'المبلغ (ج)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: cNote,
                decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)'),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      );

      if (saved == true && mounted) {
        final double? delta = Fmt.parseNum(cAmt.text);
        if (delta != null && delta > 0) {
          await widget.onAdjustDebt(debt, isIncrease, delta, cNote.text.trim());
        }
      }
    } finally {
      cAmt.dispose();
      cNote.dispose();
    }
  }

  Future<void> _confirmDeleteDebt(DebtAccount debt) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('حذف حساب العميل؟'),
        content: Text(
          'سيتم حذف حساب "${debt.person}" مع كامل سجل الحركات (${debt.logs.length} حركة) نهائياً.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف نهائي'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await widget.onDeleteDebt(debt);
    }
  }

  Future<void> _shareStatementWhatsApp(DebtAccount debt) async {
    final String statement = PhoneUtils.buildDebtStatement(debt);
    final String? phone = PhoneUtils.extractWhatsAppPhone('${debt.person} ${debt.note}');
    final Uri uri = phone != null
        ? Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(statement)}')
        : Uri.parse('https://wa.me/?text=${Uri.encodeComponent(statement)}');

    try {
      final bool launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        await widget.nativeBridge.shareText(statement, title: 'كشف حساب ${debt.person}');
      }
    } on Exception {
      await widget.nativeBridge.shareText(statement, title: 'كشف حساب ${debt.person}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<DebtAccount> filtered = widget.debts.where((DebtAccount d) {
      if (_query.isEmpty) return true;
      return d.person.toLowerCase().contains(_query) ||
          d.note.toLowerCase().contains(_query);
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(14),
      children: <Widget>[
        TextField(
          controller: _searchCtrl,
          onChanged: (String v) => setState(() => _query = v.trim().toLowerCase()),
          decoration: InputDecoration(
            hintText: 'بحث بالاسم أو الملاحظة أو رقم الهاتف...',
            prefixIcon: const Icon(Icons.search_rounded),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: <Widget>[
              SegmentedButton<String>(
                segments: const <ButtonSegment<String>>[
                  ButtonSegment<String>(value: 'for_me', label: Text('ليا عنده')),
                  ButtonSegment<String>(value: 'on_me', label: Text('عليا ليه')),
                ],
                selected: <String>{_direction},
                onSelectionChanged: (Set<String> s) {
                  setState(() => _direction = s.first);
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _personCtrl,
                      decoration: InputDecoration(
                        labelText: 'اسم العميل',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _debtAmtCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'المبلغ (ج)',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _debtNoteCtrl,
                decoration: InputDecoration(
                  labelText: 'رقم الهاتف أو ملاحظة (اختياري)',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0F766E)),
                  onPressed: _submitNewDebt,
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: const Text('حفظ أو إضافة على حساب العميل'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        ...filtered.map((DebtAccount d) {
          final String dirLabel = d.direction == 'for_me' ? 'ليا عنده' : 'عليا ليه';
          final Color badgeColor =
              d.direction == 'for_me' ? const Color(0xFF15803D) : const Color(0xFFB91C1C);

          return Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          '${d.person} ($dirLabel)',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                      ),
                      Text(
                        d.settled ? '0 ج (خالص)' : '${Fmt.money(d.amount)} ج',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: d.settled ? Colors.grey : badgeColor,
                        ),
                      ),
                    ],
                  ),
                  if (d.note.trim().isNotEmpty) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      d.note,
                      style: const TextStyle(color: Colors.black54, fontSize: 13.5),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: <Widget>[
                      OutlinedButton(
                        onPressed: () => _openAdjustDialog(d, isIncrease: false),
                        child: const Text('سداد جزء'),
                      ),
                      OutlinedButton(
                        onPressed: () => _openAdjustDialog(d, isIncrease: true),
                        child: const Text('زيادة'),
                      ),
                      OutlinedButton(
                        onPressed: () async {
                          final String msg = await widget.onToggleSettle(d);
                          if (!context.mounted || msg.isEmpty) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(msg)),
                          );
                        },
                        child: Text(d.settled ? 'إعادة فتح' : 'تسوية كاملة'),
                      ),
                      IconButton(
                        tooltip: 'نسخ الكشف',
                        icon: const Icon(Icons.copy_rounded, size: 20),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: PhoneUtils.buildDebtStatement(d)),
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('تم نسخ كشف الحساب')),
                          );
                        },
                      ),
                      IconButton(
                        tooltip: 'مشاركة عبر واتساب',
                        icon: const Icon(Icons.share_rounded, color: Color(0xFF15803D), size: 20),
                        onPressed: () => _shareStatementWhatsApp(d),
                      ),
                      IconButton(
                        tooltip: 'حذف الحساب',
                        icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 20),
                        onPressed: () => _confirmDeleteDebt(d),
                      ),
                    ],
                  ),
                  if (d.logs.isNotEmpty)
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text(
                        'سجل الحركات (${d.logs.length})',
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                      ),
                      children: d.logs.map((DebtLogEntry ev) {
                        final String lbl = DebtLogEntry.kindArabicLabel(ev.kind);
                        final String n = ev.note.trim().isNotEmpty ? ' • (${ev.note})' : '';
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              '• $lbl: ${Fmt.money(ev.delta)} ج ← المتبقي: ${Fmt.money(ev.balanceAfter)} ج$n (${Fmt.shortDate(ev.createdAt)})',
                              style: const TextStyle(fontSize: 13, color: Colors.black87),
                            ),
                          ),
                        );
                      }).toList(),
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
