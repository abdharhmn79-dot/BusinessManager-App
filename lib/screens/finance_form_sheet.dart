import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/financial_transaction.dart';
import '../providers/finance_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/app_theme.dart';
import '../utils/formatters.dart';

Future<void> showFinanceFormSheet(
  BuildContext context, {
  TransactionType initialType = TransactionType.expense,
}) {
  final formKey = GlobalKey<FormState>();
  final amountCtrl = TextEditingController();
  final descCtrl = TextEditingController();
  TransactionType type = initialType;
  String category = type == TransactionType.expense
      ? FinancialCategories.manualExpenses.first
      : FinancialCategories.manualIncome.first;
  DateTime selectedDate = DateTime.now();

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      final currency = ctx.read<SettingsProvider>().currency;

      return StatefulBuilder(
        builder: (ctx, setModalState) {
          final categories = type == TransactionType.expense
              ? FinancialCategories.manualExpenses
              : FinancialCategories.manualIncome;
          if (!categories.contains(category)) {
            category = categories.first;
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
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
                      type == TransactionType.expense
                          ? 'تسجيل مصروف جديد'
                          : 'تسجيل دخل / إيراد جديد',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 14),
                    SegmentedButton<TransactionType>(
                      segments: const [
                        ButtonSegment(
                          value: TransactionType.expense,
                          label: Text('مصروف'),
                          icon: Icon(Icons.arrow_upward_rounded),
                        ),
                        ButtonSegment(
                          value: TransactionType.income,
                          label: Text('دخل'),
                          icon: Icon(Icons.arrow_downward_rounded),
                        ),
                      ],
                      selected: {type},
                      onSelectionChanged: (val) {
                        setModalState(() {
                          type = val.first;
                          category = type == TransactionType.expense
                              ? FinancialCategories.manualExpenses.first
                              : FinancialCategories.manualIncome.first;
                        });
                      },
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: category,
                      decoration: const InputDecoration(
                        labelText: 'التصنيف',
                        prefixIcon: Icon(Icons.category_outlined),
                      ),
                      items: categories.map((cat) {
                        return DropdownMenuItem(value: cat, child: Text(cat));
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) setModalState(() => category = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'المبلغ (${currency.symbol}) *',
                        prefixIcon: const Icon(Icons.attach_money_rounded),
                      ),
                      validator: (v) {
                        final n = double.tryParse(v?.trim() ?? '');
                        if (n == null || n <= 0) {
                          return 'أدخل مبلغاً صحيحاً أكبر من صفر';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: descCtrl,
                      decoration: const InputDecoration(
                        labelText: 'الوصف / البيان (اختياري)',
                        prefixIcon: Icon(Icons.notes_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: selectedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (picked == null || !ctx.mounted) return;
                        setModalState(() {
                          selectedDate = DateTime(
                            picked.year,
                            picked.month,
                            picked.day,
                            selectedDate.hour,
                            selectedDate.minute,
                          );
                        });
                      },
                      icon: const Icon(Icons.calendar_today_rounded, size: 17),
                      label: Text(
                        'التاريخ: ${AppFormatters.formatDate(selectedDate)}',
                      ),
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: type == TransactionType.expense
                            ? AppColors.expense
                            : AppColors.income,
                      ),
                      onPressed: () async {
                        if (!formKey.currentState!.validate()) return;
                        final tx = FinancialTransaction(
                          type: type,
                          category: category,
                          amount: double.parse(amountCtrl.text.trim()),
                          description: descCtrl.text.trim(),
                          referenceType: 'manual',
                          createdAt: selectedDate,
                        );
                        await context
                            .read<FinanceProvider>()
                            .addTransaction(tx);
                        if (ctx.mounted) {
                          Navigator.of(ctx).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                type == TransactionType.expense
                                    ? 'تم تسجيل المصروف بنجاح'
                                    : 'تم تسجيل الدخل بنجاح',
                              ),
                              backgroundColor: AppColors.income,
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.save_rounded),
                      label: const Text('حفظ الحركة المالية'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
