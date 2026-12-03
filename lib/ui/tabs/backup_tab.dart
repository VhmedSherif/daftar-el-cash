import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/cash_database.dart';
import '../../services/native_bridge.dart';

class BackupTab extends StatefulWidget {
  final CashDatabase database;
  final NativeBridge nativeBridge;
  final int totalTxCount;
  final int totalDebtCount;
  final bool extractorEnabled;
  final Future<void> Function() onRefreshAll;

  const BackupTab({
    super.key,
    required this.database,
    required this.nativeBridge,
    required this.totalTxCount,
    required this.totalDebtCount,
    required this.extractorEnabled,
    required this.onRefreshAll,
  });

  @override
  State<BackupTab> createState() => _BackupTabState();
}

class _BackupTabState extends State<BackupTab> {
  bool _replaceOnRestore = false;

  Future<bool> _confirmReplaceIfEnabled() async {
    if (!_replaceOnRestore) return true;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('تأكيد استبدال كل البيانات؟'),
        content: const Text(
          'وضع الاستبدال الكامل سيمسح جميع المعاملات والديون الحالية على الجهاز ويستبدلها ببيانات النسخة المستوردة.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('استبدال الكل'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _exportJsonFile() async {
    final String json = await widget.database.exportFullBackupJson();
    final Object? res = await widget.nativeBridge.saveBackupFile(
      fileName: 'daftar_el_cash_backup.json',
      content: json,
    );
    if (!mounted) return;
    if (res == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ النسخة الاحتياطية بنجاح')),
      );
    } else if (res == 'WRITE_ERR') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر كتابة الملف على الجهاز')),
      );
    }
  }

  Future<void> _restoreFromFile() async {
    if (!await _confirmReplaceIfEnabled() || !mounted) return;

    final String? content = await widget.nativeBridge.pickBackupFile();
    if (!mounted || content == null) return;

    if (content == 'FILE_TOO_LARGE') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('حجم الملف يتجاوز الحد الآمن المسموح (25 ميجا)')),
      );
      return;
    }
    if (content == 'READ_ERR') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر قراءة الملف المختار')),
      );
      return;
    }

    try {
      final ({int addedTx, int addedDebts}) stats = await widget.database.restoreBackupJson(
        content,
        replaceAll: _replaceOnRestore,
      );
      await widget.onRefreshAll();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم الاستيراد بنجاح: ${stats.addedTx} معاملة و ${stats.addedDebts} حساب آجل',
          ),
        ),
      );
    } on FormatException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('صيغة الملف غير صالحة: ${e.message}')),
      );
    }
  }

  Future<void> _restoreFromClipboardDialog() async {
    if (!await _confirmReplaceIfEnabled() || !mounted) return;

    final TextEditingController pasteCtrl = TextEditingController();
    try {
      final bool? submitted = await showDialog<bool>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: const Text('استيراد ذكي باللصق'),
          content: TextField(
            controller: pasteCtrl,
            maxLines: 6,
            decoration: const InputDecoration(
              hintText: 'الصق كود JSON أو كشف الحساب المنسوخ هنا...',
              border: OutlineInputBorder(),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('استيراد'),
            ),
          ],
        ),
      );

      if (submitted == true && mounted && pasteCtrl.text.trim().isNotEmpty) {
        final ({int addedTx, int addedDebts}) stats = await widget.database.restoreBackupJson(
          pasteCtrl.text,
          replaceAll: _replaceOnRestore,
        );
        await widget.onRefreshAll();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم الاستيراد: ${stats.addedTx} معاملة و ${stats.addedDebts} حساب آجل',
            ),
          ),
        );
      }
    } on FormatException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تحليل النص: ${e.message}')),
      );
    } finally {
      pasteCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: <Widget>[
        Card(
          elevation: 0,
          color: const Color(0xFFECFDF5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'سحب البيانات التلقائي من النسخة القديمة',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.extractorEnabled
                      ? 'خدمة السحب مفعّلة وجاهزة لنقل الأيام السابقة والديون ثم تتوقف تلقائياً.'
                      : 'فعّل الخدمة لمرة واحدة فقط لسحب معاملات وأرصدة النسخة القديمة تلقائياً.',
                  style: const TextStyle(fontSize: 13.5),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    if (!widget.extractorEnabled) ...<Widget>[
                      FilledButton.tonal(
                        onPressed: widget.nativeBridge.openAppInfoSettings,
                        child: const Text('معلومات التطبيق (للإعدادات المحظورة)'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0F766E)),
                        onPressed: widget.nativeBridge.openAccessibilitySettings,
                        child: const Text('تفعيل خدمة السحب'),
                      ),
                    ] else
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0F766E)),
                        onPressed: () async {
                          final String status =
                              await widget.nativeBridge.launchOldAppAutoExtract(days: 6);
                          if (!context.mounted) return;
                          if (status == 'NOT_FOUND') {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('النسخة القديمة غير مثبتة على هذا الجهاز'),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.auto_mode_rounded),
                        label: const Text('اسحب بيانات النسخة القديمة الآن'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'تصدير نسخة احتياطية (${widget.totalTxCount} معاملة • ${widget.totalDebtCount} حساب)',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0F766E)),
                    onPressed: _exportJsonFile,
                    icon: const Icon(Icons.save_alt_rounded),
                    label: const Text('حفظ النسخة الاحتياطية كملف (.json)'),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final String json = await widget.database.exportFullBackupJson();
                          await widget.nativeBridge.shareText(
                            json,
                            title: 'نسخة دفتر الكاش الاحتياطية',
                          );
                        },
                        icon: const Icon(Icons.share_rounded),
                        label: const Text('مشاركة'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final String json = await widget.database.exportFullBackupJson();
                          await Clipboard.setData(ClipboardData(text: json));
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('تم نسخ النسخة الاحتياطية للحافظة')),
                          );
                        },
                        icon: const Icon(Icons.copy_all_rounded),
                        label: const Text('نسخ الكود'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'استرجاع أو دمج نسخة احتياطية',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('استبدال كل البيانات الحالية بدلاً من الدمج الآمن'),
                  value: _replaceOnRestore,
                  onChanged: (bool val) => setState(() => _replaceOnRestore = val),
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8)),
                    onPressed: _restoreFromFile,
                    icon: const Icon(Icons.upload_file_rounded),
                    label: const Text('استيراد ملف نسخة احتياطية (.json أو .db)'),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _restoreFromClipboardDialog,
                    icon: const Icon(Icons.paste_rounded),
                    label: const Text('استيراد ذكي باللصق من الحافظة'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
