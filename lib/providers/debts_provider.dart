import 'package:flutter/foundation.dart';

import '../database/database_helper.dart';
import '../models/contact.dart';
import '../models/debt_transaction.dart';

class DebtsProvider extends ChangeNotifier {
  final DatabaseHelper _db = DatabaseHelper.instance;

  List<Contact> _customers = [];
  List<Contact> _suppliers = [];
  bool _isLoading = false;

  List<Contact> get customers => _customers;
  List<Contact> get suppliers => _suppliers;
  bool get isLoading => _isLoading;

  double get totalCustomerDebts =>
      _customers.fold(0.0, (sum, c) => sum + (c.balance > 0 ? c.balance : 0.0));

  double get totalSupplierDebts =>
      _suppliers.fold(0.0, (sum, s) => sum + (s.balance > 0 ? s.balance : 0.0));

  Future<void> loadContacts() async {
    _isLoading = true;
    notifyListeners();
    try {
      _customers = await _db.getContacts(type: ContactType.customer);
      _suppliers = await _db.getContacts(type: ContactType.supplier);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Contact? findContactById(int id) {
    for (final c in _customers) {
      if (c.id == id) return c;
    }
    for (final s in _suppliers) {
      if (s.id == id) return s;
    }
    return null;
  }

  Future<int> addContact(Contact contact, {double initialDebt = 0.0}) async {
    final id = await _db.insertContact(contact, initialDebt: initialDebt);
    await loadContacts();
    return id;
  }

  Future<void> updateContact(Contact contact) async {
    await _db.updateContact(contact);
    await loadContacts();
  }

  Future<void> deleteContact(int id) async {
    await _db.deleteContact(id);
    await loadContacts();
  }

  Future<List<DebtTransaction>> getStatement(int contactId) async {
    return _db.getDebtTransactions(contactId);
  }

  Future<void> addTransaction({
    required Contact contact,
    required DebtTransactionType type,
    required double amount,
    required String note,
    DateTime? date,
    bool recordInCashbox = true,
  }) async {
    await _db.addDebtTransaction(
      contact: contact,
      type: type,
      amount: amount,
      note: note,
      date: date,
      recordInCashbox: recordInCashbox,
    );
    await loadContacts();
  }

  Future<void> deleteTransaction(DebtTransaction tx) async {
    await _db.deleteDebtTransaction(tx);
    await loadContacts();
  }
}
