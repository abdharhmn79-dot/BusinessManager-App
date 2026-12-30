import 'package:flutter/foundation.dart';

import '../database/database_helper.dart';
import '../models/invoice.dart';

class SalesProvider extends ChangeNotifier {
  final DatabaseHelper _db = DatabaseHelper.instance;

  List<Invoice> _invoices = [];
  bool _isLoading = false;

  List<Invoice> get invoices => _invoices;
  bool get isLoading => _isLoading;

  List<Invoice> get todayInvoices {
    final now = DateTime.now();
    return _invoices.where((inv) {
      return inv.createdAt.year == now.year &&
          inv.createdAt.month == now.month &&
          inv.createdAt.day == now.day;
    }).toList();
  }

  double get todaySales =>
      todayInvoices.fold(0.0, (sum, inv) => sum + inv.totalAmount);

  double get todayProfit =>
      todayInvoices.fold(0.0, (sum, inv) => sum + inv.totalProfit);

  double get totalSales =>
      _invoices.fold(0.0, (sum, inv) => sum + inv.totalAmount);

  double get totalInvoiceProfit =>
      _invoices.fold(0.0, (sum, inv) => sum + inv.totalProfit);

  Future<void> loadInvoices() async {
    _isLoading = true;
    notifyListeners();
    try {
      _invoices = await _db.getInvoices();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<Invoice> createInvoice({
    required PaymentType paymentType,
    required List<InvoiceItem> items,
    double discount = 0.0,
    int? customerId,
    String customerName = '',
    String notes = '',
  }) async {
    final created = await _db.createInvoice(
      paymentType: paymentType,
      items: items,
      discount: discount,
      customerId: customerId,
      customerName: customerName,
      notes: notes,
    );
    await loadInvoices();
    return created;
  }

  Future<void> deleteInvoice(Invoice invoice) async {
    await _db.deleteInvoice(invoice);
    await loadInvoices();
  }
}
