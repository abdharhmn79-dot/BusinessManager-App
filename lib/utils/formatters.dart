import 'package:intl/intl.dart';

import '../models/currency_config.dart';

class AppFormatters {
  static const List<String> _arabicMonths = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  static String formatMoney(double amount, CurrencyConfig currency) {
    final isWhole = currency.decimalDigits == 0 ||
        (amount - amount.roundToDouble()).abs() < 0.005;
    final formatter = NumberFormat(isWhole ? '#,##0' : '#,##0.00', 'en_US');
    final formatted = formatter.format(amount);
    if (currency.code == 'USD') {
      return '${currency.symbol}$formatted';
    }
    return '$formatted ${currency.symbol}';
  }

  static String formatNumber(double value, {int decimals = 0}) {
    final isWhole = decimals == 0 || (value - value.roundToDouble()).abs() < 0.005;
    final formatter = NumberFormat(isWhole ? '#,##0' : '#,##0.##', 'en_US');
    return formatter.format(value);
  }

  static String formatCompact(double value) {
    final abs = value.abs();
    if (abs >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(1)}M';
    }
    if (abs >= 1000) {
      final k = value / 1000;
      return k >= 10 ? '${k.toStringAsFixed(0)}K' : '${k.toStringAsFixed(1)}K';
    }
    return value.toStringAsFixed(0);
  }

  static String formatDate(DateTime dt) {
    final y = dt.year.toString();
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y/$m/$d';
  }

  static String formatTime(DateTime dt) {
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour < 12 ? 'ص' : 'م';
    return '$hour12:$minute $period';
  }

  static String formatDateTime(DateTime dt) {
    return '${formatDate(dt)} - ${formatTime(dt)}';
  }

  static String shortArabicMonth(DateTime dt) {
    return _arabicMonths[(dt.month - 1).clamp(0, 11)];
  }

  static String formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
}
