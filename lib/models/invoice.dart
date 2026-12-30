enum PaymentType {
  cash('cash', 'نقدي'),
  credit('credit', 'آجل');

  final String value;
  final String label;
  const PaymentType(this.value, this.label);

  static PaymentType fromValue(String? value) {
    return value == 'credit' ? PaymentType.credit : PaymentType.cash;
  }
}

class InvoiceItem {
  final int? id;
  final int? invoiceId;
  final int? productId;
  final String productName;
  final int quantity;
  final double purchasePrice;
  final double sellingPrice;
  final double subtotal;
  final double profit;

  const InvoiceItem({
    this.id,
    this.invoiceId,
    this.productId,
    required this.productName,
    required this.quantity,
    required this.purchasePrice,
    required this.sellingPrice,
    required this.subtotal,
    required this.profit,
  });

  Map<String, dynamic> toMap({int? overrideInvoiceId}) {
    return {
      if (id != null) 'id': id,
      'invoice_id': overrideInvoiceId ?? invoiceId,
      'product_id': productId,
      'product_name': productName,
      'quantity': quantity,
      'purchase_price': purchasePrice,
      'selling_price': sellingPrice,
      'subtotal': subtotal,
      'profit': profit,
    };
  }

  factory InvoiceItem.fromMap(Map<String, dynamic> map) {
    return InvoiceItem(
      id: map['id'] as int?,
      invoiceId: (map['invoice_id'] as num?)?.toInt(),
      productId: (map['product_id'] as num?)?.toInt(),
      productName: (map['product_name'] ?? '') as String,
      quantity: (map['quantity'] as num?)?.toInt() ?? 0,
      purchasePrice: (map['purchase_price'] as num?)?.toDouble() ?? 0.0,
      sellingPrice: (map['selling_price'] as num?)?.toDouble() ?? 0.0,
      subtotal: (map['subtotal'] as num?)?.toDouble() ?? 0.0,
      profit: (map['profit'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class Invoice {
  final int? id;
  final String invoiceNumber;
  final PaymentType paymentType;
  final int? customerId;
  final String customerName;
  final double totalAmount;
  final double totalCost;
  final double totalProfit;
  final double discount;
  final String notes;
  final DateTime createdAt;
  final List<InvoiceItem> items;

  const Invoice({
    this.id,
    required this.invoiceNumber,
    required this.paymentType,
    this.customerId,
    this.customerName = '',
    required this.totalAmount,
    required this.totalCost,
    required this.totalProfit,
    this.discount = 0.0,
    this.notes = '',
    required this.createdAt,
    this.items = const [],
  });

  double get subtotalBeforeDiscount => totalAmount + discount;
  bool get isCredit => paymentType == PaymentType.credit;

  Invoice copyWith({
    int? id,
    String? invoiceNumber,
    PaymentType? paymentType,
    int? customerId,
    String? customerName,
    double? totalAmount,
    double? totalCost,
    double? totalProfit,
    double? discount,
    String? notes,
    DateTime? createdAt,
    List<InvoiceItem>? items,
  }) {
    return Invoice(
      id: id ?? this.id,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      paymentType: paymentType ?? this.paymentType,
      customerId: customerId ?? this.customerId,
      customerName: customerName ?? this.customerName,
      totalAmount: totalAmount ?? this.totalAmount,
      totalCost: totalCost ?? this.totalCost,
      totalProfit: totalProfit ?? this.totalProfit,
      discount: discount ?? this.discount,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      items: items ?? this.items,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'invoice_number': invoiceNumber,
      'payment_type': paymentType.value,
      'customer_id': customerId,
      'customer_name': customerName,
      'total_amount': totalAmount,
      'total_cost': totalCost,
      'total_profit': totalProfit,
      'discount': discount,
      'notes': notes,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory Invoice.fromMap(
    Map<String, dynamic> map, {
    List<InvoiceItem> items = const [],
  }) {
    return Invoice(
      id: map['id'] as int?,
      invoiceNumber: (map['invoice_number'] ?? '') as String,
      paymentType: PaymentType.fromValue(map['payment_type'] as String?),
      customerId: (map['customer_id'] as num?)?.toInt(),
      customerName: (map['customer_name'] ?? '') as String,
      totalAmount: (map['total_amount'] as num?)?.toDouble() ?? 0.0,
      totalCost: (map['total_cost'] as num?)?.toDouble() ?? 0.0,
      totalProfit: (map['total_profit'] as num?)?.toDouble() ?? 0.0,
      discount: (map['discount'] as num?)?.toDouble() ?? 0.0,
      notes: (map['notes'] ?? '') as String,
      createdAt: DateTime.tryParse((map['created_at'] ?? '') as String) ??
          DateTime.now(),
      items: items,
    );
  }
}
