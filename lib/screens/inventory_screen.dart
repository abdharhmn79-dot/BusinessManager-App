import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/product.dart';
import '../providers/inventory_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import 'product_form_screen.dart';
import 'settings_screen.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _deleteProduct(Product product) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'حذف المنتج',
      message:
          'هل أنت متأكد من حذف "${product.name}" من المخزون؟ لن يؤثر ذلك على الفواتير السابقة.',
      confirmLabel: 'حذف',
    );
    if (!confirmed || !mounted) return;
    await context.read<InventoryProvider>().deleteProduct(product.id!);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حذف المنتج بنجاح'),
          backgroundColor: AppColors.textPrimary,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final inventory = context.watch<InventoryProvider>();
    final currency = context.watch<SettingsProvider>().currency;
    final products = inventory.filteredProducts;
    final categories = inventory.categories;

    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة البضائع والمخزون'),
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
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const ProductFormScreen()),
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text('إضافة بضاعة'),
      ),
      body: Column(
        children: [
          // Top Summary Strip
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            color: AppColors.surface,
            child: Column(
              children: [
                Row(
                  children: [
                    _MiniMetric(
                      label: 'عدد الأصناف',
                      value: '${inventory.allProducts.length}',
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    _MiniMetric(
                      label: 'إجمالي القطع',
                      value: '${inventory.totalUnits}',
                      color: AppColors.income,
                    ),
                    const SizedBox(width: 8),
                    _MiniMetric(
                      label: 'قارب على النفاد',
                      value: '${inventory.lowStockCount}',
                      color: inventory.lowStockCount > 0
                          ? AppColors.expense
                          : AppColors.textMuted,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Search Bar
                TextField(
                  controller: _searchCtrl,
                  onChanged: inventory.setSearchQuery,
                  decoration: InputDecoration(
                    hintText: 'ابحث باسم المنتج أو التصنيف أو الكود...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchCtrl.clear();
                              inventory.setSearchQuery('');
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
                const SizedBox(height: 10),
                // Filter chips
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      FilterChip(
                        label: Text(
                          'المخزون المنخفض (${inventory.lowStockCount})',
                        ),
                        selected: inventory.onlyLowStock,
                        selectedColor: AppColors.expenseSoft,
                        checkmarkColor: AppColors.expense,
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: inventory.onlyLowStock
                              ? AppColors.expense
                              : AppColors.textSecondary,
                        ),
                        onSelected: inventory.toggleOnlyLowStock,
                      ),
                      const SizedBox(width: 8),
                      ...categories.map((cat) {
                        final isSelected = inventory.selectedCategory == cat;
                        return Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: ChoiceChip(
                            label: Text(cat),
                            selected: isSelected,
                            selectedColor: AppColors.primary,
                            labelStyle: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isSelected
                                  ? Colors.white
                                  : AppColors.textSecondary,
                            ),
                            onSelected: (_) =>
                                inventory.setSelectedCategory(cat),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Product list
          Expanded(
            child: products.isEmpty
                ? EmptyState(
                    icon: Icons.inventory_2_outlined,
                    title: inventory.allProducts.isEmpty
                        ? 'المخزون فارغ حالياً'
                        : 'لا توجد نتائج مطابقة',
                    subtitle: inventory.allProducts.isEmpty
                        ? 'ابدأ بإضافة بضاعتك لمتابعة الكميات والأرباح وتنبيهات النفاد'
                        : 'جرب تغيير كلمات البحث أو إزالة الفلاتر النشطة',
                    actionLabel: inventory.allProducts.isEmpty
                        ? 'إضافة أول منتج'
                        : 'إعادة ضبط الفلاتر',
                    onAction: () {
                      if (inventory.allProducts.isEmpty) {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const ProductFormScreen(),
                          ),
                        );
                      } else {
                        _searchCtrl.clear();
                        inventory.clearFilters();
                      }
                    },
                  )
                : RefreshIndicator(
                    onRefresh: inventory.loadProducts,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
                      itemCount: products.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final product = products[index];
                        return _ProductCard(
                          product: product,
                          currencyText: (val) =>
                              AppFormatters.formatMoney(val, currency),
                          onEdit: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  ProductFormScreen(product: product),
                            ),
                          ),
                          onDelete: () => _deleteProduct(product),
                          onAdjustStock: (delta) =>
                              inventory.adjustStock(product.id!, delta),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MiniMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final Product product;
  final String Function(double) currencyText;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<int> onAdjustStock;

  const _ProductCard({
    required this.product,
    required this.currencyText,
    required this.onEdit,
    required this.onDelete,
    required this.onAdjustStock,
  });

  @override
  Widget build(BuildContext context) {
    final stockColor = product.isOutOfStock
        ? AppColors.expense
        : product.isLowStock
            ? AppColors.warning
            : AppColors.income;

    final stockBg = product.isOutOfStock
        ? AppColors.expenseSoft
        : product.isLowStock
            ? AppColors.warningSoft
            : AppColors.incomeSoft;

    final margin = product.profitMarginPercent;
    final profit = product.profitPerUnit;

    return Card(
      child: InkWell(
        onTap: onEdit,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.name,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primarySoft,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                product.category,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                            if (product.sku.isNotEmpty)
                              Text(
                                '#${product.sku}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textMuted,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: stockBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      product.isOutOfStock
                          ? 'نفد'
                          : '${product.quantity} ${product.unit}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: stockColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _PriceColumn(
                      label: 'الشراء',
                      value: currencyText(product.purchasePrice),
                      color: AppColors.textSecondary,
                    ),
                    _PriceColumn(
                      label: 'البيع',
                      value: currencyText(product.sellingPrice),
                      color: AppColors.primary,
                    ),
                    _PriceColumn(
                      label: 'ربح الوحدة',
                      value:
                          '${currencyText(profit)} (${margin.toStringAsFixed(0)}%)',
                      color: profit >= 0 ? AppColors.income : AppColors.expense,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Quick stock adjuster
                  Row(
                    children: [
                      const Text(
                        'تعديل الكمية:',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      _StepButton(
                        icon: Icons.remove_rounded,
                        onTap: product.quantity > 0
                            ? () => onAdjustStock(-1)
                            : null,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          '${product.quantity}',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      _StepButton(
                        icon: Icons.add_rounded,
                        onTap: () => onAdjustStock(1),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'تعديل',
                        visualDensity: VisualDensity.compact,
                        onPressed: onEdit,
                        icon: const Icon(
                          Icons.edit_outlined,
                          size: 20,
                          color: AppColors.primary,
                        ),
                      ),
                      IconButton(
                        tooltip: 'حذف',
                        visualDensity: VisualDensity.compact,
                        onPressed: onDelete,
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 20,
                          color: AppColors.expense,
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
  }
}

class _PriceColumn extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _PriceColumn({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            color: AppColors.textMuted,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;

  const _StepButton({required this.icon, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: onTap != null ? AppColors.primarySoft : AppColors.border,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(
            icon,
            size: 16,
            color: onTap != null ? AppColors.primary : AppColors.textMuted,
          ),
        ),
      ),
    );
  }
}
