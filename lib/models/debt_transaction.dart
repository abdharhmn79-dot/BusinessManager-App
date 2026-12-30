enum DebtTransactionType {
  debt('debt', 'دين جديد'),
  payment('payment', 'تسديد دفعة');

  final String value;
  final String label;
  const DebtTransactionType(this.value, this.label);

  static DebtTransactionType fromValue(String? value) {
    return value == 'payment'
        ? DebtTransactionType.payment
        : DebtTransactionType.debt;
  }
}

class DebtTransaction {
  final int? id;
  final int contactId;
  final DebtTransactionType type;
  final double amount;
  final String note;
  final int? invoiceId;
  final DateTime createdAt;

  const DebtTransaction({
    this.id,
    required this.contactId,
    required this.type,
    required this.amount,
    this.note = '',
    this.invoiceId,
    required this.createdAt,
  });

  bool get isDebt => type == DebtTransactionType.debt;
  bool get isPayment => type == DebtTransactionType.payment;

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'contact_id': contactId,
      'type': type.value,
      'amount': amount,
      'note': note,
      'invoice_id': invoiceId,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory DebtTransaction.fromMap(Map<String, dynamic> map) {
    return DebtTransaction(
      id: map['id'] as int?,
      contactId: (map['contact_id'] as num?)?.toInt() ?? 0,
      type: DebtTransactionType.fromValue(map['type'] as String?),
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      note: (map['note'] ?? '') as String,
      invoiceId: (map['invoice_id'] as num?)?.toInt(),
      createdAt: DateTime.tryParse((map['created_at'] ?? '') as String) ??
          DateTime.now(),
    );
  }
}
