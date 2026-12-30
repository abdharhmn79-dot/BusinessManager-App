enum TransactionType {
  income('income', 'دخل'),
  expense('expense', 'مصروف');

  final String value;
  final String label;
  const TransactionType(this.value, this.label);

  static TransactionType fromValue(String? value) {
    return value == 'expense'
        ? TransactionType.expense
        : TransactionType.income;
  }
}

class FinancialCategories {
  static const List<String> expenses = [
    'إيجار',
    'رواتب',
    'كهرباء',
    'نقل',
    'مصاريف شخصية',
    'صيانة',
    'اتصالات وإنترنت',
    'سداد مورد',
    'أخرى',
  ];

  static const List<String> manualExpenses = [
    'إيجار',
    'رواتب',
    'كهرباء',
    'نقل',
    'مصاريف شخصية',
    'صيانة',
    'اتصالات وإنترنت',
    'أخرى',
  ];

  static const List<String> income = [
    'مبيعات نقدية',
    'تحصيل دين',
    'إيراد إضافي',
    'رأس مال',
    'أخرى',
  ];

  static const List<String> manualIncome = [
    'إيراد إضافي',
    'رأس مال',
    'أخرى',
  ];
}

class FinancialTransaction {
  final int? id;
  final TransactionType type;
  final String category;
  final double amount;
  final String description;
  final String referenceType;
  final int? referenceId;
  final DateTime createdAt;

  const FinancialTransaction({
    this.id,
    required this.type,
    required this.category,
    required this.amount,
    this.description = '',
    this.referenceType = 'manual',
    this.referenceId,
    required this.createdAt,
  });

  bool get isIncome => type == TransactionType.income;
  bool get isExpense => type == TransactionType.expense;
  bool get isManual => referenceType == 'manual';

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'type': type.value,
      'category': category,
      'amount': amount,
      'description': description,
      'reference_type': referenceType,
      'reference_id': referenceId,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory FinancialTransaction.fromMap(Map<String, dynamic> map) {
    return FinancialTransaction(
      id: map['id'] as int?,
      type: TransactionType.fromValue(map['type'] as String?),
      category: (map['category'] ?? 'أخرى') as String,
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      description: (map['description'] ?? '') as String,
      referenceType: (map['reference_type'] ?? 'manual') as String,
      referenceId: (map['reference_id'] as num?)?.toInt(),
      createdAt: DateTime.tryParse((map['created_at'] ?? '') as String) ??
          DateTime.now(),
    );
  }
}

class MonthlyCashFlow {
  final DateTime month;
  final double income;
  final double expense;

  const MonthlyCashFlow({
    required this.month,
    required this.income,
    required this.expense,
  });

  double get net => income - expense;
}
