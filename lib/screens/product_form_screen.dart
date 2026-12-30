import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/product.dart';
import '../providers/inventory_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/app_theme.dart';
import '../utils/formatters.dart';

class ProductFormScreen extends StatefulWidget {
  final Product? product;

  const ProductFormScreen({super.key, this.product});

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _categoryCtrl;
  late final TextEditingController _purchaseCtrl;
  late final TextEditingController _sellingCtrl;
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _thresholdCtrl;
  late final TextEditingController _unitCtrl;
  late final TextEditingController _skuCtrl;

  bool get _isEditing => widget.product != null;

  double get _purchasePrice => double.tryParse(_purchaseCtrl.text.trim()) ?? 0;
  double get _sellingPrice => double.tryParse(_sellingCtrl.text.trim()) ?? 0;
  double get _unitProfit => _sellingPrice - _purchasePrice;
  double get _profitMargin {
    if (_purchasePrice <= 0) return _sellingPrice > 0 ? 100 : 0;
    return ((_sellingPrice - _purchasePrice) / _purchasePrice) * 100;
  }

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _nameCtrl = TextEditingController(text: p?.name ?? '');
    _categoryCtrl = TextEditingController(text: p?.category ?? 'مواد غذائية');
    _purchaseCtrl = TextEditingController(
      text: p != null ? _stripTrailingZero(p.purchasePrice) : '',
    );
    _sellingCtrl = TextEditingController(
      text: p != null ? _stripTrailingZero(p.sellingPrice) : '',
    );
    _qtyCtrl = TextEditingController(
      text: p != null ? p.quantity.toString() : '',
    );
    _thresholdCtrl = TextEditingController(
      text: (p?.lowStockThreshold ?? 5).toString(),
    );
    _unitCtrl = TextEditingController(text: p?.unit ?? 'قطعة');
    _skuCtrl = TextEditingController(text: p?.sku ?? '');
  }

  String _stripTrailingZero(double v) {
    return v == v.roundToDouble() ? v.toInt().toString() : v.toString();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _categoryCtrl.dispose();
    _purchaseCtrl.dispose();
    _sellingCtrl.dispose();
    _qtyCtrl.dispose();
    _thresholdCtrl.dispose();
    _unitCtrl.dispose();
    _skuCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final now = DateTime.now();
    final product = Product(
      id: widget.product?.id,
      name: _nameCtrl.text.trim(),
      category: _categoryCtrl.text.trim().isEmpty
          ? 'عام'
          : _categoryCtrl.text.trim(),
      purchasePrice: double.parse(_purchaseCtrl.text.trim()),
      sellingPrice: double.parse(_sellingCtrl.text.trim()),
      quantity: int.parse(_qtyCtrl.text.trim()),
      lowStockThreshold: int.tryParse(_thresholdCtrl.text.trim()) ?? 5,
      unit: _unitCtrl.text.trim().isEmpty ? 'قطعة' : _unitCtrl.text.trim(),
      sku: _skuCtrl.text.trim(),
      createdAt: widget.product?.createdAt ?? now,
      updatedAt: now,
    );

    final inventory = context.read<InventoryProvider>();
    if (_isEditing) {
      await inventory.updateProduct(product);
    } else {
      await inventory.addProduct(product);
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEditing ? 'تم تحديث بيانات المنتج' : 'تم إضافة المنتج للمخزون',
          ),
          backgroundColor: AppColors.income,
        ),
      );
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency = context.watch<SettingsProvider>().currency;
    final suggestions = context.watch<InventoryProvider>().uniqueCategories;
    final unitProfit = _unitProfit;
    final margin = _profitMargin;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'تعديل منتج' : 'إضافة بضاعة جديدة'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'المعلومات الأساسية',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'اسم المنتج / البضاعة *',
                        prefixIcon: Icon(Icons.inventory_2_outlined),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'يرجى إدخال اسم المنتج'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _categoryCtrl,
                      decoration: const InputDecoration(
                        labelText: 'التصنيف',
                        prefixIcon: Icon(Icons.category_outlined),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: suggestions.map((cat) {
                        return ActionChip(
                          label: Text(
                            cat,
                            style: const TextStyle(fontSize: 11),
                          ),
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            setState(() => _categoryCtrl.text = cat);
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _unitCtrl,
                            decoration: const InputDecoration(
                              labelText: 'الوحدة',
                              hintText: 'قطعة / كيس / علبة',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _skuCtrl,
                            decoration: const InputDecoration(
                              labelText: 'الكود / SKU (اختياري)',
                              prefixIcon: Icon(Icons.qr_code_rounded),
                            ),
                          ),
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'الأسعار وهامش الربح',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _purchaseCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: 'سعر الشراء (${currency.symbol}) *',
                              prefixIcon: const Icon(Icons.shopping_bag_outlined),
                            ),
                            validator: (v) {
                              final n = double.tryParse(v?.trim() ?? '');
                              if (n == null || n < 0) return 'سعر غير صالح';
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _sellingCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: 'سعر البيع (${currency.symbol}) *',
                              prefixIcon: const Icon(Icons.sell_outlined),
                            ),
                            validator: (v) {
                              final n = double.tryParse(v?.trim() ?? '');
                              if (n == null || n <= 0) return 'سعر غير صالح';
                              return null;
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    // Live profit margin preview
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: unitProfit >= 0
                            ? AppColors.incomeSoft
                            : AppColors.expenseSoft,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: (unitProfit >= 0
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
                              const Text(
                                'صافي الربح لكل وحدة',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              Text(
                                AppFormatters.formatMoney(unitProfit, currency),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: unitProfit >= 0
                                      ? AppColors.income
                                      : AppColors.expense,
                                ),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: unitProfit >= 0
                                  ? AppColors.income
                                  : AppColors.expense,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              'هامش ${margin.toStringAsFixed(1)}%',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'المخزون وتنبيه النفاد',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _qtyCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'الكمية المتوفرة *',
                              prefixIcon: Icon(Icons.numbers_rounded),
                            ),
                            validator: (v) {
                              final n = int.tryParse(v?.trim() ?? '');
                              if (n == null || n < 0) return 'أدخل عدداً صحيحاً';
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _thresholdCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'حد تنبيه النفاد',
                              prefixIcon:
                                  Icon(Icons.notifications_active_outlined),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save_rounded),
              label: Text(_isEditing ? 'حفظ التعديلات' : 'إضافة المنتج'),
            ),
          ],
        ),
      ),
    );
  }
}
