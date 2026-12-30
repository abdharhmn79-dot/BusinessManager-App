import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/invoice.dart';
import '../providers/debts_provider.dart';
import '../providers/finance_provider.dart';
import '../providers/inventory_provider.dart';
import '../providers/sales_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/app_theme.dart';
import '../utils/formatters.dart';
import '../utils/whatsapp_helper.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import 'pos_screen.dart';

class InvoicesHistoryScreen extends StatefulWidget {
  const InvoicesHistoryScreen({super.key});

  @override
  State<InvoicesHistoryScreen> createState() => _InvoicesHistoryScreenState();
}

class _InvoicesHistoryScreenState extends State<InvoicesHistoryScreen> {
  PaymentType? _filterType;

  Future<void> _deleteInvoice(Invoice invoice) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'إلغاء وحذف الفاتورة',
      message:
          'سيتم إرجاع الكميات المباعة إلى المخزون وتحديث ${invoice.isCredit ? "رصيد العميل" : "الصندوق المالي"}. هل تريد المتابعة؟',
      confirmLabel: 'حذف الفاتورة',
    );
    if (!confirmed || !mounted) return;

    await context.read<SalesProvider>().deleteInvoice(invoice);
    if (!mounted) return;
    await Future.wait([
      context.read<InventoryProvider>().loadProducts(),
      context.read<DebtsProvider>().loadContacts(),
      context.read<FinanceProvider>().loadTransactions(),
    ]);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حذف الفاتورة وإرجاع الكميات للمخزون'),
          backgroundColor: AppColors.textPrimary,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final sales = context.watch<SalesProvider>();
    final settings = context.watch<SettingsProvider>();
    final currency = settings.currency;

    final list = _filterType == null
        ? sales.invoices
        : sales.invoices.where((i) => i.paymentType == _filterType).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('سجل الفواتير والمبيعات'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const PosScreen()),
        ),
        icon: const Icon(Icons.point_of_sale_rounded),
        label: const Text('فاتورة جديدة'),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: AppColors.surface,
            child: Row(
              children: [
                ChoiceChip(
                  label: Text('الكل (${sales.invoices.length})'),
                  selected: _filterType == null,
                  selectedColor: AppColors.primary,
                  labelStyle: TextStyle(
                    color: _filterType == null
                        ? Colors.white
                        : AppColors.textSecondary,
                  ),
                  onSelected: (_) => setState(() => _filterType = null),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('نقدي'),
                  selected: _filterType == PaymentType.cash,
                  selectedColor: AppColors.income,
                  labelStyle: TextStyle(
                    color: _filterType == PaymentType.cash
                        ? Colors.white
                        : AppColors.textSecondary,
                  ),
                  onSelected: (_) =>
                      setState(() => _filterType = PaymentType.cash),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('آجل'),
                  selected: _filterType == PaymentType.credit,
                  selectedColor: AppColors.warning,
                  labelStyle: TextStyle(
                    color: _filterType == PaymentType.credit
                        ? Colors.white
                        : AppColors.textSecondary,
                  ),
                  onSelected: (_) =>
                      setState(() => _filterType = PaymentType.credit),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: list.isEmpty
                ? EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'لا توجد فواتير',
                    subtitle: 'اضغط على "فاتورة جديدة" لإنشاء أول عملية بيع',
                    actionLabel: 'إنشاء فاتورة بيع',
                    onAction: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const PosScreen()),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final inv = list[index];
                      return Card(
                        clipBehavior: Clip.antiAlias,
                        child: ExpansionTile(
                          tilePadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 4,
                          ),
                          childrenPadding:
                              const EdgeInsets.fromLTRB(14, 0, 14, 14),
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
                              fontSize: 14.5,
                            ),
                          ),
                          subtitle: Text(
                            '${inv.invoiceNumber}\n${AppFormatters.formatDateTime(inv.createdAt)}',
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
                                  fontSize: 14,
                                  color: AppColors.primary,
                                ),
                              ),
                              Text(
                                'ربح: ${AppFormatters.formatMoney(inv.totalProfit, currency)}',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.income,
                                ),
                              ),
                            ],
                          ),
                          children: [
                            const Divider(height: 12),
                            ...inv.items.map((item) {
                              return Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 3),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${item.productName} (${item.quantity} × ${AppFormatters.formatMoney(item.sellingPrice, currency)})',
                                        style: const TextStyle(fontSize: 12.5),
                                      ),
                                    ),
                                    Text(
                                      AppFormatters.formatMoney(
                                        item.subtotal,
                                        currency,
                                      ),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                            if (inv.discount > 0) ...[
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'الخصم',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.expense,
                                    ),
                                  ),
                                  Text(
                                    '- ${AppFormatters.formatMoney(inv.discount, currency)}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.expense,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () {
                                      final msg =
                                          WhatsAppHelper.buildInvoiceMessage(
                                        invoice: inv,
                                        currency: currency,
                                        businessName: settings.businessName,
                                        businessPhone: settings.businessPhone,
                                      );
                                      WhatsAppHelper.shareText(
                                        msg,
                                        subject: 'فاتورة ${inv.invoiceNumber}',
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.share_rounded,
                                      size: 18,
                                      color: AppColors.income,
                                    ),
                                    label: const Text(
                                      'مشاركة واتساب',
                                      style:
                                          TextStyle(color: AppColors.income),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                IconButton.outlined(
                                  tooltip: 'حذف الفاتورة',
                                  onPressed: () => _deleteInvoice(inv),
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    color: AppColors.expense,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
