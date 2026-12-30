import 'package:flutter/foundation.dart';

import '../database/database_helper.dart';
import '../models/currency_config.dart';

class SettingsProvider extends ChangeNotifier {
  final DatabaseHelper _db = DatabaseHelper.instance;

  CurrencyConfig _currency = CurrencyConfig.byCode('YER');
  String _businessName = 'متجري التجاري';
  String _ownerName = '';
  String _businessPhone = '';
  bool _isLoaded = false;

  CurrencyConfig get currency => _currency;
  String get businessName => _businessName;
  String get ownerName => _ownerName;
  String get businessPhone => _businessPhone;
  bool get isLoaded => _isLoaded;

  Future<void> loadSettings() async {
    final map = await _db.getAllSettings();
    _currency = CurrencyConfig.byCode(map['currency'] ?? 'YER');
    _businessName = (map['business_name']?.trim().isNotEmpty ?? false)
        ? map['business_name']!.trim()
        : 'متجري التجاري';
    _ownerName = map['owner_name'] ?? '';
    _businessPhone = map['business_phone'] ?? '';
    _isLoaded = true;
    notifyListeners();
  }

  Future<void> setCurrency(String code) async {
    _currency = CurrencyConfig.byCode(code);
    await _db.setSetting('currency', _currency.code);
    notifyListeners();
  }

  Future<void> updateProfile({
    required String businessName,
    required String ownerName,
    required String businessPhone,
  }) async {
    _businessName = businessName.trim().isEmpty
        ? 'متجري التجاري'
        : businessName.trim();
    _ownerName = ownerName.trim();
    _businessPhone = businessPhone.trim();

    await _db.setSetting('business_name', _businessName);
    await _db.setSetting('owner_name', _ownerName);
    await _db.setSetting('business_phone', _businessPhone);
    notifyListeners();
  }
}
