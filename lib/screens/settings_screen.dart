import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../database/database_helper.dart';
import '../models/currency_config.dart';
import '../providers/debts_provider.dart';
import '../providers/finance_provider.dart';
import '../providers/inventory_provider.dart';
import '../providers/sales_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/app_theme.dart';
import '../utils/export_helper.dart';
import '../utils/formatters.dart';
import '../widgets/confirm_dialog.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _businessNameCtrl = TextEditingController();
  final _ownerNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  int _dbSizeBytes = 0;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsProvider>();
    _businessNameCtrl.text = settings.businessName;
    _ownerNameCtrl.text = settings.ownerName;
    _phoneCtrl.text = settings.businessPhone;
    _refreshDbSize();
  }

  @override
  void dispose() {
    _businessNameCtrl.dispose();
    _ownerNameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshDbSize() async {
    final size = await DatabaseHelper.instance.getDatabaseSizeBytes();
    if (mounted) setState(() => _dbSizeBytes = size);
  }

  Future<void> _reloadAllProviders() async {
    await Future.wait([
      context.read<SettingsProvider>().loadSettings(),
      context.read<InventoryProvider>().loadProducts(),
      context.read<SalesProvider>().loadInvoices(),
      context.read<DebtsProvider>().loadContacts(),
      context.read<FinanceProvider>().loadTransactions(),
    ]);
    await _refreshDbSize();
  }

  Future<void> _saveProfile() async {
    await context.read<SettingsProvider>().updateProfile(
          businessName: _businessNameCtrl.text,
          ownerName: _ownerNameCtrl.text,
          businessPhone: _phoneCtrl.text,
        );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حفظ بيانات المشروع'),
          backgroundColor: AppColors.income,
        ),
      );
    }
  }

  Future<void> _exportJsonBackup() async {
    setState(() => _isBusy = true);
    try {
      final jsonStr = await DatabaseHelper.instance.exportDatabaseAsJson();
      final now = DateTime.now();
      final stamp =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
      final saved = await ExportHelper.saveTextWithDialog(
        fileName: 'business_backup_$stamp.json',
        content: jsonStr,
        extension: 'json',
        dialogTitle: 'حفظ النسخة الاحتياطية JSON',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم حفظ النسخة الاحتياطية في: $saved'),
            backgroundColor: AppColors.income,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تعذر تصدير النسخة الاحتياطية: $e'),
            backgroundColor: AppColors.expense,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _exportSqliteBackup() async {
    setState(() => _isBusy = true);
    try {
      final dbPath = await DatabaseHelper.instance.getDatabaseFilePath();
      final bytes = await File(dbPath).readAsBytes();
      final saved = await ExportHelper.saveBytesWithDialog(
        fileName: 'business_manager.db',
        bytes: bytes,
        extension: 'db',
        dialogTitle: 'حفظ ملف قاعدة البيانات SQLite',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم حفظ قاعدة البيانات في: $saved'),
            backgroundColor: AppColors.income,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تعذر تصدير ملف قاعدة البيانات: $e'),
            backgroundColor: AppColors.expense,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _mergeFromJsonFile() async {
    setState(() => _isBusy = true);
    try {
      final file = await ExportHelper.pickBackupFile(allowedExtensions: ['json']);
      if (file == null) return;
      final raw = await file.readAsString();
      final result = await DatabaseHelper.instance.mergeDatabaseFromJson(raw);
      await _reloadAllProviders();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم الدمج الذكي: +${result.productsAdded} بضاعة، +${result.contactsAdded} حساب، +${result.invoicesAdded} فاتورة',
            ),
            backgroundColor: AppColors.income,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('فشل الدمج: $e'),
            backgroundColor: AppColors.expense,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _importSqliteFile() async {
    setState(() => _isBusy = true);
    try {
      final file = await ExportHelper.pickBackupFile(allowedExtensions: ['db']);
      if (file == null || !mounted) return;
      final confirmed = await showConfirmDialog(
        context,
        title: 'استيراد ملف قاعدة البيانات',
        message: 'سيتم استبدال البيانات الحالية بالملف المحدد. هل تريد المتابعة؟',
        confirmLabel: 'استبدال',
      );
      if (!confirmed) return;
      await DatabaseHelper.instance.replaceDatabaseFile(file);
      await _reloadAllProviders();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم استيراد قاعدة البيانات بنجاح'),
            backgroundColor: AppColors.income,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('فشل الاستيراد: $e'),
            backgroundColor: AppColors.expense,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _copyJsonToClipboard() async {
    final jsonStr = await DatabaseHelper.instance.exportDatabaseAsJson();
    await Clipboard.setData(ClipboardData(text: jsonStr));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم نسخ النسخة الاحتياطية JSON إلى الحافظة'),
          backgroundColor: AppColors.income,
        ),
      );
    }
  }

  Future<void> _openRestoreDialog() async {
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'استعادة نسخة احتياطية (JSON)',
          style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'الصق محتوى ملف النسخة الاحتياطية JSON. سيتم استبدال البيانات الحالية بالكامل.',
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              maxLines: 6,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                hintText: '{"app": "business_manager_app", ...}',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () async {
              final raw = ctrl.text.trim();
              if (raw.isEmpty) return;
              try {
                await DatabaseHelper.instance.importDatabaseFromJson(raw);
                if (!mounted) return;
                await _reloadAllProviders();
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (mounted) {
                  final s = context.read<SettingsProvider>();
                  _businessNameCtrl.text = s.businessName;
                  _ownerNameCtrl.text = s.ownerName;
                  _phoneCtrl.text = s.businessPhone;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('تمت استعادة البيانات بنجاح'),
                      backgroundColor: AppColors.income,
                    ),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('فشل الاستعادة: $e'),
                      backgroundColor: AppColors.expense,
                    ),
                  );
                }
              }
            },
            child: const Text('استعادة'),
          ),
        ],
      ),
    );
  }

  Future<void> _loadDemoData() async {
    final inventory = context.read<InventoryProvider>();
    if (inventory.allProducts.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('البيانات التجريبية تُحمّل فقط عند فراغ المخزون'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }
    setState(() => _isBusy = true);
    try {
      await DatabaseHelper.instance.seedDemoData();
      await _reloadAllProviders();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم تحميل البيانات التجريبية بنجاح'),
            backgroundColor: AppColors.income,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _clearAllData() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'مسح جميع البيانات',
      message:
          'سيتم حذف جميع المنتجات والفواتير والعملاء والموردين والحركات المالية نهائياً! يُنصح بأخذ نسخة احتياطية أولاً.',
      confirmLabel: 'مسح نهائي',
    );
    if (!confirmed || !mounted) return;
    await DatabaseHelper.instance.clearAllBusinessData();
    await _reloadAllProviders();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم مسح جميع بيانات النشاط'),
          backgroundColor: AppColors.textPrimary,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('الإعدادات والنسخ الاحتياطي'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          // Currency Switcher
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.currency_exchange_rounded,
                          color: AppColors.primary),
                      SizedBox(width: 8),
                      Text(
                        'عملة التطبيق',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 2.3,
                    children: CurrencyConfig.supported.map((c) {
                      final isSelected = settings.currency.code == c.code;
                      return Material(
                        color: isSelected
                            ? AppColors.primarySoft
                            : AppColors.background,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => settings.setCurrency(c.code),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected
                                    ? AppColors.primary
                                    : AppColors.border,
                                width: isSelected ? 1.8 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Text(c.flag,
                                    style: const TextStyle(fontSize: 20)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        c.code,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          color: isSelected
                                              ? AppColors.primary
                                              : AppColors.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        c.name,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          color: AppColors.textSecondary,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                if (isSelected)
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    color: AppColors.primary,
                                    size: 18,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // Business Profile
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.storefront_rounded, color: AppColors.primary),
                      SizedBox(width: 8),
                      Text(
                        'بيانات المتجر / النشاط',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'تظهر هذه البيانات في الفواتير وكشوف الحساب المشاركة عبر واتساب.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _businessNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم المتجر / المشروع',
                      prefixIcon: Icon(Icons.business_outlined),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _ownerNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم المالك (اختياري)',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      labelText: 'رقم هاتف المتجر (اختياري)',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: _saveProfile,
                    icon: const Icon(Icons.save_rounded),
                    label: const Text('حفظ البيانات'),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // Backup & Export
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.backup_rounded, color: AppColors.primary),
                          SizedBox(width: 8),
                          Text(
                            'النسخ الاحتياطي المحلي',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          AppFormatters.formatFileSize(_dbSizeBytes),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(
                      backgroundColor: AppColors.incomeSoft,
                      child: Icon(
                        Icons.file_upload_outlined,
                        color: AppColors.income,
                      ),
                    ),
                    title: const Text(
                      'تصدير نسخة احتياطية (JSON)',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: const Text(
                      'مشاركة أو حفظ كامل البيانات بصيغة قابلة للاستعادة',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    onTap: _isBusy ? null : _exportJsonBackup,
                  ),
                  const Divider(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(
                      backgroundColor: AppColors.primarySoft,
                      child: Icon(
                        Icons.storage_rounded,
                        color: AppColors.primary,
                      ),
                    ),
                    title: const Text(
                      'تصدير ملف قاعدة البيانات (.db)',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: const Text(
                      'مشاركة ملف SQLite الأصلي للحفظ الخارجي',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    onTap: _isBusy ? null : _exportSqliteBackup,
                  ),
                  const Divider(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(
                      backgroundColor: AppColors.incomeSoft,
                      child: Icon(
                        Icons.merge_type_rounded,
                        color: AppColors.income,
                      ),
                    ),
                    title: const Text(
                      'دمج ذكي من ملف JSON (الأندرويد ↔ الويندوز)',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: const Text(
                      'يضيف السجلات الجديدة فقط بدون حذف البيانات المحلية أو تكرارها',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    onTap: _isBusy ? null : _mergeFromJsonFile,
                  ),
                  const Divider(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(
                      backgroundColor: AppColors.primarySoft,
                      child: Icon(
                        Icons.folder_open_rounded,
                        color: AppColors.primary,
                      ),
                    ),
                    title: const Text(
                      'استيراد ملف قاعدة بيانات (.db)',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: const Text(
                      'استبدال قاعدة البيانات الحالية بملف منسوخ من الويندوز',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    onTap: _isBusy ? null : _importSqliteFile,
                  ),
                  const Divider(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(
                      backgroundColor: AppColors.warningSoft,
                      child: Icon(
                        Icons.copy_rounded,
                        color: AppColors.warning,
                      ),
                    ),
                    title: const Text(
                      'نسخ البيانات JSON إلى الحافظة',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    onTap: _isBusy ? null : _copyJsonToClipboard,
                  ),
                  const Divider(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(
                      backgroundColor: AppColors.primarySoft,
                      child: Icon(
                        Icons.restore_rounded,
                        color: AppColors.primary,
                      ),
                    ),
                    title: const Text(
                      'استعادة من نسخة JSON',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    onTap: _isBusy ? null : _openRestoreDialog,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // Tools & Danger Zone
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'إدارة البيانات',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _isBusy ? null : _loadDemoData,
                    icon: const Icon(Icons.auto_fix_high_rounded),
                    label: const Text('تحميل بيانات تجريبية للاختبار'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.expense,
                      side: BorderSide(
                        color: AppColors.expense.withValues(alpha: 0.45),
                      ),
                    ),
                    onPressed: _isBusy ? null : _clearAllData,
                    icon: const Icon(Icons.delete_forever_rounded),
                    label: const Text('مسح جميع بيانات النشاط'),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),
          const Center(
            child: Text(
              'إدارة المشاريع التجارية والمخزون والديون • الإصدار 1.0.0\nيعمل 100% بدون إنترنت (SQLite)',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.textMuted,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
