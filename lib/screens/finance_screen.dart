import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/finance_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import 'finance_form_sheet.dart';
import 'settings_screen.dart';

class FinanceScreen extends StatelessWidget {
  const FinanceScreen({super.key});

  IconData _iconForCategory(String category, bool isIncome) {
    switch (category) {
      case 'إيجار':
        return Icons.home_work_outlined;
      case 'رواتب':
        return Icons.badge_outlined;
      case 'كهرباء':
        return Icons.bolt_rounded;
      case 'نقل':
        return Icons.local_shipping_outlined;
      case 'مصاريف شخصية':
        return Icons.person_outline_rounded;
      case 'صيانة':
        return Icons.build_outlined;
      case 'اتصالات وإنترنت':
        return Icons.wifi_rounded;
      case 'سداد مورد':
        return Icons.storefront_outlined;
      case 'مبيعات نقدية':
        return Icons.point_of_sale_rounded;
      case 'تحصيل دين':
        return Icons.payments_outlined;
      case 'رأس مال':
        return Icons.account_balance_outlined;
      default:
        return isIncome
            ? Icons.arrow_downward_rounded
            : Icons.arrow_upward_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final finance = context.watch<FinanceProvider>();
    final currency = context.watch<SettingsProvider>().currency;
    final transactions = finance.filteredTransactions;
    final expensesByCat = finance.filteredExpensesByCategory;

    return Scaffold(
      appBar: AppBar(
        title: const Text('الدخل والمصاريف (الصندوق)'),
        actions: [
          IconButton(
            tooltip: 'الإعدادات',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showFinanceFormSheet(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('حركة جديدة'),
      ),
      body: RefreshIndicator(
        onRefresh: finance.loadTransactions,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
          children: [
            // Date Filter Chips
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: FinanceDateFilter.values.map((filter) {
                  final selected = finance.dateFilter == filter;
                  return Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      label: Text(filter.label),
                      selected: selected,
                      selectedColor: AppColors.primary,
                      labelStyle: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color:
                            selected ? Colors.white : AppColors.textSecondary,
                      ),
                      onSelected: (_) => finance.setDateFilter(filter),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 12),

            // Summary Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  Text(
                    'صافي الصندوق (${finance.dateFilter.label})',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    AppFormatters.formatMoney(finance.filteredNet, currency),
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: finance.filteredNet >= 0
                          ? AppColors.primary
                          : AppColors.expense,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _CashFlowBox(
                          label: 'إجمالي الدخل',
                          value: AppFormatters.formatMoney(
                            finance.filteredIncome,
                            currency,
                          ),
                          color: AppColors.income,
                          softColor: AppColors.incomeSoft,
                          icon: Icons.arrow_downward_rounded,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _CashFlowBox(
                          label: 'إجمالي المصاريف',
                          value: AppFormatters.formatMoney(
                            finance.filteredExpenses,
                            currency,
                          ),
                          color: AppColors.expense,
                          softColor: AppColors.expenseSoft,
                          icon: Icons.arrow_upward_rounded,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Expense Breakdown Bars
            if (expensesByCat.isNotEmpty) ...[
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'توزيع المصاريف حسب الفئة',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...expensesByCat.entries.take(5).map((entry) {
                        final ratio = finance.filteredExpenses > 0
                            ? (entry.value / finance.filteredExpenses)
                                .clamp(0.0, 1.0)
                            : 0.0;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    entry.key,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${AppFormatters.formatMoney(entry.value, currency)} (${(ratio * 100).toStringAsFixed(0)}%)',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.expense,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: ratio,
                                  minHeight: 7,
                                  backgroundColor: AppColors.expenseSoft,
                                  valueColor: const AlwaysStoppedAnimation(
                                    AppColors.expense,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 16),

            // Type Filter Bar
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'سجل الحركات المالية',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SegmentedButton<FinanceTypeFilter>(
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  showSelectedIcon: false,
                  segments: FinanceTypeFilter.values.map((f) {
                    return ButtonSegment(
                      value: f,
                      label: Text(
                        f.label,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    );
                  }).toList(),
                  selected: {finance.typeFilter},
                  onSelectionChanged: (val) => finance.setTypeFilter(val.first),
                ),
              ],
            ),
            const SizedBox(height: 10),

            if (transactions.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: EmptyState(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'لا توجد حركات مالية في هذه الفترة',
                  subtitle: 'سجل مصروفاً أو إيراداً جديداً لمتابعة حركة الصندوق',
                  actionLabel: 'تسجيل حركة',
                  onAction: () => showFinanceFormSheet(context),
                ),
              )
            else
              ...transactions.map((tx) {
                final isIncome = tx.isIncome;
                final color = isIncome ? AppColors.income : AppColors.expense;
                final soft =
                    isIncome ? AppColors.incomeSoft : AppColors.expenseSoft;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: soft,
                        child: Icon(
                          _iconForCategory(tx.category, isIncome),
                          color: color,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        tx.category,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (tx.description.isNotEmpty)
                            Text(
                              tx.description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                          Text(
                            AppFormatters.formatDateTime(tx.createdAt),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${isIncome ? "+" : "-"} ${AppFormatters.formatMoney(tx.amount, currency)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              color: color,
                            ),
                          ),
                          if (tx.referenceType == 'manual' ||
                              tx.referenceType == 'historical')
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: 'حذف',
                              onPressed: () async {
                                final ok = await showConfirmDialog(
                                  context,
                                  title: 'حذف الحركة المالية',
                                  message:
                                      'هل أنت متأكد من حذف هذه الحركة من الصندوق؟',
                                  confirmLabel: 'حذف',
                                );
                                if (ok && context.mounted) {
                                  await context
                                      .read<FinanceProvider>()
                                      .deleteTransaction(tx.id!);
                                }
                              },
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: AppColors.textMuted,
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

class _CashFlowBox extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final Color softColor;
  final IconData icon;

  const _CashFlowBox({
    required this.label,
    required this.value,
    required this.color,
    required this.softColor,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: softColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
