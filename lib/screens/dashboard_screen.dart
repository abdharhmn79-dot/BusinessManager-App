import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/contact.dart';
import '../models/debt_transaction.dart';
import '../models/financial_transaction.dart';
import '../providers/debts_provider.dart';
import '../providers/finance_provider.dart';
import '../providers/inventory_provider.dart';
import '../providers/sales_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/monthly_chart.dart';
import '../widgets/summary_card.dart';
import 'contact_form_sheet.dart';
import 'finance_form_sheet.dart';
import 'invoices_history_screen.dart';
import 'pos_screen.dart';
import 'product_form_screen.dart';
import 'settings_screen.dart';

class DashboardScreen extends StatelessWidget {
  final ValueChanged<int> onNavigateTab;

  const DashboardScreen({super.key, required this.onNavigateTab});

  Future<void> _refreshAll(BuildContext context) async {
    await Future.wait([
      context.read<SettingsProvider>().loadSettings(),
      context.read<InventoryProvider>().loadProducts(),
      context.read<SalesProvider>().loadInvoices(),
      context.read<DebtsProvider>().loadContacts(),
      context.read<FinanceProvider>().loadTransactions(),
    ]);
  }

  Future<void> _openQuickDebtModal(BuildContext context) async {
    final debtsProvider = context.read<DebtsProvider>();
    final allContacts = [
      ...debtsProvider.customers,
      ...debtsProvider.suppliers,
    ];

    if (allContacts.isEmpty) {
      final created = await showContactFormSheet(
        context,
        initialType: ContactType.customer,
      );
      if (created != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم إضافة الحساب بنجاح'),
            backgroundColor: AppColors.income,
          ),
        );
      }
      return;
    }

    final currency = context.read<SettingsProvider>().currency;
    Contact selected = allContacts.first;
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    DebtTransactionType txType = DebtTransactionType.debt;
    final formKey = GlobalKey<FormState>();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.border,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'تسجيل حركة دين سريعة',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    SegmentedButton<DebtTransactionType>(
                      segments: const [
                        ButtonSegment(
                          value: DebtTransactionType.debt,
                          label: Text('دين جديد'),
                          icon: Icon(Icons.add_circle_outline_rounded),
                        ),
                        ButtonSegment(
                          value: DebtTransactionType.payment,
                          label: Text('تسديد دفعة'),
                          icon: Icon(Icons.payments_outlined),
                        ),
                      ],
                      selected: {txType},
                      onSelectionChanged: (val) =>
                          setModalState(() => txType = val.first),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<Contact>(
                      initialValue: selected,
                      decoration: const InputDecoration(
                        labelText: 'اختر العميل أو المورد',
                        prefixIcon: Icon(Icons.person_outline_rounded),
                      ),
                      items: allContacts.map((c) {
                        return DropdownMenuItem(
                          value: c,
                          child: Text(
                            '${c.name} (${c.type.label}) - ${AppFormatters.formatMoney(c.balance, currency)}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) setModalState(() => selected = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'المبلغ (${currency.symbol})',
                        prefixIcon: const Icon(Icons.attach_money_rounded),
                      ),
                      validator: (v) {
                        final parsed = double.tryParse(v?.trim() ?? '');
                        if (parsed == null || parsed <= 0) {
                          return 'أدخل مبلغاً صحيحاً أكبر من صفر';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: noteCtrl,
                      decoration: const InputDecoration(
                        labelText: 'ملاحظة / بيان (اختياري)',
                        prefixIcon: Icon(Icons.notes_rounded),
                      ),
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: txType == DebtTransactionType.debt
                            ? AppColors.expense
                            : AppColors.income,
                      ),
                      onPressed: () async {
                        if (!formKey.currentState!.validate()) return;
                        final amount = double.parse(amountCtrl.text.trim());
                        await context.read<DebtsProvider>().addTransaction(
                              contact: selected,
                              type: txType,
                              amount: amount,
                              note: noteCtrl.text.trim(),
                              recordInCashbox:
                                  txType == DebtTransactionType.payment,
                            );
                        if (ctx.mounted) {
                          await context
                              .read<FinanceProvider>()
                              .loadTransactions();
                        }
                        if (ctx.mounted) {
                          Navigator.of(ctx).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                txType == DebtTransactionType.debt
                                    ? 'تم تسجيل الدين بنجاح'
                                    : 'تم تسجيل الدفعة بنجاح',
                              ),
                              backgroundColor: AppColors.income,
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('حفظ الحركة'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final inventory = context.watch<InventoryProvider>();
    final sales = context.watch<SalesProvider>();
    final debts = context.watch<DebtsProvider>();
    final finance = context.watch<FinanceProvider>();
    final currency = settings.currency;

    final netProfit = sales.totalInvoiceProfit +
        finance.totalExtraIncome -
        finance.totalOperatingExpenses;

    final monthlyData = finance.getMonthlyCashFlow(monthsCount: 6);
    final lowStockCount = inventory.lowStockCount;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              settings.businessName,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            Text(
              'لوحة التحكم • ${AppFormatters.formatDate(DateTime.now())}',
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'سجل الفواتير',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const InvoicesHistoryScreen()),
            ),
            icon: const Icon(Icons.receipt_long_rounded),
          ),
          IconButton(
            tooltip: 'الإعدادات والعملة',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _refreshAll(context),
        color: AppColors.primary,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            // Hero Net Profit Banner
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.primary, Color(0xFF2B4CB8)],
                  begin: AlignmentDirectional.topStart,
                  end: AlignmentDirectional.bottomEnd,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.25),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'صافي الأرباح التراكمي',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${currency.flag} ${currency.code}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      AppFormatters.formatMoney(netProfit, currency),
                      style: TextStyle(
                        color: netProfit >= 0
                            ? const Color(0xFF6EE7B7)
                            : const Color(0xFFFCA5A5),
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _HeroMiniStat(
                          label: 'أرباح المبيعات',
                          value: AppFormatters.formatMoney(
                            sales.totalInvoiceProfit,
                            currency,
                          ),
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 28,
                        color: Colors.white24,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: _HeroMiniStat(
                          label: 'المصاريف التشغيلية',
                          value: AppFormatters.formatMoney(
                            finance.totalOperatingExpenses,
                            currency,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            // Quick Actions Section
            const Text(
              'إجراءات سريعة',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _QuickActionButton(
                    icon: Icons.point_of_sale_rounded,
                    label: 'فاتورة بيع',
                    color: AppColors.primary,
                    softColor: AppColors.primarySoft,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const PosScreen()),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _QuickActionButton(
                    icon: Icons.add_box_rounded,
                    label: 'إضافة بضاعة',
                    color: AppColors.income,
                    softColor: AppColors.incomeSoft,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const ProductFormScreen(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _QuickActionButton(
                    icon: Icons.request_quote_rounded,
                    label: 'تسجيل دين',
                    color: AppColors.warning,
                    softColor: AppColors.warningSoft,
                    onTap: () => _openQuickDebtModal(context),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _QuickActionButton(
                    icon: Icons.money_off_csred_rounded,
                    label: 'مصروف جديد',
                    color: AppColors.expense,
                    softColor: AppColors.expenseSoft,
                    onTap: () => showFinanceFormSheet(
                      context,
                      initialType: TransactionType.expense,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 18),

            // Low Stock Alert Banner
            if (lowStockCount > 0) ...[
              Material(
                color: AppColors.warningSoft,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    context.read<InventoryProvider>().toggleOnlyLowStock(true);
                    onNavigateTab(1);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.warning.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: AppColors.warning,
                          size: 24,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'تنبيه: يوجد $lowStockCount أصناف قاربت على النفاد أو نفدت من المخزون',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF92400E),
                            ),
                          ),
                        ),
                        const Text(
                          'عرض',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF92400E),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Summary KPI Grid
            const Text(
              'ملخص النشاط التجاري',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: SummaryCard(
                    title: 'رأس المال بالبضائع',
                    value: AppFormatters.formatMoney(
                      inventory.totalInventoryCostValue,
                      currency,
                    ),
                    subtitle: '${inventory.totalUnits} قطعة متوفرة',
                    icon: Icons.inventory_2_rounded,
                    color: AppColors.primary,
                    softColor: AppColors.primarySoft,
                    onTap: () => onNavigateTab(1),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SummaryCard(
                    title: 'مبيعات اليوم',
                    value: AppFormatters.formatMoney(
                      sales.todaySales,
                      currency,
                    ),
                    subtitle: '${sales.todayInvoices.length} فواتير اليوم',
                    icon: Icons.trending_up_rounded,
                    color: AppColors.income,
                    softColor: AppColors.incomeSoft,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const InvoicesHistoryScreen(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: SummaryCard(
                    title: 'ديون لنا (العملاء)',
                    value: AppFormatters.formatMoney(
                      debts.totalCustomerDebts,
                      currency,
                    ),
                    subtitle:
                        '${debts.customers.where((c) => c.hasBalance).length} عملاء بذمم',
                    icon: Icons.arrow_downward_rounded,
                    color: AppColors.income,
                    softColor: AppColors.incomeSoft,
                    onTap: () => onNavigateTab(2),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SummaryCard(
                    title: 'ديون علينا (الموردين)',
                    value: AppFormatters.formatMoney(
                      debts.totalSupplierDebts,
                      currency,
                    ),
                    subtitle:
                        '${debts.suppliers.where((s) => s.hasBalance).length} موردين مستحقين',
                    icon: Icons.arrow_upward_rounded,
                    color: AppColors.expense,
                    softColor: AppColors.expenseSoft,
                    onTap: () => onNavigateTab(2),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 18),

            // Monthly Income vs Expense Chart
            MonthlyIncomeExpenseChart(
              data: monthlyData,
              currency: currency,
            ),

            const SizedBox(height: 18),

            // Recent Invoices
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'أحدث الفواتير',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const InvoicesHistoryScreen(),
                    ),
                  ),
                  child: const Text('عرض الكل'),
                ),
              ],
            ),
            if (sales.invoices.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Center(
                    child: Text(
                      'لم يتم إصدار أي فواتير بعد',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ),
              )
            else
              ...sales.invoices.take(4).map((inv) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const InvoicesHistoryScreen(),
                        ),
                      ),
                      leading: CircleAvatar(
                        backgroundColor: inv.isCredit
                            ? AppColors.warningSoft
                            : AppColors.incomeSoft,
                        child: Icon(
                          inv.isCredit
                              ? Icons.schedule_rounded
                              : Icons.payments_rounded,
                          color: inv.isCredit
                              ? AppColors.warning
                              : AppColors.income,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        inv.customerName.isNotEmpty
                            ? inv.customerName
                            : inv.invoiceNumber,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        '${inv.invoiceNumber} • ${AppFormatters.formatDate(inv.createdAt)}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            AppFormatters.formatMoney(
                              inv.totalAmount,
                              currency,
                            ),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            inv.paymentType.label,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: inv.isCredit
                                  ? AppColors.warning
                                  : AppColors.income,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _HeroMiniStat extends StatelessWidget {
  final String label;
  final String value;

  const _HeroMiniStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: Colors.white70),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color softColor;
  final VoidCallback onTap;

  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.softColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: softColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(height: 7),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
