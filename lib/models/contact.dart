enum ContactType {
  customer('customer', 'عميل'),
  supplier('supplier', 'مورد');

  final String value;
  final String label;
  const ContactType(this.value, this.label);

  static ContactType fromValue(String? value) {
    return value == 'supplier' ? ContactType.supplier : ContactType.customer;
  }
}

class Contact {
  final int? id;
  final String name;
  final String phone;
  final ContactType type;
  final String notes;
  final double balance;
  final DateTime createdAt;

  const Contact({
    this.id,
    required this.name,
    required this.phone,
    required this.type,
    this.notes = '',
    this.balance = 0.0,
    required this.createdAt,
  });

  bool get isCustomer => type == ContactType.customer;
  bool get isSupplier => type == ContactType.supplier;
  bool get hasBalance => balance > 0.001;

  Contact copyWith({
    int? id,
    String? name,
    String? phone,
    ContactType? type,
    String? notes,
    double? balance,
    DateTime? createdAt,
  }) {
    return Contact(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      type: type ?? this.type,
      notes: notes ?? this.notes,
      balance: balance ?? this.balance,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'phone': phone,
      'type': type.value,
      'notes': notes,
      'balance': balance,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory Contact.fromMap(Map<String, dynamic> map) {
    return Contact(
      id: map['id'] as int?,
      name: (map['name'] ?? '') as String,
      phone: (map['phone'] ?? '') as String,
      type: ContactType.fromValue(map['type'] as String?),
      notes: (map['notes'] ?? '') as String,
      balance: (map['balance'] as num?)?.toDouble() ?? 0.0,
      createdAt: DateTime.tryParse((map['created_at'] ?? '') as String) ??
          DateTime.now(),
    );
  }
}
