import 'package:flutter/foundation.dart';

import '../database/database_helper.dart';
import '../models/product.dart';

class InventoryProvider extends ChangeNotifier {
  final DatabaseHelper _db = DatabaseHelper.instance;

  List<Product> _products = [];
  bool _isLoading = false;
  String _searchQuery = '';
  String _selectedCategory = 'الكل';
  bool _onlyLowStock = false;

  List<Product> get allProducts => _products;
  bool get isLoading => _isLoading;
  String get searchQuery => _searchQuery;
  String get selectedCategory => _selectedCategory;
  bool get onlyLowStock => _onlyLowStock;

  List<String> get categories {
    final set = <String>{'الكل'};
    for (final p in _products) {
      if (p.category.trim().isNotEmpty) {
        set.add(p.category.trim());
      }
    }
    return set.toList();
  }

  List<String> get uniqueCategories {
    final set = <String>{
      'عام',
      'مواد غذائية',
      'إلكترونيات',
      'ملابس',
      'منظفات',
      'مستحضرات تجميل',
      'أدوات منزلية',
      'قرطاسية',
    };
    for (final p in _products) {
      if (p.category.trim().isNotEmpty) {
        set.add(p.category.trim());
      }
    }
    return set.toList();
  }

  List<Product> get filteredProducts {
    return _products.where((p) {
      if (_onlyLowStock && !p.isLowStock) return false;
      if (_selectedCategory != 'الكل' && p.category != _selectedCategory) {
        return false;
      }
      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.trim().toLowerCase();
        return p.name.toLowerCase().contains(q) ||
            p.category.toLowerCase().contains(q) ||
            p.sku.toLowerCase().contains(q);
      }
      return true;
    }).toList();
  }

  List<Product> get lowStockProducts =>
      _products.where((p) => p.isLowStock).toList();

  int get lowStockCount => lowStockProducts.length;
  int get totalUnits => _products.fold(0, (sum, p) => sum + p.quantity);

  double get totalInventoryCostValue =>
      _products.fold(0.0, (sum, p) => sum + p.totalCostValue);

  double get totalInventorySellingValue =>
      _products.fold(0.0, (sum, p) => sum + p.totalSellingValue);

  Future<void> loadProducts() async {
    _isLoading = true;
    notifyListeners();
    try {
      _products = await _db.getProducts();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void setSelectedCategory(String category) {
    _selectedCategory = category;
    notifyListeners();
  }

  void toggleOnlyLowStock(bool value) {
    _onlyLowStock = value;
    notifyListeners();
  }

  void clearFilters() {
    _searchQuery = '';
    _selectedCategory = 'الكل';
    _onlyLowStock = false;
    notifyListeners();
  }

  Future<void> addProduct(Product product) async {
    await _db.insertProduct(product);
    await loadProducts();
  }

  Future<void> updateProduct(Product product) async {
    await _db.updateProduct(product.copyWith(updatedAt: DateTime.now()));
    await loadProducts();
  }

  Future<void> deleteProduct(int id) async {
    await _db.deleteProduct(id);
    await loadProducts();
  }

  Future<void> adjustStock(int productId, int delta) async {
    await _db.adjustProductStock(productId, delta);
    await loadProducts();
  }
}
