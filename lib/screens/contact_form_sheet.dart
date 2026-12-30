import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/contact.dart';
import '../providers/debts_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/app_theme.dart';

Future<Contact?> showContactFormSheet(
  BuildContext context, {
  Contact? existing,
  required ContactType initialType,
}) {
  final formKey = GlobalKey<FormState>();
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
  final notesCtrl = TextEditingController(text: existing?.notes ?? '');
  final initialDebtCtrl = TextEditingController();
  final isEditing = existing != null;

  return showModalBottomSheet<Contact>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      final currency = ctx.read<SettingsProvider>().currency;
      final type = existing?.type ?? initialType;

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
                  isEditing
                      ? 'تعديل بيانات ${type.label}'
                      : 'إضافة ${type.label} جديد',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: 'الاسم الكامل *',
                    prefixIcon: const Icon(Icons.person_outline_rounded),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'يرجى إدخال الاسم'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    labelText: 'رقم الهاتف (مع رمز الدولة للواتساب)',
                    hintText: '967771234567',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                if (!isEditing) ...[
                  TextFormField(
                    controller: initialDebtCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText:
                          'رصيد افتتاحي / دين سابق (${currency.symbol}) (اختياري)',
                      prefixIcon:
                          const Icon(Icons.account_balance_wallet_outlined),
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return null;
                      final n = double.tryParse(v.trim());
                      if (n == null || n < 0) return 'أدخل مبلغاً صحيحاً';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظات (اختياري)',
                    prefixIcon: Icon(Icons.notes_rounded),
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: () async {
                    if (!formKey.currentState!.validate()) return;
                    final debtsProvider = context.read<DebtsProvider>();

                    if (isEditing) {
                      final updated = existing.copyWith(
                        name: nameCtrl.text.trim(),
                        phone: phoneCtrl.text.trim(),
                        notes: notesCtrl.text.trim(),
                      );
                      await debtsProvider.updateContact(updated);
                      if (ctx.mounted) Navigator.of(ctx).pop(updated);
                    } else {
                      final initialDebt =
                          double.tryParse(initialDebtCtrl.text.trim()) ?? 0.0;
                      final contact = Contact(
                        name: nameCtrl.text.trim(),
                        phone: phoneCtrl.text.trim(),
                        type: type,
                        notes: notesCtrl.text.trim(),
                        balance: initialDebt,
                        createdAt: DateTime.now(),
                      );
                      final newId = await debtsProvider.addContact(
                        contact,
                        initialDebt: initialDebt,
                      );
                      if (ctx.mounted) {
                        Navigator.of(ctx).pop(contact.copyWith(id: newId));
                      }
                    }
                  },
                  icon: const Icon(Icons.check_rounded),
                  label: Text(isEditing ? 'حفظ التعديلات' : 'إضافة الحساب'),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
