import 'package:business_manager_app/models/contact.dart';
import 'package:business_manager_app/models/currency_config.dart';
import 'package:business_manager_app/models/debt_transaction.dart';
import 'package:business_manager_app/models/invoice.dart';
import 'package:business_manager_app/models/product.dart';
import 'package:business_manager_app/utils/export_helper.dart';
import 'package:business_manager_app/utils/formatters.dart';
import 'package:business_manager_app/utils/whatsapp_helper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Product calculations', () {
    test('calculates profit, margin, stock value, and low stock flag', () {
      final now = DateTime.now();
      final product = Product(
        id: 1,
        name: 'أرز بسمتي',
        category: 'مواد غذائية',
        purchasePrice: 4000,
        sellingPrice: 5000,
        quantity: 4,
        lowStockThreshold: 5,
        createdAt: now,
        updatedAt: now,
      );

      expect(product.profitPerUnit, 1000);
      expect(product.profitMarginPercent, 25.0);
      expect(product.grossMarginPercent, 20.0);
      expect(product.totalCostValue, 16000);
      expect(product.totalSellingValue, 20000);
      expect(product.isLowStock, isTrue);
      expect(product.isOutOfStock, isFalse);
    });
  });

  group('Currency formatting', () {
    test('formats YER, SAR, USD, EGP accurately', () {
      expect(
        AppFormatters.formatMoney(15000, CurrencyConfig.byCode('YER')),
        '15,000 ر.ي',
      );
      expect(
        AppFormatters.formatMoney(125.5, CurrencyConfig.byCode('SAR')),
        '125.50 ر.س',
      );
      expect(
        AppFormatters.formatMoney(49.99, CurrencyConfig.byCode('USD')),
        '\$49.99',
      );
      expect(
        AppFormatters.formatMoney(2000, CurrencyConfig.byCode('EGP')),
        '2,000 ج.م',
      );
    });
  });

  group('WhatsApp helper', () {
    test('normalizes international phone numbers', () {
      expect(WhatsAppHelper.normalizePhone('+967 771-234-567'), '967771234567');
      expect(WhatsAppHelper.normalizePhone('00966501234567'), '966501234567');
    });

    test('builds Arabic invoice message with items and totals', () {
      final inv = Invoice(
        id: 1,
        invoiceNumber: 'INV-20261223-0001',
        paymentType: PaymentType.cash,
        customerName: 'أحمد علي',
        totalAmount: 10000,
        totalCost: 8000,
        totalProfit: 2000,
        createdAt: DateTime(2026, 12, 23, 14, 30),
        items: const [
          InvoiceItem(
            productName: 'زيت طبخ',
            quantity: 4,
            purchasePrice: 2000,
            sellingPrice: 2500,
            subtotal: 10000,
            profit: 2000,
          ),
        ],
      );

      final msg = WhatsAppHelper.buildInvoiceMessage(
        invoice: inv,
        currency: CurrencyConfig.byCode('YER'),
        businessName: 'متجر النور',
      );

      expect(msg, contains('متجر النور'));
      expect(msg, contains('INV-20261223-0001'));
      expect(msg, contains('زيت طبخ'));
      expect(msg, contains('10,000 ر.ي'));
    });

    test('builds supplier debt reminder without interpolation bugs', () {
      final supplier = Contact(
        id: 2,
        name: 'شركة النور',
        phone: '967773456789',
        type: ContactType.supplier,
        balance: 45000,
        createdAt: DateTime(2026, 12, 1),
      );

      final msg = WhatsAppHelper.buildDebtReminderMessage(
        contact: supplier,
        currency: CurrencyConfig.byCode('YER'),
        businessName: 'متجري',
      );

      expect(msg, contains('شركة النور'));
      expect(msg, isNot(contains('Instance of')));
      expect(msg, contains('45,000 ر.ي'));
    });
  });

  group('ExportHelper reports & statements', () {
    test('computes chronological running balance with opening balance', () {
      final txs = [
        DebtTransaction(
          id: 2,
          contactId: 1,
          type: DebtTransactionType.payment,
          amount: 4000,
          note: 'دفعة أولى',
          createdAt: DateTime(2026, 12, 5, 12, 0),
        ),
        DebtTransaction(
          id: 1,
          contactId: 1,
          type: DebtTransactionType.debt,
          amount: 10000,
          note: 'فاتورة آجلة',
          createdAt: DateTime(2026, 12, 2, 10, 0),
        ),
      ];

      final lines = ExportHelper.buildStatementLines(txs, openingBalance: 2000);
      expect(lines.length, 2);
      expect(lines[0].runningBalance, 12000);
      expect(lines[1].runningBalance, 8000);
    });

    test('exports Excel-ready CSV with UTF-8 BOM and Arabic headers', () {
      final contact = Contact(
        id: 1,
        name: 'أحمد الصالح',
        phone: '967771234567',
        type: ContactType.customer,
        balance: 8000,
        createdAt: DateTime(2026, 12, 1),
      );
      final csv = ExportHelper.buildAccountStatementCsv(
        contact: contact,
        lines: const [],
        openingBalance: 0,
        closingBalance: 8000,
        currency: CurrencyConfig.byCode('YER'),
      );

      expect(csv.startsWith('\uFEFF'), isTrue);
      expect(csv, contains('كشف حساب'));
      expect(csv, contains('الرصيد التراكمي'));
      expect(csv, contains('أحمد الصالح'));
    });

    test('generates printable RTL HTML account statement safely', () {
      final contact = Contact(
        id: 1,
        name: 'مؤسسة <الأمل>',
        phone: '967771234567',
        type: ContactType.customer,
        balance: 5000,
        createdAt: DateTime(2026, 12, 1),
      );
      final html = ExportHelper.buildAccountStatementHtml(
        contact: contact,
        lines: const [],
        openingBalance: 0,
        totalDebts: 5000,
        totalPayments: 0,
        closingBalance: 5000,
        periodLabel: 'هذا الشهر',
        currency: CurrencyConfig.byCode('SAR'),
        businessName: 'متجر التميز',
      );

      expect(html, contains('dir="rtl"'));
      expect(html, contains('&lt;الأمل&gt;'));
      expect(html, contains('window.print()'));
    });
  });
}
