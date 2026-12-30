import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/contact.dart';
import '../models/debt_transaction.dart';
import '../providers/debts_provider.dart';
import '../providers/finance_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/app_theme.dart';
import '../utils/export_helper.dart';
import '../utils/formatters.dart';
import '../utils/whatsapp_helper.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import 'contact_form_sheet.dart';

class ContactStatementScreen extends StatefulWidget {
  final int contactId;

  const ContactStatementScreen({super.key, required this.contactId});

  @override
  State<ContactStatementScreen> createState() => _ContactStatementScreenState();
}

class _ContactStatementScreenState extends State<ContactStatementScreen> {
  List<DebtTransaction> _transactions = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadStatement();
  }

  Future<void> _loadStatement() async {
    setState(() => _isLoading = true);
    final rows =
        await context.read<DebtsProvider>().getStatement(widget.contactId);
    if (mounted) {
      setState(() {
        _transactions = rows;
        _isLoading = false;
      });
    }
  }

  Future<void> _openTransactionSheet(
    Contact contact,
    DebtTransactionType type,
  ) async {
    final formKey = GlobalKey<FormState>();
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    DateTime selectedDate = DateTime.now();
    bool recordInCashbox = type == DebtTransactionType.payment;
    final currency = context.read<SettingsProvider>().currency;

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
                14,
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
                    Text(
                      type == DebtTransactionType.debt
                          ? 'إضافة دين جديد - ${contact.name}'
                          : 'تسديد دفعة - ${contact.name}',
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'المبلغ (${currency.symbol}) *',
                        prefixIcon: const Icon(Icons.attach_money_rounded),
                        suffixIcon: type == DebtTransactionType.payment &&
                                contact.balance > 0
                            ? TextButton(
                                onPressed: () {
                                  amountCtrl.text = contact.balance ==
                                          contact.balance.roundToDouble()
                                      ? contact.balance.toInt().toString()
                                      : contact.balance.toStringAsFixed(2);
                                },
                                child: const Text('سداد كامل'),
                              )
                            : null,
                      ),
                      validator: (v) {
                        final n = double.tryParse(v?.trim() ?? '');
                        if (n == null || n <= 0) {
                          return 'أدخل مبلغاً صحيحاً أكبر من صفر';
                        }
                        if (type == DebtTransactionType.payment &&
                            n > contact.balance + 0.01) {
                          return 'المبلغ أكبر من الرصيد الحالي (${AppFormatters.formatMoney(contact.balance, currency)})';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: noteCtrl,
                      decoration: const InputDecoration(
                        labelText: 'البيان / ملاحظة (اختياري)',
                        prefixIcon: Icon(Icons.notes_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final pickedDate = await showDatePicker(
                          context: ctx,
                          initialDate: selectedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (pickedDate == null || !ctx.mounted) return;
                        final pickedTime = await showTimePicker(
                          context: ctx,
                          initialTime: TimeOfDay.fromDateTime(selectedDate),
                        );
                        setModalState(() {
                          selectedDate = DateTime(
                            pickedDate.year,
                            pickedDate.month,
                            pickedDate.day,
                            pickedTime?.hour ?? selectedDate.hour,
                            pickedTime?.minute ?? selectedDate.minute,
                          );
                        });
                      },
                      icon: const Icon(Icons.event_rounded, size: 18),
                      label: Text(
                        'التاريخ والوقت: ${AppFormatters.formatDateTime(selectedDate)}',
                      ),
                    ),
                    if (type == DebtTransactionType.payment) ...[
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: recordInCashbox,
                        onChanged: (v) =>
                            setModalState(() => recordInCashbox = v),
                        title: const Text(
                          'تسجيل الدفعة في الصندوق المالي',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          contact.isCustomer
                              ? 'تُضاف كدخل (تحصيل دين)'
                              : 'تُخصم كمصروف (سداد مورد)',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: type == DebtTransactionType.debt
                            ? AppColors.expense
                            : AppColors.income,
                      ),
                      onPressed: () async {
                        if (!formKey.currentState!.validate()) return;
                        final amount = double.parse(amountCtrl.text.trim());
                        await context.read<DebtsProvider>().addTransaction(
                              contact: contact,
                              type: type,
                              amount: amount,
                              note: noteCtrl.text.trim(),
                              date: selectedDate,
                              recordInCashbox: recordInCashbox,
                            );
                        if (!mounted) return;
                        await context
                            .read<FinanceProvider>()
                            .loadTransactions();
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        await _loadStatement();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                type == DebtTransactionType.debt
                                    ? 'تم تسجيل الدين بنجاح'
                                    : 'تم تسجيل الدفعة وتحديث الرصيد',
                              ),
                              backgroundColor: AppColors.income,
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.check_rounded),
                      label: Text(
                        type == DebtTransactionType.debt
                            ? 'حفظ الدين'
                            : 'تأكيد السداد',
                      ),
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

  Future<void> _sendWhatsAppReminder(Contact contact) async {
    final settings = context.read<SettingsProvider>();
    final msg = WhatsAppHelper.buildDebtReminderMessage(
      contact: contact,
      currency: settings.currency,
      businessName: settings.businessName,
    );
    final launched = await WhatsAppHelper.openWhatsAppChat(
      phone: contact.phone,
      message: msg,
    );
    if (!launched && mounted) {
      await WhatsAppHelper.shareText(msg);
    }
  }

  Future<void> _shareStatement(Contact contact) async {
    final settings = context.read<SettingsProvider>();
    final msg = WhatsAppHelper.buildStatementMessage(
      contact: contact,
      transactions: _transactions,
      currency: settings.currency,
      businessName: settings.businessName,
    );
    await WhatsAppHelper.shareText(msg, subject: 'كشف حساب ${contact.name}');
  }

  Future<void> _printStatement(Contact contact) async {
    final settings = context.read<SettingsProvider>();
    final lines = ExportHelper.buildStatementLines(_transactions);
    final totalDebts = _transactions
        .where((t) => t.isDebt)
        .fold(0.0, (sum, t) => sum + t.amount);
    final totalPayments = _transactions
        .where((t) => t.isPayment)
        .fold(0.0, (sum, t) => sum + t.amount);

    final html = ExportHelper.buildAccountStatementHtml(
      contact: contact,
      lines: lines,
      openingBalance: 0.0,
      totalDebts: totalDebts,
      totalPayments: totalPayments,
      closingBalance: contact.balance,
      periodLabel: 'جميع الحركات',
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
    await ExportHelper.openFileInBrowser(file.path);
  }

  Future<void> _exportStatementCsv(Contact contact) async {
    final currency = context.read<SettingsProvider>().currency;
    final lines = ExportHelper.buildStatementLines(_transactions);
    final csv = ExportHelper.buildAccountStatementCsv(
      contact: contact,
      lines: lines,
      openingBalance: 0.0,
      closingBalance: contact.balance,
      currency: currency,
    );
    final safeName = ExportHelper.sanitizeFileName(contact.name);
    final saved = await ExportHelper.saveTextWithDialog(
      fileName: 'statement_$safeName.csv',
      content: csv,
      extension: 'csv',
      dialogTitle: 'حفظ كشف الحساب (Excel CSV)',
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم حفظ كشف الحساب في: $saved'),
          backgroundColor: AppColors.income,
        ),
      );
    }
  }

  Future<void> _deleteTransaction(DebtTransaction tx) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'حذف الحركة',
      message: 'هل تريد حذف هذه الحركة وإعادة احتساب رصيد الحساب؟',
      confirmLabel: 'حذف',
    );
    if (!confirmed || !mounted) return;
    await context.read<DebtsProvider>().deleteTransaction(tx);
    if (!mounted) return;
    await context.read<FinanceProvider>().loadTransactions();
    await _loadStatement();
  }

  Future<void> _deleteContact(Contact contact) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'حذف الحساب',
      message:
          'سيتم حذف "${contact.name}" وجميع حركات كشف الحساب المرتبطة به نهائياً. هل أنت متأكد؟',
      confirmLabel: 'حذف نهائي',
    );
    if (!confirmed || !mounted) return;
    await context.read<DebtsProvider>().deleteContact(contact.id!);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final debts = context.watch<DebtsProvider>();
    final currency = context.watch<SettingsProvider>().currency;
    final contact = debts.findContactById(widget.contactId);

    if (contact == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('كشف حساب')),
        body: const Center(child: Text('الحساب غير موجود')),
      );
    }

    final totalDebts = _transactions
        .where((t) => t.isDebt)
        .fold(0.0, (sum, t) => sum + t.amount);
    final totalPayments = _transactions
        .where((t) => t.isPayment)
        .fold(0.0, (sum, t) => sum + t.amount);

    return Scaffold(
      appBar: AppBar(
        title: Text('كشف حساب: ${contact.name}'),
        actions: [
          IconButton(
            tooltip: 'تعديل البيانات',
            onPressed: () => showContactFormSheet(
              context,
              existing: contact,
              initialType: contact.type,
            ),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'حذف الحساب',
            onPressed: () => _deleteContact(contact),
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: AppColors.expense,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Top Summary Header
          Container(
            padding: const EdgeInsets.all(16),
            color: AppColors.surface,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: contact.isCustomer
                          ? [AppColors.primary, const Color(0xFF2B4CB8)]
                          : [const Color(0xFFB91C1C), AppColors.expense],
                    ),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    children: [
                      Text(
                        contact.isCustomer
                            ? 'الرصيد المستحق لنا'
                            : 'الرصيد المستحق علينا',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        AppFormatters.formatMoney(contact.balance, currency),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _StatPill(
                              label: 'إجمالي الديون',
                              value: AppFormatters.formatMoney(
                                totalDebts,
                                currency,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _StatPill(
                              label: 'إجمالي السداد',
                              value: AppFormatters.formatMoney(
                                totalPayments,
                                currency,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Primary Actions
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.expense,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                        onPressed: () => _openTransactionSheet(
                          contact,
                          DebtTransactionType.debt,
                        ),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('دين جديد'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.income,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                        onPressed: contact.balance > 0
                            ? () => _openTransactionSheet(
                                  contact,
                                  DebtTransactionType.payment,
                                )
                            : null,
                        icon: const Icon(Icons.payments_outlined, size: 18),
                        label: const Text('تسديد دفعة'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // WhatsApp & Share & Call Actions
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _sendWhatsAppReminder(contact),
                        icon: const Icon(
                          Icons.chat_rounded,
                          size: 17,
                          color: AppColors.income,
                        ),
                        label: const Text(
                          'تذكير واتساب',
                          style: TextStyle(color: AppColors.income),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _shareStatement(contact),
                        icon: const Icon(Icons.share_rounded, size: 17),
                        label: const Text('مشاركة الكشف'),
                      ),
                    ),
                    if (contact.phone.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        tooltip: 'اتصال هاتفي',
                        onPressed: () =>
                            WhatsAppHelper.makePhoneCall(contact.phone),
                        icon: const Icon(Icons.call_rounded, size: 19),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _printStatement(contact),
                        icon: const Icon(Icons.print_rounded, size: 17),
                        label: const Text('طباعة / PDF'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _exportStatementCsv(contact),
                        icon: const Icon(Icons.table_chart_outlined, size: 17),
                        label: const Text('تصدير Excel CSV'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Statement Ledger
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _transactions.isEmpty
                    ? EmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: 'لا توجد حركات مسجلة',
                        subtitle: 'استخدم الأزرار أعلاه لإضافة دين أو تسجيل دفعة',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _transactions.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final tx = _transactions[index];
                          final isDebt = tx.isDebt;
                          final color =
                              isDebt ? AppColors.expense : AppColors.income;
                          final soft = isDebt
                              ? AppColors.expenseSoft
                              : AppColors.incomeSoft;

                          return Card(
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: soft,
                                child: Icon(
                                  isDebt
                                      ? Icons.arrow_upward_rounded
                                      : Icons.arrow_downward_rounded,
                                  color: color,
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                tx.invoiceId != null
                                    ? 'فاتورة بيع آجلة'
                                    : tx.type.label,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (tx.note.isNotEmpty)
                                    Text(
                                      tx.note,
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
                                    '${isDebt ? "+" : "-"} ${AppFormatters.formatMoney(tx.amount, currency)}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
                                      color: color,
                                    ),
                                  ),
                                  if (tx.invoiceId == null)
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'حذف الحركة',
                                      onPressed: () => _deleteTransaction(tx),
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                ],
                              ),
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

class _StatPill extends StatelessWidget {
  final String label;
  final String value;

  const _StatPill({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: Colors.white70),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
