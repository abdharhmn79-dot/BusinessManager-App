import 'package:flutter/foundation.dart';

import '../database/database_helper.dart';
import '../models/financial_transaction.dart';

enum FinanceDateFilter {
  today('اليوم'),
  thisWeek('هذا الأسبوع'),
  thisMonth('هذا الشهر'),
  all('الكل');

  final String label;
  const FinanceDateFilter(this.label);
}

enum FinanceTypeFilter {
  all('الكل'),
  income('الدخل'),
  expense('المصاريف');

  final String label;
  const FinanceTypeFilter(this.label);
}

class FinanceProvider extends ChangeNotifier {
  final DatabaseHelper _db = DatabaseHelper.instance;

  List<FinancialTransaction> _transactions = [];
  bool _isLoading = false;
  FinanceDateFilter _dateFilter = FinanceDateFilter.thisMonth;
  FinanceTypeFilter _typeFilter = FinanceTypeFilter.all;

  List<FinancialTransaction> get allTransactions => _transactions;
  bool get isLoading => _isLoading;
  FinanceDateFilter get dateFilter => _dateFilter;
  FinanceTypeFilter get typeFilter => _typeFilter;

  Future<void> loadTransactions() async {
    _isLoading = true;
    notifyListeners();
    try {
      _transactions = await _db.getFinancialTransactions();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void setDateFilter(FinanceDateFilter filter) {
    _dateFilter = filter;
    notifyListeners();
  }

  void setTypeFilter(FinanceTypeFilter filter) {
    _typeFilter = filter;
    notifyListeners();
  }

  bool _matchesDateFilter(DateTime dt) {
    final now = DateTime.now();
    switch (_dateFilter) {
      case FinanceDateFilter.today:
        return dt.year == now.year && dt.month == now.month && dt.day == now.day;
      case FinanceDateFilter.thisWeek:
        final startOfToday = DateTime(now.year, now.month, now.day);
        // Arab week starts on Saturday (weekday == 6)
        final daysSinceSaturday = (now.weekday + 1) % 7;
        final startOfWeek =
            startOfToday.subtract(Duration(days: daysSinceSaturday));
        return !dt.isBefore(startOfWeek);
      case FinanceDateFilter.thisMonth:
        return dt.year == now.year && dt.month == now.month;
      case FinanceDateFilter.all:
        return true;
    }
  }

  List<FinancialTransaction> get dateFilteredTransactions {
    return _transactions.where((t) => _matchesDateFilter(t.createdAt)).toList();
  }

  List<FinancialTransaction> get filteredTransactions {
    return dateFilteredTransactions.where((t) {
      switch (_typeFilter) {
        case FinanceTypeFilter.income:
          return t.isIncome;
        case FinanceTypeFilter.expense:
          return t.isExpense;
        case FinanceTypeFilter.all:
          return true;
      }
    }).toList();
  }

  double get filteredIncome => dateFilteredTransactions
      .where((t) => t.isIncome)
      .fold(0.0, (sum, t) => sum + t.amount);

  double get filteredExpenses => dateFilteredTransactions
      .where((t) => t.isExpense)
      .fold(0.0, (sum, t) => sum + t.amount);

  double get filteredNet => filteredIncome - filteredExpenses;

  /// Manual extra income (excludes capital injection, invoice sales, debt collections)
  /// to compute accurate net profit without double-counting.
  double get totalExtraIncome => _transactions
      .where((t) =>
          t.isIncome && t.referenceType == 'manual' && t.category != 'رأس مال')
      .fold(0.0, (sum, t) => sum + t.amount);

  /// Operating expenses (excludes supplier debt repayments so COGS is not double-counted).
  double get totalOperatingExpenses => _transactions
      .where((t) => t.isExpense && t.category != 'سداد مورد')
      .fold(0.0, (sum, t) => sum + t.amount);

  Map<String, double> get filteredExpensesByCategory {
    final map = <String, double>{};
    for (final t in dateFilteredTransactions) {
      if (t.isExpense) {
        map[t.category] = (map[t.category] ?? 0.0) + t.amount;
      }
    }
    final sorted = map.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Map.fromEntries(sorted);
  }

  /// Cashflow data for the last [monthsCount] months (oldest -> newest).
  List<MonthlyCashFlow> getMonthlyCashFlow({int monthsCount = 6}) {
    final now = DateTime.now();
    final buckets = <String, MonthlyCashFlow>{};
    final orderedKeys = <String>[];

    for (int i = monthsCount - 1; i >= 0; i--) {
      final monthDate = DateTime(now.year, now.month - i, 1);
      final key = '${monthDate.year}-${monthDate.month}';
      orderedKeys.add(key);
      buckets[key] = MonthlyCashFlow(month: monthDate, income: 0, expense: 0);
    }

    for (final tx in _transactions) {
      final key = '${tx.createdAt.year}-${tx.createdAt.month}';
      final current = buckets[key];
      if (current != null) {
        buckets[key] = MonthlyCashFlow(
          month: current.month,
          income: current.income + (tx.isIncome ? tx.amount : 0.0),
          expense: current.expense + (tx.isExpense ? tx.amount : 0.0),
        );
      }
    }

    return orderedKeys.map((k) => buckets[k]!).toList();
  }

  Future<void> addTransaction(FinancialTransaction tx) async {
    await _db.insertFinancialTransaction(tx);
    await loadTransactions();
  }

  Future<void> deleteTransaction(int id) async {
    await _db.deleteFinancialTransaction(id);
    await loadTransactions();
  }
}
