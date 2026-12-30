import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/contact.dart';
import '../providers/debts_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/app_theme.dart';
import '../utils/formatters.dart';
import '../utils/whatsapp_helper.dart';
import '../widgets/empty_state.dart';
import 'contact_form_sheet.dart';
import 'contact_statement_screen.dart';
import 'settings_screen.dart';

class DebtsScreen extends StatefulWidget {
  const DebtsScreen({super.key});

  @override
  State<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends State<DebtsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  ContactType get _activeType =>
      _tabController.index == 0 ? ContactType.customer : ContactType.supplier;

  Future<void> _sendReminder(Contact contact) async {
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

  @override
  Widget build(BuildContext context) {
    final debts = context.watch<DebtsProvider>();
    final currency = context.watch<SettingsProvider>().currency;
    final query = _searchCtrl.text.trim().toLowerCase();

    List<Contact> filterList(List<Contact> src) {
      if (query.isEmpty) return src;
      return src.where((c) {
        return c.name.toLowerCase().contains(query) ||
            c.phone.toLowerCase().contains(query) ||
            c.notes.toLowerCase().contains(query);
      }).toList();
    }

    final customers = filterList(debts.customers);
    final suppliers = filterList(debts.suppliers);

    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة الديون والحسابات'),
        actions: [
          IconButton(
            tooltip: 'الإعدادات',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.primary,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.textSecondary,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          tabs: const [
            Tab(text: 'العملاء (ديون لنا)'),
            Tab(text: 'الموردين (ديون علينا)'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final created = await showContactFormSheet(
            context,
            initialType: _activeType,
          );
          if (created != null && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('تم إضافة ${_activeType.label}: ${created.name}'),
                backgroundColor: AppColors.income,
              ),
            );
          }
        },
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: Text(
          _activeType == ContactType.customer ? 'إضافة عميل' : 'إضافة مورد',
        ),
      ),
      body: Column(
        children: [
          // Search Bar + Total Banner
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            color: AppColors.surface,
            child: Column(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: _activeType == ContactType.customer
                        ? AppColors.incomeSoft
                        : AppColors.expenseSoft,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: (_activeType == ContactType.customer
                              ? AppColors.income
                              : AppColors.expense)
                          .withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _activeType == ContactType.customer
                                ? 'إجمالي الديون المستحقة لنا'
                                : 'إجمالي الديون المستحقة علينا',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            AppFormatters.formatMoney(
                              _activeType == ContactType.customer
                                  ? debts.totalCustomerDebts
                                  : debts.totalSupplierDebts,
                              currency,
                            ),
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: _activeType == ContactType.customer
                                  ? AppColors.income
                                  : AppColors.expense,
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _activeType == ContactType.customer
                              ? '${debts.customers.length} عميل'
                              : '${debts.suppliers.length} مورد',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'ابحث بالاسم أو رقم الهاتف...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() {});
                            },
                            icon: const Icon(Icons.clear_rounded),
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildContactList(
                  contacts: customers,
                  type: ContactType.customer,
                  moneyText: (v) => AppFormatters.formatMoney(v, currency),
                  onRefresh: debts.loadContacts,
                ),
                _buildContactList(
                  contacts: suppliers,
                  type: ContactType.supplier,
                  moneyText: (v) => AppFormatters.formatMoney(v, currency),
                  onRefresh: debts.loadContacts,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContactList({
    required List<Contact> contacts,
    required ContactType type,
    required String Function(double) moneyText,
    required Future<void> Function() onRefresh,
  }) {
    if (contacts.isEmpty) {
      return EmptyState(
        icon: Icons.people_outline_rounded,
        title: type == ContactType.customer
            ? 'لا يوجد عملاء مسجلون'
            : 'لا يوجد موردون مسجلون',
        subtitle: type == ContactType.customer
            ? 'أضف عملاءك لمتابعة الفواتير الآجلة والدفعات وإرسال تذكيرات واتساب'
            : 'أضف مورديك لمتابعة المبالغ المستحقة وسجل السدادات',
        actionLabel:
            type == ContactType.customer ? 'إضافة عميل' : 'إضافة مورد',
        onAction: () => showContactFormSheet(context, initialType: type),
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
        itemCount: contacts.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final contact = contacts[index];
          final accentColor = type == ContactType.customer
              ? (contact.hasBalance ? AppColors.income : AppColors.textMuted)
              : (contact.hasBalance ? AppColors.expense : AppColors.textMuted);

          return Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      ContactStatementScreen(contactId: contact.id!),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 23,
                      backgroundColor: accentColor.withValues(alpha: 0.14),
                      child: Text(
                        contact.name.isNotEmpty ? contact.name[0] : '?',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: accentColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            contact.name,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (contact.phone.isNotEmpty)
                            Text(
                              contact.phone,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          if (contact.notes.isNotEmpty)
                            Text(
                              contact.notes,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textMuted,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          moneyText(contact.balance),
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: accentColor,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (contact.hasBalance && contact.phone.isNotEmpty)
                              InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () => _sendReminder(contact),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.incomeSoft,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.chat_rounded,
                                        size: 13,
                                        color: AppColors.income,
                                      ),
                                      SizedBox(width: 3),
                                      Text(
                                        'تذكير',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.income,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            else
                              Text(
                                contact.hasBalance ? 'مستحق' : 'خالص',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: contact.hasBalance
                                      ? accentColor
                                      : AppColors.textMuted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
