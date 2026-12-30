class Product {
  final int? id;
  final String name;
  final String category;
  final double purchasePrice;
  final double sellingPrice;
  final int quantity;
  final int lowStockThreshold;
  final String unit;
  final String sku;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Product({
    this.id,
    required this.name,
    required this.category,
    required this.purchasePrice,
    required this.sellingPrice,
    required this.quantity,
    this.lowStockThreshold = 5,
    this.unit = 'قطعة',
    this.sku = '',
    required this.createdAt,
    required this.updatedAt,
  });

  /// Profit amount per single unit.
  double get profitPerUnit => sellingPrice - purchasePrice;

  /// Profit margin percentage relative to purchase price (markup).
  double get profitMarginPercent {
    if (purchasePrice <= 0) return sellingPrice > 0 ? 100.0 : 0.0;
    return ((sellingPrice - purchasePrice) / purchasePrice) * 100.0;
  }

  /// Gross margin percentage relative to selling price.
  double get grossMarginPercent {
    if (sellingPrice <= 0) return 0.0;
    return ((sellingPrice - purchasePrice) / sellingPrice) * 100.0;
  }

  /// Inventory capital value at purchase cost.
  double get totalCostValue => purchasePrice * quantity;

  /// Potential revenue value at selling price.
  double get totalSellingValue => sellingPrice * quantity;

  /// True if stock quantity is at or below the low-stock alert threshold.
  bool get isLowStock => quantity <= lowStockThreshold;

  /// True if stock is completely depleted.
  bool get isOutOfStock => quantity <= 0;

  Product copyWith({
    int? id,
    String? name,
    String? category,
    double? purchasePrice,
    double? sellingPrice,
    int? quantity,
    int? lowStockThreshold,
    String? unit,
    String? sku,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      purchasePrice: purchasePrice ?? this.purchasePrice,
      sellingPrice: sellingPrice ?? this.sellingPrice,
      quantity: quantity ?? this.quantity,
      lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      unit: unit ?? this.unit,
      sku: sku ?? this.sku,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'category': category,
      'purchase_price': purchasePrice,
      'selling_price': sellingPrice,
      'quantity': quantity,
      'low_stock_threshold': lowStockThreshold,
      'unit': unit,
      'sku': sku,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory Product.fromMap(Map<String, dynamic> map) {
    return Product(
      id: map['id'] as int?,
      name: (map['name'] ?? '') as String,
      category: (map['category'] ?? 'عام') as String,
      purchasePrice: (map['purchase_price'] as num?)?.toDouble() ?? 0.0,
      sellingPrice: (map['selling_price'] as num?)?.toDouble() ?? 0.0,
      quantity: (map['quantity'] as num?)?.toInt() ?? 0,
      lowStockThreshold: (map['low_stock_threshold'] as num?)?.toInt() ?? 5,
      unit: (map['unit'] ?? 'قطعة') as String,
      sku: (map['sku'] ?? '') as String,
      createdAt: DateTime.tryParse((map['created_at'] ?? '') as String) ??
          DateTime.now(),
      updatedAt: DateTime.tryParse((map['updated_at'] ?? '') as String) ??
          DateTime.now(),
    );
  }
}
