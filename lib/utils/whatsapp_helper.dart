import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/contact.dart';
import '../models/currency_config.dart';
import '../models/debt_transaction.dart';
import '../models/invoice.dart';
import 'formatters.dart';

class WhatsAppHelper {
  /// Cleans a phone number into international digits format for wa.me links.
  static String normalizePhone(String rawPhone) {
    var digits = rawPhone.replaceAll(RegExp(r'[^\d+]'), '');
    if (digits.startsWith('+')) {
      digits = digits.substring(1);
    }
    if (digits.startsWith('00')) {
      digits = digits.substring(2);
    }
    return digits;
  }

  static String buildInvoiceMessage({
    required Invoice invoice,
    required CurrencyConfig currency,
    required String businessName,
    String businessPhone = '',
  }) {
    final buf = StringBuffer();
    buf.writeln('🧾 *$businessName*');
    if (businessPhone.isNotEmpty) {
      buf.writeln('📞 $businessPhone');
    }
    buf.writeln('━━━━━━━━━━━━━━');
    buf.writeln('رقم الفاتورة: ${invoice.invoiceNumber}');
    buf.writeln('التاريخ: ${AppFormatters.formatDateTime(invoice.createdAt)}');
    buf.writeln('طريقة الدفع: ${invoice.paymentType.label}');
    if (invoice.customerName.isNotEmpty) {
      buf.writeln('العميل: ${invoice.customerName}');
    }
    buf.writeln('━━━━━━━━━━━━━━');
    buf.writeln('*الأصناف:*');
    for (final item in invoice.items) {
      buf.writeln(
        '• ${item.productName}\n'
        '  ${item.quantity} × ${AppFormatters.formatMoney(item.sellingPrice, currency)} = ${AppFormatters.formatMoney(item.subtotal, currency)}',
      );
    }
    buf.writeln('━━━━━━━━━━━━━━');
    if (invoice.discount > 0) {
      buf.writeln(
        'المجموع قبل الخصم: ${AppFormatters.formatMoney(invoice.subtotalBeforeDiscount, currency)}',
      );
      buf.writeln(
        'الخصم: ${AppFormatters.formatMoney(invoice.discount, currency)}',
      );
    }
    buf.writeln(
      '✅ *الإجمالي المطلوب: ${AppFormatters.formatMoney(invoice.totalAmount, currency)}*',
    );
    if (invoice.notes.isNotEmpty) {
      buf.writeln('ملاحظات: ${invoice.notes}');
    }
    buf.writeln('\nشكراً لتعاملكم معنا 🌹');
    return buf.toString();
  }

  static String buildDebtReminderMessage({
    required Contact contact,
    required CurrencyConfig currency,
    required String businessName,
  }) {
    final amountStr = AppFormatters.formatMoney(contact.balance, currency);
    if (contact.isCustomer) {
      return 'السلام عليكم أخي *${contact.name}*،\n'
          'تحية طيبة من *$businessName*.\n\n'
          'نود تذكيركم بلطف بأن الرصيد المستحق عليكم هو:\n'
          '💰 *$amountStr*\n\n'
          'شاكرين لكم حسن تعاونكم واهتمامكم 🌹';
    } else {
      return 'السلام عليكم السادة *${contact.name}*،\n'
          'تحية طيبة من *$businessName*.\n\n'
          'المبلغ المتبقي لكم في حسابنا حسب كشف الحساب هو:\n'
          '💰 *$amountStr*\n\n'
          'مع خالص التحية والتقدير.';
    }
  }

  static String buildStatementMessage({
    required Contact contact,
    required List<DebtTransaction> transactions,
    required CurrencyConfig currency,
    required String businessName,
  }) {
    final buf = StringBuffer();
    buf.writeln('📒 *كشف حساب - $businessName*');
    buf.writeln('━━━━━━━━━━━━━━');
    buf.writeln('${contact.type.label}: *${contact.name}*');
    if (contact.phone.isNotEmpty) buf.writeln('الهاتف: ${contact.phone}');
    buf.writeln(
      'تاريخ الكشف: ${AppFormatters.formatDateTime(DateTime.now())}',
    );
    buf.writeln('━━━━━━━━━━━━━━');

    if (transactions.isEmpty) {
      buf.writeln('لا توجد حركات مسجلة.');
    } else {
      for (final tx in transactions.take(20)) {
        final icon = tx.isDebt ? '🔴' : '🟢';
        buf.writeln(
          '$icon ${tx.type.label}: ${AppFormatters.formatMoney(tx.amount, currency)}',
        );
        buf.writeln('   ${AppFormatters.formatDate(tx.createdAt)}'
            '${tx.note.isNotEmpty ? " - ${tx.note}" : ""}');
      }
      if (transactions.length > 20) {
        buf.writeln('... (+${transactions.length - 20} حركة سابقة)');
      }
    }

    buf.writeln('━━━━━━━━━━━━━━');
    buf.writeln(
      '${contact.isCustomer ? "الرصيد المستحق لنا" : "الرصيد المستحق علينا"}: *${AppFormatters.formatMoney(contact.balance, currency)}*',
    );
    return buf.toString();
  }

  static Future<void> shareText(String text, {String? subject}) async {
    await SharePlus.instance.share(
      ShareParams(text: text, subject: subject),
    );
  }

  static Future<void> shareFile(String filePath, {String? text}) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(filePath)],
        text: text,
      ),
    );
  }

  /// Opens WhatsApp chat directly using `wa.me` with pre-filled text.
  /// Falls back to system share sheet if WhatsApp cannot be launched.
  static Future<bool> openWhatsAppChat({
    required String phone,
    required String message,
  }) async {
    final normalized = normalizePhone(phone);
    if (normalized.isEmpty) {
      await shareText(message);
      return true;
    }

    final encoded = Uri.encodeComponent(message);
    final waUrl = Uri.parse('https://wa.me/$normalized?text=$encoded');

    if (await canLaunchUrl(waUrl)) {
      return launchUrl(waUrl, mode: LaunchMode.externalApplication);
    }

    final deepLink = Uri.parse('whatsapp://send?phone=$normalized&text=$encoded');
    if (await canLaunchUrl(deepLink)) {
      return launchUrl(deepLink, mode: LaunchMode.externalApplication);
    }

    return false;
  }

  static Future<bool> makePhoneCall(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (cleaned.isEmpty) return false;
    final telUri = Uri(scheme: 'tel', path: cleaned);
    if (await canLaunchUrl(telUri)) {
      return launchUrl(telUri);
    }
    return false;
  }
}
