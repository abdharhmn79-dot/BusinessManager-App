import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../database/database_helper.dart';
import '../models/contact.dart';
import '../models/debt_transaction.dart';
import '../providers/debts_provider.dart';
import '../providers/finance_provider.dart';
import '../providers/inventory_provider.dart';
import '../providers/sales_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/app_theme.dart';
import '../utils/export_helper.dart';
import '../utils/formatters.dart';
import '../utils/whatsapp_helper.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/summary_card.dart';

enum _ReportPeriod {
  thisMonth('هذا الشهر'),
  today('اليوم'),
  thisWeek('هذا الأسبوع'),
  thisYear('هذا العام'),
  all('كل الأوقات'),
  custom('فترة مخصصة');

  final String label;
  const _ReportPeriod(this.label);
}

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  _ReportPeriod _period = _ReportPeriod.thisMonth;
  DateTimeRange? _customRange;

  Contact? _selectedContact;
  List<DebtTransaction> _contactTx = [];
  bool _loadingStatement = false;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  DateTimeRange? get _effectiveRange {
    final now = DateTime.now();
    switch (_period) {
      case _ReportPeriod.today:
        final start = DateTime(now.year, now.month, now.day);
        return DateTimeRange(start: start, end: now);
      case _ReportPeriod.thisWeek:
        final todayStart = DateTime(now.year, now.month, now.day);
        final daysSinceSat = (now.weekday + 1) % 7;
        return DateTimeRange(
          start: todayStart.subtract(Duration(days: daysSinceSat)),
          end: now,
        );
      case _ReportPeriod.thisMonth:
        return DateTimeRange(start: DateTime(now.year, now.month, 1), end: now);
      case _ReportPeriod.thisYear:
        return DateTimeRange(start: DateTime(now.year, 1, 1), end: now);
      case _ReportPeriod.custom:
        return _customRange;
      case _ReportPeriod.all:
        return null;
    }
  }

  bool _inRange(DateTime dt, DateTimeRange? range) {
    if (range == null) return true;
    final endInclusive = DateTime(
      range.end.year,
      range.end.month,
      range.end.day,
      23,
      59,
      59,
      999,
    );
    return !dt.isBefore(range.start) && !dt.isAfter(endInclusive);
  }

  String get _periodLabel {
    if (_period == _ReportPeriod.custom && _customRange != null) {
      return '${AppFormatters.formatDate(_customRange!.start)} → ${AppFormatters.formatDate(_customRange!.end)}';
    }
    return _period.label;
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDateRange: _customRange ??
          DateTimeRange(
            start: DateTime(now.year, now.month, 1),
            end: now,
          ),
    );
    if (picked != null) {
      setState(() {
        _period = _ReportPeriod.custom;
        _customRange = picked;
      });
    }
  }

  Future<void> _loadContactStatement(Contact contact) async {
    setState(() {
      _selectedContact = contact;
      _loadingStatement = true;
    });
    final rows = await context.read<DebtsProvider>().getStatement(contact.id!);
    if (mounted) {
      setState(() {
        _contactTx = rows;
        _loadingStatement = false;
      });
    }
  }

  Future<void> _reloadAllProviders() async {
    await Future.wait([
      context.read<SettingsProvider>().loadSettings(),
      context.read<InventoryProvider>().loadProducts(),
      context.read<SalesProvider>().loadInvoices(),
      context.read<DebtsProvider>().loadContacts(),
      context.read<FinanceProvider>().loadTransactions(),
    ]);
    if (_selectedContact != null && mounted) {
      final updated =
          context.read<DebtsProvider>().findContactById(_selectedContact!.id!);
      if (updated != null) {
        await _loadContactStatement(updated);
      } else {
        setState(() {
          _selectedContact = null;
          _contactTx = [];
        });
      }
    }
  }

  void _showSnack(String msg, {Color color = AppColors.income}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: color),
    );
  }

  // ===================== REPORT ACTIONS =====================

  String _buildCurrentProfitLossHtml() {
    final settings = context.read<SettingsProvider>();
    final inventory = context.read<InventoryProvider>();
    final sales = context.read<SalesProvider>();
    final debts = context.read<DebtsProvider>();
    final finance = context.read<FinanceProvider>();
    final range = _effectiveRange;

    final filteredInvoices =
        sales.invoices.where((i) => _inRange(i.createdAt, range)).toList();
    final filteredFin = finance.allTransactions
        .where((t) => _inRange(t.createdAt, range))
        .toList();

    final totalSales =
        filteredInvoices.fold(0.0, (s, i) => s + i.totalAmount);
    final totalCost = filteredInvoices.fold(0.0, (s, i) => s + i.totalCost);
    final grossProfit =
        filteredInvoices.fold(0.0, (s, i) => s + i.totalProfit);
    final extraIncome = filteredFin
        .where((t) =>
            t.isIncome && t.referenceType == 'manual' && t.category != 'رأس مال')
        .fold(0.0, (s, t) => s + t.amount);
    final operatingExpenses = filteredFin
        .where((t) => t.isExpense && t.category != 'سداد مورد')
        .fold(0.0, (s, t) => s + t.amount);
    final netProfit = grossProfit + extraIncome - operatingExpenses;

    final expByCat = <String, double>{};
    for (final t in filteredFin.where((t) => t.isExpense)) {
      expByCat[t.category] = (expByCat[t.category] ?? 0.0) + t.amount;
    }

    return ExportHelper.buildProfitLossReportHtml(
      periodLabel: _periodLabel,
      totalSales: totalSales,
      totalCost: totalCost,
      grossProfit: grossProfit,
      extraIncome: extraIncome,
      operatingExpenses: operatingExpenses,
      netProfit: netProfit,
      inventoryCostValue: inventory.totalInventoryCostValue,
      inventorySellingValue: inventory.totalInventorySellingValue,
      customerDebts: debts.totalCustomerDebts,
      supplierDebts: debts.totalSupplierDebts,
      invoices: filteredInvoices,
      expensesByCategory: expByCat,
      currency: settings.currency,
      businessName: settings.businessName,
      ownerName: settings.ownerName,
      businessPhone: settings.businessPhone,
    );
  }

  Future<void> _previewProfitLossReport() async {
    setState(() => _isBusy = true);
    try {
      final html = _buildCurrentProfitLossHtml();
      final file = await ExportHelper.writeTempReportFile(
        fileName: 'business_report.html',
        content: html,
      );
      final opened = await ExportHelper.openFileInBrowser(file.path);
      _showSnack(
        opened
            ? 'تم فتح التقرير للطباعة أو الحفظ بصيغة PDF'
            : 'تم حفظ التقرير في: ${file.path}',
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _saveProfitLossReport() async {
    setState(() => _isBusy = true);
    try {
      final html = _buildCurrentProfitLossHtml();
      final saved = await ExportHelper.saveTextWithDialog(
        fileName:
            'financial_report_${DateTime.now().millisecondsSinceEpoch}.html',
        content: html,
        extension: 'html',
        dialogTitle: 'حفظ التقرير المالي (HTML قابل للطباعة PDF)',
      );
      _showSnack('تم حفظ التقرير في: $saved');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _exportCsvTable(String kind) async {
    setState(() => _isBusy = true);
    try {
      final inventory = context.read<InventoryProvider>();
      final sales = context.read<SalesProvider>();
      final debts = context.read<DebtsProvider>();
      final finance = context.read<FinanceProvider>();
      final range = _effectiveRange;

      String csv;
      String fileName;
      switch (kind) {
        case 'products':
          csv = ExportHelper.buildProductsCsv(inventory.allProducts);
          fileName = 'products_inventory.csv';
          break;
        case 'invoices':
          final list = sales.invoices
              .where((i) => _inRange(i.createdAt, range))
              .toList();
          csv = ExportHelper.buildInvoicesCsv(list);
          fileName = 'sales_invoices.csv';
          break;
        case 'contacts':
          csv = ExportHelper.buildContactsCsv([
            ...debts.customers,
            ...debts.suppliers,
          ]);
          fileName = 'customers_suppliers.csv';
          break;
        default:
          final list = finance.allTransactions
              .where((t) => _inRange(t.createdAt, range))
              .toList();
          csv = ExportHelper.buildFinancialTransactionsCsv(list);
          fileName = 'financial_transactions.csv';
      }

      final path = await ExportHelper.saveTextWithDialog(
        fileName: fileName,
        content: csv,
        extension: 'csv',
        dialogTitle: 'حفظ ملف Excel CSV',
      );
      _showSnack('تم تصدير $fileName بنجاح: $path');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  // ===================== STATEMENT ACTIONS =====================

  ({
    double opening,
    double totalDebts,
    double totalPayments,
    double closing,
    List<StatementLine> lines,
  }) _computeStatementData() {
    final range = _effectiveRange;
    double opening = 0.0;
    final filtered = <DebtTransaction>[];

    for (final tx in _contactTx) {
      if (range != null && tx.createdAt.isBefore(range.start)) {
        opening += tx.isDebt ? tx.amount : -tx.amount;
      } else if (_inRange(tx.createdAt, range)) {
        filtered.add(tx);
      }
    }

    final lines = ExportHelper.buildStatementLines(
      filtered,
      openingBalance: opening,
    );
    final totalDebts = filtered
        .where((t) => t.isDebt)
        .fold(0.0, (sum, t) => sum + t.amount);
    final totalPayments = filtered
        .where((t) => t.isPayment)
        .fold(0.0, (sum, t) => sum + t.amount);
    final closing = opening + totalDebts - totalPayments;

    return (
      opening: opening,
      totalDebts: totalDebts,
      totalPayments: totalPayments,
      closing: closing,
      lines: lines,
    );
  }

  Future<void> _previewStatementHtml() async {
    final contact = _selectedContact;
    if (contact == null) return;
    setState(() => _isBusy = true);
    try {
      final settings = context.read<SettingsProvider>();
      final data = _computeStatementData();
      final html = ExportHelper.buildAccountStatementHtml(
        contact: contact,
        lines: data.lines,
        openingBalance: data.opening,
        totalDebts: data.totalDebts,
        totalPayments: data.totalPayments,
        closingBalance: data.closing,
        periodLabel: _periodLabel,
        currency: settings.currency,
        businessName: settings.businessName,
        ownerName: settings.ownerName,
        businessPhone: settings.businessPhone,
      );
      final safeName = ExportHelper.sanitizeFileName(contact.name);
      final file = await ExportHelper.writeTempReportFile(
        fileName: 'statement_$safeName.html',
        content: html,
      );
      final opened = await ExportHelper.openFileInBrowser(file.path);
      _showSnack(
        opened
            ? 'تم فتح كشف الحساب للطباعة أو الحفظ بصيغة PDF'
            : 'تم حفظ كشف الحساب في: ${file.path}',
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _exportStatementCsv() async {
    final contact = _selectedContact;
    if (contact == null) return;
    setState(() => _isBusy = true);
    try {
      final currency = context.read<SettingsProvider>().currency;
      final data = _computeStatementData();
      final csv = ExportHelper.buildAccountStatementCsv(
        contact: contact,
        lines: data.lines,
        openingBalance: data.opening,
        closingBalance: data.closing,
        currency: currency,
      );
      final safeName = ExportHelper.sanitizeFileName(contact.name);
      final path = await ExportHelper.saveTextWithDialog(
        fileName: 'statement_$safeName.csv',
        content: csv,
        extension: 'csv',
        dialogTitle: 'حفظ كشف الحساب (Excel CSV)',
      );
      _showSnack('تم حفظ كشف الحساب في: $path');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _copyStatementText() async {
    final contact = _selectedContact;
    if (contact == null) return;
    final settings = context.read<SettingsProvider>();
    final msg = WhatsAppHelper.buildStatementMessage(
      contact: contact,
      transactions: _contactTx,
      currency: settings.currency,
      businessName: settings.businessName,
    );
    await Clipboard.setData(ClipboardData(text: msg));
    _showSnack('تم نسخ كشف الحساب النصي إلى الحافظة');
  }

  // ===================== CROSS-DEVICE SYNC ACTIONS =====================

  Future<void> _exportSyncJson() async {
    setState(() => _isBusy = true);
    try {
      final jsonStr = await DatabaseHelper.instance.exportDatabaseAsJson();
      final now = DateTime.now();
      final stamp =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
      final path = await ExportHelper.saveTextWithDialog(
        fileName: 'business_sync_$stamp.json',
        content: jsonStr,
        extension: 'json',
        dialogTitle: 'حفظ حزمة المزامنة (متوافقة مع الويندوز)',
      );
      _showSnack('تم حفظ حزمة المزامنة JSON في: $path');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _importSyncJson({required bool merge}) async {
    setState(() => _isBusy = true);
    try {
      final file = await ExportHelper.pickBackupFile(allowedExtensions: ['json']);
      if (file == null) return;
      final raw = await file.readAsString();

      if (!merge) {
        if (!mounted) return;
        final confirmed = await showConfirmDialog(
          context,
          title: 'استبدال البيانات بالكامل',
          message:
              'سيتم مسح جميع البيانات الحالية واستبدالها بمحتوى الملف المحدد. هل تريد المتابعة؟',
          confirmLabel: 'استبدال',
        );
        if (!confirmed) return;
        await DatabaseHelper.instance.importDatabaseFromJson(raw);
        await _reloadAllProviders();
        _showSnack('تم استبدال البيانات بنجاح من ملف المزامنة');
      } else {
        final result = await DatabaseHelper.instance.mergeDatabaseFromJson(raw);
        await _reloadAllProviders();
        _showSnack(
          'تم الدمج الذكي: +${result.productsAdded} بضاعة، +${result.contactsAdded} حساب، +${result.invoicesAdded} فاتورة، +${result.debtTransactionsAdded} حركة دين، +${result.financialTransactionsAdded} حركة مالية',
        );
      }
    } catch (e) {
      _showSnack('فشل استيراد الملف: $e', color: AppColors.expense);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _exportSqliteDb() async {
    setState(() => _isBusy = true);
    try {
      final dbPath = await DatabaseHelper.instance.getDatabaseFilePath();
      final bytes = await File(dbPath).readAsBytes();
      final saved = await ExportHelper.saveBytesWithDialog(
        fileName: 'business_manager.db',
        bytes: bytes,
        extension: 'db',
        dialogTitle: 'حفظ قاعدة البيانات SQLite',
      );
      _showSnack('تم تصدير قاعدة البيانات إلى: $saved');
    } catch (e) {
      _showSnack('تعذر التصدير: $e', color: AppColors.expense);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _importSqliteDb() async {
    setState(() => _isBusy = true);
    try {
      final file = await ExportHelper.pickBackupFile(allowedExtensions: ['db']);
      if (file == null || !mounted) return;
      final confirmed = await showConfirmDialog(
        context,
        title: 'استيراد قاعدة بيانات SQLite',
        message:
            'سيتم استبدال قاعدة البيانات الحالية بالملف المحدد (business_manager.db). يُفضل تصدير نسخة احتياطية أولاً.',
        confirmLabel: 'استبدال',
      );
      if (!confirmed) return;
      await DatabaseHelper.instance.replaceDatabaseFile(file);
      await _reloadAllProviders();
      _showSnack('تم استيراد قاعدة البيانات SQLite بنجاح');
    } catch (e) {
      _showSnack('فشل الاستيراد: $e', color: AppColors.expense);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  // ===================== UI BUILD =====================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('التقارير وكشف الحساب ونقل البيانات'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.primary,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.textSecondary,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          tabs: const [
            Tab(icon: Icon(Icons.assessment_outlined), text: 'التقرير المالي'),
            Tab(icon: Icon(Icons.receipt_long_outlined), text: 'كشف حساب'),
            Tab(icon: Icon(Icons.sync_alt_rounded), text: 'نقل البيانات (مزامنة)'),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_isBusy) const LinearProgressIndicator(minHeight: 3),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildFinancialReportTab(),
                _buildAccountStatementTab(),
                _buildSyncHubTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodChips() {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: _ReportPeriod.values.map((period) {
          final isSelected = _period == period;
          return Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: ChoiceChip(
              label: Text(
                period == _ReportPeriod.custom && _customRange != null
                    ? _periodLabel
                    : period.label,
              ),
              selected: isSelected,
              selectedColor: AppColors.primary,
              labelStyle: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isSelected ? Colors.white : AppColors.textSecondary,
              ),
              onSelected: (_) {
                if (period == _ReportPeriod.custom) {
                  _pickCustomRange();
                } else {
                  setState(() => _period = period);
                }
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildFinancialReportTab() {
    final currency = context.watch<SettingsProvider>().currency;
    final inventory = context.watch<InventoryProvider>();
    final sales = context.watch<SalesProvider>();
    final debts = context.watch<DebtsProvider>();
    final finance = context.watch<FinanceProvider>();
    final range = _effectiveRange;

    final filteredInvoices =
        sales.invoices.where((i) => _inRange(i.createdAt, range)).toList();
    final filteredFin = finance.allTransactions
        .where((t) => _inRange(t.createdAt, range))
        .toList();

    final totalSales =
        filteredInvoices.fold(0.0, (s, i) => s + i.totalAmount);
    final totalCost = filteredInvoices.fold(0.0, (s, i) => s + i.totalCost);
    final grossProfit =
        filteredInvoices.fold(0.0, (s, i) => s + i.totalProfit);
    final extraIncome = filteredFin
        .where((t) =>
            t.isIncome && t.referenceType == 'manual' && t.category != 'رأس مال')
        .fold(0.0, (s, t) => s + t.amount);
    final operatingExpenses = filteredFin
        .where((t) => t.isExpense && t.category != 'سداد مورد')
        .fold(0.0, (s, t) => s + t.amount);
    final netProfit = grossProfit + extraIncome - operatingExpenses;

    final expByCat = <String, double>{};
    for (final t in filteredFin.where((t) => t.isExpense)) {
      expByCat[t.category] = (expByCat[t.category] ?? 0.0) + t.amount;
    }

    String fmt(double v) => AppFormatters.formatMoney(v, currency);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _buildPeriodChips(),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: _isBusy ? null : _previewProfitLossReport,
              icon: const Icon(Icons.print_rounded, size: 18),
              label: const Text('معاينة وطباعة PDF'),
            ),
            OutlinedButton.icon(
              onPressed: _isBusy ? null : _saveProfitLossReport,
              icon: const Icon(Icons.save_alt_rounded, size: 18),
              label: const Text('حفظ التقرير (HTML)'),
            ),
            OutlinedButton.icon(
              onPressed: _isBusy ? null : () => _exportCsvTable('invoices'),
              icon: const Icon(Icons.table_chart_outlined, size: 18),
              label: const Text('تصدير الفواتير Excel'),
            ),
          ],
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, constraints) {
            final crossCount = constraints.maxWidth >= 900
                ? 3
                : constraints.maxWidth >= 560
                    ? 2
                    : 1;
            final cardWidth =
                (constraints.maxWidth - (crossCount - 1) * 12) / crossCount;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: cardWidth,
                  child: SummaryCard(
                    title: 'إجمالي المبيعات',
                    value: fmt(totalSales),
                    subtitle: '${filteredInvoices.length} فاتورة',
                    icon: Icons.point_of_sale_rounded,
                    color: AppColors.primary,
                    softColor: AppColors.primarySoft,
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: SummaryCard(
                    title: 'تكلفة البضاعة المباعة',
                    value: fmt(totalCost),
                    subtitle: 'سعر الشراء للمباع',
                    icon: Icons.shopping_bag_outlined,
                    color: AppColors.textSecondary,
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: SummaryCard(
                    title: 'أرباح المبيعات (مجمل)',
                    value: fmt(grossProfit),
                    subtitle: 'إيرادات إضافية: ${fmt(extraIncome)}',
                    icon: Icons.trending_up_rounded,
                    color: AppColors.income,
                    softColor: AppColors.incomeSoft,
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: SummaryCard(
                    title: 'المصاريف التشغيلية',
                    value: fmt(operatingExpenses),
                    subtitle: '${expByCat.length} فئات مصاريف',
                    icon: Icons.money_off_csred_rounded,
                    color: AppColors.expense,
                    softColor: AppColors.expenseSoft,
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: SummaryCard(
                    title: 'صافي الربح النهائي',
                    value: fmt(netProfit),
                    subtitle: _periodLabel,
                    icon: Icons.account_balance_rounded,
                    color: netProfit >= 0 ? AppColors.income : AppColors.expense,
                    softColor: netProfit >= 0
                        ? AppColors.incomeSoft
                        : AppColors.expenseSoft,
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: SummaryCard(
                    title: 'صافي الذمم (لنا - علينا)',
                    value: fmt(
                      debts.totalCustomerDebts - debts.totalSupplierDebts,
                    ),
                    subtitle:
                        'مخزون بالتكلفة: ${fmt(inventory.totalInventoryCostValue)}',
                    icon: Icons.balance_rounded,
                    color: AppColors.primary,
                    softColor: AppColors.primarySoft,
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'توزيع المصاريف خلال الفترة',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                if (expByCat.isEmpty)
                  const Text(
                    'لا توجد مصاريف مسجلة خلال هذه الفترة',
                    style: TextStyle(color: AppColors.textSecondary),
                  )
                else
                  ...expByCat.entries.map((entry) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              entry.key,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            Text(
                              fmt(entry.value),
                              style: const TextStyle(
                                color: AppColors.expense,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      )),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAccountStatementTab() {
    final debts = context.watch<DebtsProvider>();
    final currency = context.watch<SettingsProvider>().currency;
    final allContacts = [...debts.customers, ...debts.suppliers];
    final selected = _selectedContact != null &&
            allContacts.any((c) => c.id == _selectedContact!.id)
        ? allContacts.firstWhere((c) => c.id == _selectedContact!.id)
        : null;

    final data = _computeStatementData();
    String fmt(double v) => AppFormatters.formatMoney(v, currency);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'اختر العميل أو المورد لإنشاء كشف حساب تفصيلي',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<Contact>(
                  initialValue: selected,
                  decoration: const InputDecoration(
                    labelText: 'الحساب (عميل / مورد)',
                    prefixIcon: Icon(Icons.person_search_rounded),
                  ),
                  items: allContacts.map((c) {
                    return DropdownMenuItem(
                      value: c,
                      child: Text(
                        '${c.name} (${c.type.label}) — الرصيد: ${fmt(c.balance)}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (c) {
                    if (c != null) _loadContactStatement(c);
                  },
                ),
                const SizedBox(height: 12),
                _buildPeriodChips(),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (selected == null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                children: const [
                  Icon(
                    Icons.receipt_long_rounded,
                    size: 48,
                    color: AppColors.textMuted,
                  ),
                  SizedBox(height: 10),
                  Text(
                    'اختر حساباً من القائمة أعلاه لعرض كشف الحساب مع الرصيد التراكمي',
                    style: TextStyle(color: AppColors.textSecondary),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          )
        else if (_loadingStatement)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: CircularProgressIndicator(),
            ),
          )
        else ...[
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: _isBusy ? null : _previewStatementHtml,
                icon: const Icon(Icons.print_rounded, size: 18),
                label: const Text('طباعة كشف الحساب / PDF'),
              ),
              OutlinedButton.icon(
                onPressed: _isBusy ? null : _exportStatementCsv,
                icon: const Icon(Icons.table_chart_outlined, size: 18),
                label: const Text('تصدير Excel CSV'),
              ),
              OutlinedButton.icon(
                onPressed: _isBusy ? null : _copyStatementText,
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('نسخ نص الكشف'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: SummaryCard(
                  title: 'الرصيد الافتتاحي',
                  value: fmt(data.opening),
                  icon: Icons.flag_outlined,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SummaryCard(
                  title: 'إجمالي الديون',
                  value: fmt(data.totalDebts),
                  icon: Icons.arrow_upward_rounded,
                  color: AppColors.expense,
                  softColor: AppColors.expenseSoft,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SummaryCard(
                  title: 'إجمالي السداد',
                  value: fmt(data.totalPayments),
                  icon: Icons.arrow_downward_rounded,
                  color: AppColors.income,
                  softColor: AppColors.incomeSoft,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SummaryCard(
                  title: 'الرصيد الختامي',
                  value: fmt(data.closing),
                  icon: Icons.account_balance_wallet_rounded,
                  color: AppColors.primary,
                  softColor: AppColors.primarySoft,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(AppColors.primarySoft),
                columns: const [
                  DataColumn(label: Text('التاريخ والوقت')),
                  DataColumn(label: Text('النوع')),
                  DataColumn(label: Text('البيان')),
                  DataColumn(label: Text('مدين (دين)')),
                  DataColumn(label: Text('دائن (سداد)')),
                  DataColumn(label: Text('الرصيد التراكمي')),
                ],
                rows: data.lines.isEmpty
                    ? const [
                        DataRow(
                          cells: [
                            DataCell(Text('لا توجد حركات')),
                            DataCell(Text('-')),
                            DataCell(Text('-')),
                            DataCell(Text('-')),
                            DataCell(Text('-')),
                            DataCell(Text('-')),
                          ],
                        ),
                      ]
                    : data.lines.map((line) {
                        final tx = line.transaction;
                        return DataRow(
                          cells: [
                            DataCell(
                              Text(AppFormatters.formatDateTime(tx.createdAt)),
                            ),
                            DataCell(
                              Text(
                                tx.invoiceId != null
                                    ? 'فاتورة آجلة'
                                    : tx.type.label,
                              ),
                            ),
                            DataCell(
                              Text(tx.note.isEmpty ? '-' : tx.note),
                            ),
                            DataCell(
                              Text(
                                tx.isDebt ? fmt(tx.amount) : '-',
                                style: TextStyle(
                                  color: tx.isDebt ? AppColors.expense : null,
                                  fontWeight: tx.isDebt ? FontWeight.w700 : null,
                                ),
                              ),
                            ),
                            DataCell(
                              Text(
                                tx.isPayment ? fmt(tx.amount) : '-',
                                style: TextStyle(
                                  color: tx.isPayment ? AppColors.income : null,
                                  fontWeight:
                                      tx.isPayment ? FontWeight.w700 : null,
                                ),
                              ),
                            ),
                            DataCell(
                              Text(
                                fmt(line.runningBalance),
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        );
                      }).toList(),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSyncHubTab() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.sync_rounded, color: AppColors.primary, size: 24),
                  SizedBox(width: 8),
                  Text(
                    'نقل البيانات بسهولة بين الأندرويد والويندوز',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 8),
              Text(
                '1. من هذا التطبيق (أو تطبيق الويندوز): افتح الإعدادات ← تصدير نسخة احتياطية JSON أو ملف SQLite (.db).\n'
                '2. انقل الملف عبر كابل USB أو واتساب أو Google Drive أو الشبكة المحلية.\n'
                '3. من هنا اختر "دمج ذكي" لإضافة السجلات الجديدة فقط بدون حذف البيانات المحلية أو تكرارها، أو "استبدال كامل" لمطابقة الجهاز الآخر 100%.',
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.textPrimary,
                  height: 1.7,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'مزامنة JSON المتوافقة مع الويندوز',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: _isBusy ? null : _exportSyncJson,
                      icon: const Icon(Icons.upload_file_rounded, size: 18),
                      label: const Text('تصدير حزمة JSON'),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.income,
                      ),
                      onPressed:
                          _isBusy ? null : () => _importSyncJson(merge: true),
                      icon: const Icon(Icons.merge_type_rounded, size: 18),
                      label: const Text('استيراد بدمج ذكي (موصى به)'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.expense,
                      ),
                      onPressed:
                          _isBusy ? null : () => _importSyncJson(merge: false),
                      icon: const Icon(Icons.restore_rounded, size: 18),
                      label: const Text('استبدال كامل من JSON'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'ملف قاعدة البيانات المباشر (SQLite .db)',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _isBusy ? null : _exportSqliteDb,
                      icon: const Icon(Icons.storage_rounded, size: 18),
                      label: const Text('تصدير business_manager.db'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _isBusy ? null : _importSqliteDb,
                      icon: const Icon(Icons.folder_open_rounded, size: 18),
                      label: const Text('استيراد ملف .db من الويندوز'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'تصدير جداول Excel (CSV بالعربية UTF-8)',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    OutlinedButton.icon(
                      onPressed:
                          _isBusy ? null : () => _exportCsvTable('products'),
                      icon: const Icon(Icons.inventory_2_outlined, size: 18),
                      label: const Text('تصدير المخزون'),
                    ),
                    OutlinedButton.icon(
                      onPressed:
                          _isBusy ? null : () => _exportCsvTable('invoices'),
                      icon: const Icon(Icons.receipt_long_outlined, size: 18),
                      label: const Text('تصدير الفواتير'),
                    ),
                    OutlinedButton.icon(
                      onPressed:
                          _isBusy ? null : () => _exportCsvTable('contacts'),
                      icon: const Icon(Icons.people_outline_rounded, size: 18),
                      label: const Text('تصدير العملاء والموردين'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _isBusy
                          ? null
                          : () => _exportCsvTable('transactions'),
                      icon: const Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 18,
                      ),
                      label: const Text('تصدير الدخل والمصاريف'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
