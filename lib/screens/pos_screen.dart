import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/contact.dart';
import '../models/invoice.dart';
import '../models/product.dart';
import '../providers/debts_provider.dart';
import '../providers/finance_provider.dart';
import '../providers/inventory_provider.dart';
import '../providers/sales_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/app_theme.dart';
import '../utils/formatters.dart';
import '../utils/whatsapp_helper.dart';
import 'contact_form_sheet.dart';

class _CartEntry {
  final Product product;
  int quantity;

  _CartEntry({required this.product, this.quantity = 1});

  double get subtotal => product.sellingPrice * quantity;
  double get cost => product.purchasePrice * quantity;
  double get profit => subtotal - cost;
}

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _discountCtrl = TextEditingController(text: '0');
  final TextEditingController _notesCtrl = TextEditingController();

  final Map<int, _CartEntry> _cart = {};
  PaymentType _paymentType = PaymentType.cash;
  Contact? _selectedCustomer;
  bool _isSaving = false;

  double get _grossTotal =>
      _cart.values.fold(0.0, (sum, e) => sum + e.subtotal);
  double get _totalCost => _cart.values.fold(0.0, (sum, e) => sum + e.cost);
  double get _discount =>
      (double.tryParse(_discountCtrl.text.trim()) ?? 0.0).clamp(0, _grossTotal);
  double get _netTotal => _grossTotal - _discount;
  double get _estimatedProfit => _netTotal - _totalCost;
  int get _cartCount => _cart.values.fold(0, (sum, e) => sum + e.quantity);

  @override
  void dispose() {
    _searchCtrl.dispose();
    _discountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _addToCart(Product product) {
    if (product.quantity <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('المنتج "${product.name}" غير متوفر حالياً'),
          backgroundColor: AppColors.expense,
        ),
      );
      return;
    }

    setState(() {
      final existing = _cart[product.id!];
      if (existing != null) {
        if (existing.quantity < product.quantity) {
          existing.quantity++;
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'وصلت للحد الأقصى المتوفر (${product.quantity} ${product.unit})',
              ),
              backgroundColor: AppColors.warning,
            ),
          );
        }
      } else {
        _cart[product.id!] = _CartEntry(product: product, quantity: 1);
      }
    });
  }

  void _updateQty(int productId, int delta) {
    setState(() {
      final entry = _cart[productId];
      if (entry == null) return;
      final next = entry.quantity + delta;
      if (next <= 0) {
        _cart.remove(productId);
      } else if (next <= entry.product.quantity) {
        entry.quantity = next;
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'المتوفر في المخزون ${entry.product.quantity} فقط',
            ),
            backgroundColor: AppColors.warning,
          ),
        );
      }
    });
  }

  Future<void> _submitInvoice() async {
    if (_cart.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('اختر منتجاً واحداً على الأقل لإصدار الفاتورة'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    if (_paymentType == PaymentType.credit && _selectedCustomer == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى اختيار العميل للفاتورة الآجلة'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final items = _cart.values.map((e) {
        return InvoiceItem(
          productId: e.product.id,
          productName: e.product.name,
          quantity: e.quantity,
          purchasePrice: e.product.purchasePrice,
          sellingPrice: e.product.sellingPrice,
          subtotal: e.subtotal,
          profit: e.profit,
        );
      }).toList();

      final invoice = await context.read<SalesProvider>().createInvoice(
            paymentType: _paymentType,
            items: items,
            discount: _discount,
            customerId: _selectedCustomer?.id,
            customerName: _selectedCustomer?.name ??
                (_paymentType == PaymentType.cash ? 'عميل نقدي' : ''),
            notes: _notesCtrl.text.trim(),
          );

      if (!mounted) return;
      await Future.wait([
        context.read<InventoryProvider>().loadProducts(),
        context.read<DebtsProvider>().loadContacts(),
        context.read<FinanceProvider>().loadTransactions(),
      ]);

      if (!mounted) return;
      setState(() {
        _cart.clear();
        _discountCtrl.text = '0';
        _notesCtrl.clear();
        _selectedCustomer = null;
        _paymentType = PaymentType.cash;
      });

      await _showReceiptDialog(invoice);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تعذر حفظ الفاتورة: $e'),
            backgroundColor: AppColors.expense,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _showReceiptDialog(Invoice invoice) async {
    final settings = context.read<SettingsProvider>();
    final currency = settings.currency;
    final msg = WhatsAppHelper.buildInvoiceMessage(
      invoice: invoice,
      currency: currency,
      businessName: settings.businessName,
      businessPhone: settings.businessPhone,
    );

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: const [
            Icon(Icons.check_circle_rounded, color: AppColors.income, size: 28),
            SizedBox(width: 8),
            Text(
              'تم إصدار الفاتورة',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  _ReceiptRow('رقم الفاتورة', invoice.invoiceNumber),
                  _ReceiptRow('نوع الدفع', invoice.paymentType.label),
                  if (invoice.customerName.isNotEmpty)
                    _ReceiptRow('العميل', invoice.customerName),
                  const Divider(height: 16),
                  _ReceiptRow(
                    'الإجمالي',
                    AppFormatters.formatMoney(invoice.totalAmount, currency),
                    bold: true,
                    color: AppColors.primary,
                  ),
                  _ReceiptRow(
                    'صافي الربح',
                    AppFormatters.formatMoney(invoice.totalProfit, currency),
                    bold: true,
                    color: AppColors.income,
                  ),
                ],
              ),
            ),
            if (invoice.isCredit) ...[
              const SizedBox(height: 10),
              const Text(
                'تم إضافة إجمالي الفاتورة تلقائياً إلى رصيد دين العميل.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.warning,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
            },
            child: const Text('فاتورة جديدة'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.income),
            onPressed: () async {
              await WhatsAppHelper.shareText(
                msg,
                subject: 'فاتورة ${invoice.invoiceNumber}',
              );
            },
            icon: const Icon(Icons.share_rounded, size: 18),
            label: const Text('مشاركة واتساب'),
          ),
        ],
      ),
    );
  }

  void _openCheckoutSheet() {
    final currency = context.read<SettingsProvider>().currency;
    final customers = context.read<DebtsProvider>().customers;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final currentCustomers = context.watch<DebtsProvider>().customers;
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                14,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'مراجعة الفاتورة ($_cartCount قطعة)',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    // Selected cart items
                    ..._cart.values.map((entry) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      entry.product.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    Text(
                                      AppFormatters.formatMoney(
                                        entry.product.sellingPrice,
                                        currency,
                                      ),
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  _updateQty(entry.product.id!, -1);
                                  setSheetState(() {});
                                  if (_cart.isEmpty) Navigator.of(ctx).pop();
                                },
                                icon: const Icon(Icons.remove_circle_outline),
                              ),
                              Text(
                                '${entry.quantity}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  _updateQty(entry.product.id!, 1);
                                  setSheetState(() {});
                                },
                                icon: const Icon(Icons.add_circle_outline),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                AppFormatters.formatMoney(
                                  entry.subtotal,
                                  currency,
                                ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 10),
                    // Payment type toggle
                    SegmentedButton<PaymentType>(
                      segments: const [
                        ButtonSegment(
                          value: PaymentType.cash,
                          label: Text('نقدي (Cash)'),
                          icon: Icon(Icons.payments_outlined),
                        ),
                        ButtonSegment(
                          value: PaymentType.credit,
                          label: Text('آجل (دين عميل)'),
                          icon: Icon(Icons.schedule_rounded),
                        ),
                      ],
                      selected: {_paymentType},
                      onSelectionChanged: (val) {
                        setState(() => _paymentType = val.first);
                        setSheetState(() {});
                      },
                    ),
                    const SizedBox(height: 12),
                    if (_paymentType == PaymentType.credit) ...[
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<Contact>(
                              initialValue: _selectedCustomer != null &&
                                      currentCustomers.any(
                                        (c) => c.id == _selectedCustomer!.id,
                                      )
                                  ? currentCustomers.firstWhere(
                                      (c) => c.id == _selectedCustomer!.id,
                                    )
                                  : null,
                              decoration: const InputDecoration(
                                labelText: 'اختر العميل *',
                                prefixIcon: Icon(Icons.person_outline_rounded),
                              ),
                              items: (currentCustomers.isNotEmpty
                                      ? currentCustomers
                                      : customers)
                                  .map((c) {
                                return DropdownMenuItem(
                                  value: c,
                                  child: Text(
                                    c.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              }).toList(),
                              onChanged: (c) {
                                setState(() => _selectedCustomer = c);
                                setSheetState(() {});
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: 'إضافة عميل جديد',
                            onPressed: () async {
                              final created = await showContactFormSheet(
                                ctx,
                                initialType: ContactType.customer,
                              );
                              if (created != null) {
                                setState(() => _selectedCustomer = created);
                                setSheetState(() {});
                              }
                            },
                            icon: const Icon(Icons.person_add_alt_1_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _discountCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) {
                              setState(() {});
                              setSheetState(() {});
                            },
                            decoration: InputDecoration(
                              labelText: 'الخصم (${currency.symbol})',
                              prefixIcon: const Icon(Icons.discount_outlined),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _notesCtrl,
                            decoration: const InputDecoration(
                              labelText: 'ملاحظات (اختياري)',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        children: [
                          _ReceiptRow(
                            'المجموع الفرعي',
                            AppFormatters.formatMoney(_grossTotal, currency),
                          ),
                          if (_discount > 0)
                            _ReceiptRow(
                              'الخصم',
                              '- ${AppFormatters.formatMoney(_discount, currency)}',
                              color: AppColors.expense,
                            ),
                          const Divider(height: 14),
                          _ReceiptRow(
                            'الإجمالي النهائي',
                            AppFormatters.formatMoney(_netTotal, currency),
                            bold: true,
                            color: AppColors.primary,
                          ),
                          _ReceiptRow(
                            'صافي الربح المتوقع',
                            AppFormatters.formatMoney(
                              _estimatedProfit,
                              currency,
                            ),
                            bold: true,
                            color: _estimatedProfit >= 0
                                ? AppColors.income
                                : AppColors.expense,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _isSaving
                          ? null
                          : () {
                              Navigator.of(ctx).pop();
                              _submitInvoice();
                            },
                      icon: const Icon(Icons.check_circle_outline_rounded),
                      label: Text(
                        _paymentType == PaymentType.credit
                            ? 'حفظ فاتورة آجلة'
                            : 'إتمام البيع النقدي',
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

  @override
  Widget build(BuildContext context) {
    final inventory = context.watch<InventoryProvider>();
    final currency = context.watch<SettingsProvider>().currency;
    final query = _searchCtrl.text.trim().toLowerCase();

    final products = inventory.allProducts.where((p) {
      if (query.isEmpty) return true;
      return p.name.toLowerCase().contains(query) ||
          p.category.toLowerCase().contains(query) ||
          p.sku.toLowerCase().contains(query);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('نقطة البيع / فاتورة جديدة'),
        actions: [
          if (_cart.isNotEmpty)
            TextButton.icon(
              onPressed: () => setState(() => _cart.clear()),
              icon: const Icon(Icons.delete_sweep_rounded, size: 18),
              label: const Text('تفريغ'),
              style: TextButton.styleFrom(foregroundColor: AppColors.expense),
            ),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            color: AppColors.surface,
            child: TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'ابحث عن منتج لإضافته للفاتورة...',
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
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: products.isEmpty
                ? const Center(
                    child: Text(
                      'لا توجد منتجات متاحة في المخزون',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                    itemCount: products.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final product = products[index];
                      final inCart = _cart[product.id!]?.quantity ?? 0;
                      final outOfStock = product.quantity <= 0;

                      return Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: inCart > 0
                                ? AppColors.primary
                                : AppColors.border,
                            width: inCart > 0 ? 1.5 : 1,
                          ),
                        ),
                        child: ListTile(
                          enabled: !outOfStock,
                          onTap: () => _addToCart(product),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          title: Text(
                            product.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                          subtitle: Row(
                            children: [
                              Text(
                                AppFormatters.formatMoney(
                                  product.sellingPrice,
                                  currency,
                                ),
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                outOfStock
                                    ? 'نفد من المخزون'
                                    : 'المتوفر: ${product.quantity}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: outOfStock
                                      ? AppColors.expense
                                      : AppColors.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          trailing: inCart > 0
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () =>
                                          _updateQty(product.id!, -1),
                                      icon: const Icon(
                                        Icons.remove_circle_rounded,
                                        color: AppColors.expense,
                                      ),
                                    ),
                                    Text(
                                      '$inCart',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () =>
                                          _updateQty(product.id!, 1),
                                      icon: const Icon(
                                        Icons.add_circle_rounded,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ],
                                )
                              : FilledButton.tonalIcon(
                                  onPressed: outOfStock
                                      ? null
                                      : () => _addToCart(product),
                                  icon: const Icon(Icons.add_rounded, size: 18),
                                  label: const Text('إضافة'),
                                ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      bottomNavigationBar: _cart.isEmpty
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 12,
                      offset: const Offset(0, -3),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'الإجمالي ($_cartCount قطعة)',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          Text(
                            AppFormatters.formatMoney(_netTotal, currency),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _openCheckoutSheet,
                      icon: const Icon(Icons.receipt_long_rounded),
                      label: const Text('متابعة الفاتورة'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  final Color? color;

  const _ReceiptRow(
    this.label,
    this.value, {
    this.bold = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: bold ? 13.5 : 12.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: AppColors.textSecondary,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 14.5 : 12.5,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: color ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
