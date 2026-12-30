import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/contact.dart';
import '../models/currency_config.dart';
import '../models/debt_transaction.dart';
import '../models/financial_transaction.dart';
import '../models/invoice.dart';
import '../models/product.dart';
import 'formatters.dart';

class StatementLine {
  final DebtTransaction transaction;
  final double runningBalance;

  const StatementLine({
    required this.transaction,
    required this.runningBalance,
  });
}

class ExportHelper {
  /// UTF-8 BOM ensures Microsoft Excel opens Arabic text accurately.
  static const String _utf8Bom = '\uFEFF';

  static String _csvCell(Object? value) {
    final s = (value ?? '').toString().replaceAll('"', '""');
    return '"$s"';
  }

  static String _csvRow(List<Object?> cells) {
    return cells.map(_csvCell).join(',');
  }

  static String _htmlEscape(String input) {
    return const HtmlEscape().convert(input);
  }

  static List<StatementLine> buildStatementLines(
    List<DebtTransaction> transactions, {
    double openingBalance = 0.0,
  }) {
    final sorted = List<DebtTransaction>.from(transactions)
      ..sort((a, b) {
        final cmp = a.createdAt.compareTo(b.createdAt);
        if (cmp != 0) return cmp;
        return (a.id ?? 0).compareTo(b.id ?? 0);
      });

    double running = openingBalance;
    final lines = <StatementLine>[];
    for (final tx in sorted) {
      running += tx.isDebt ? tx.amount : -tx.amount;
      lines.add(StatementLine(transaction: tx, runningBalance: running));
    }
    return lines;
  }

  // ===================== CSV EXPORTS (EXCEL COMPATIBLE) =====================

  static String buildProductsCsv(List<Product> products) {
    final buf = StringBuffer(_utf8Bom);
    buf.writeln(_csvRow([
      'الكود SKU',
      'اسم المنتج',
      'التصنيف',
      'الوحدة',
      'سعر الشراء',
      'سعر البيع',
      'ربح الوحدة',
      'هامش الربح %',
      'الكمية المتوفرة',
      'حد التنبيه',
      'قيمة المخزون بالتكلفة',
      'قيمة المخزون بالبيع',
    ]));
    for (final prod in products) {
      buf.writeln(_csvRow([
        prod.sku,
        prod.name,
        prod.category,
        prod.unit,
        prod.purchasePrice,
        prod.sellingPrice,
        prod.profitPerUnit,
        prod.profitMarginPercent.toStringAsFixed(1),
        prod.quantity,
        prod.lowStockThreshold,
        prod.totalCostValue,
        prod.totalSellingValue,
      ]));
    }
    return buf.toString();
  }

  static String buildInvoicesCsv(List<Invoice> invoices) {
    final buf = StringBuffer(_utf8Bom);
    buf.writeln(_csvRow([
      'رقم الفاتورة',
      'التاريخ والوقت',
      'طريقة الدفع',
      'العميل',
      'عدد الأصناف',
      'المجموع قبل الخصم',
      'الخصم',
      'الإجمالي النهائي',
      'التكلفة',
      'صافي الربح',
      'ملاحظات',
    ]));
    for (final inv in invoices) {
      buf.writeln(_csvRow([
        inv.invoiceNumber,
        AppFormatters.formatDateTime(inv.createdAt),
        inv.paymentType.label,
        inv.customerName,
        inv.items.length,
        inv.subtotalBeforeDiscount,
        inv.discount,
        inv.totalAmount,
        inv.totalCost,
        inv.totalProfit,
        inv.notes,
      ]));
    }
    return buf.toString();
  }

  static String buildContactsCsv(List<Contact> contacts) {
    final buf = StringBuffer(_utf8Bom);
    buf.writeln(_csvRow([
      'النوع',
      'الاسم',
      'رقم الهاتف',
      'الرصيد المستحق',
      'ملاحظات',
      'تاريخ الإضافة',
    ]));
    for (final c in contacts) {
      buf.writeln(_csvRow([
        c.type.label,
        c.name,
        c.phone,
        c.balance,
        c.notes,
        AppFormatters.formatDate(c.createdAt),
      ]));
    }
    return buf.toString();
  }

  static String buildFinancialTransactionsCsv(
    List<FinancialTransaction> transactions,
  ) {
    final buf = StringBuffer(_utf8Bom);
    buf.writeln(_csvRow([
      'النوع',
      'التصنيف',
      'المبلغ',
      'الوصف',
      'المصدر',
      'التاريخ والوقت',
    ]));
    for (final tx in transactions) {
      buf.writeln(_csvRow([
        tx.type.label,
        tx.category,
        tx.amount,
        tx.description,
        tx.referenceType,
        AppFormatters.formatDateTime(tx.createdAt),
      ]));
    }
    return buf.toString();
  }

  static String buildAccountStatementCsv({
    required Contact contact,
    required List<StatementLine> lines,
    required double openingBalance,
    required double closingBalance,
    required CurrencyConfig currency,
  }) {
    final buf = StringBuffer(_utf8Bom);
    buf.writeln(_csvRow(['كشف حساب', contact.name, contact.type.label, contact.phone]));
    buf.writeln(_csvRow(['العملة', currency.name, currency.code, '']));
    buf.writeln(_csvRow(['الرصيد الافتتاحي', openingBalance]));
    buf.writeln();
    buf.writeln(_csvRow([
      'التاريخ والوقت',
      'نوع الحركة',
      'البيان / الملاحظة',
      'مدين (دين جديد)',
      'دائن (سداد)',
      'الرصيد التراكمي',
    ]));
    for (final line in lines) {
      final tx = line.transaction;
      buf.writeln(_csvRow([
        AppFormatters.formatDateTime(tx.createdAt),
        tx.invoiceId != null ? 'فاتورة بيع آجلة' : tx.type.label,
        tx.note,
        tx.isDebt ? tx.amount : 0,
        tx.isPayment ? tx.amount : 0,
        line.runningBalance,
      ]));
    }
    buf.writeln();
    buf.writeln(_csvRow(['الرصيد الختامي', closingBalance]));
    return buf.toString();
  }

  // ===================== PRINTABLE HTML REPORTS (A4 RTL) =====================

  static String _wrapHtmlDocument({
    required String title,
    required String businessName,
    required String businessPhone,
    required String ownerName,
    required String bodyContent,
  }) {
    final nowStr = AppFormatters.formatDateTime(DateTime.now());
    return '''<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="UTF-8">
  <title>${_htmlEscape(title)}</title>
  <style>
    * { box-sizing: border-box; }
    body {
      font-family: "Cairo", "Segoe UI", Tahoma, Arial, sans-serif;
      background: #F8FAFC;
      color: #0F172A;
      margin: 0;
      padding: 24px;
      line-height: 1.5;
    }
    .page {
      max-width: 960px;
      margin: 0 auto;
      background: #FFFFFF;
      border: 1px solid #E2E8F0;
      border-radius: 16px;
      padding: 28px 32px;
    }
    .header {
      display: flex;
      justify-content: space-between;
      align-items: flex-start;
      border-bottom: 3px solid #1E3A8A;
      padding-bottom: 16px;
      margin-bottom: 20px;
      gap: 16px;
    }
    .brand h1 {
      margin: 0 0 4px 0;
      font-size: 22px;
      color: #1E3A8A;
    }
    .brand p {
      margin: 2px 0;
      font-size: 13px;
      color: #475569;
    }
    .meta {
      text-align: left;
      font-size: 12.5px;
      color: #475569;
    }
    .report-title {
      background: #EFF6FF;
      color: #1E3A8A;
      padding: 10px 14px;
      border-radius: 10px;
      font-size: 16px;
      font-weight: 700;
      margin-bottom: 18px;
      display: flex;
      justify-content: space-between;
      align-items: center;
    }
    .grid {
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(170px, 1fr));
      gap: 12px;
      margin-bottom: 22px;
    }
    .kpi {
      border: 1px solid #E2E8F0;
      border-radius: 12px;
      padding: 12px 14px;
      background: #F8FAFC;
    }
    .kpi .label { font-size: 12px; color: #64748B; }
    .kpi .val { font-size: 18px; font-weight: 800; margin-top: 4px; color: #0F172A; }
    .kpi.green .val { color: #059669; }
    .kpi.red .val { color: #DC2626; }
    .kpi.navy .val { color: #1E3A8A; }
    h2 {
      font-size: 15px;
      color: #1E3A8A;
      margin: 22px 0 10px 0;
      border-right: 4px solid #1E3A8A;
      padding-right: 10px;
    }
    table {
      width: 100%;
      border-collapse: collapse;
      font-size: 12.5px;
      margin-bottom: 16px;
    }
    th {
      background: #1E3A8A;
      color: #FFFFFF;
      padding: 9px 10px;
      text-align: right;
      font-weight: 700;
    }
    td {
      border-bottom: 1px solid #E2E8F0;
      padding: 8px 10px;
      text-align: right;
    }
    tr:nth-child(even) td { background: #F8FAFC; }
    .amt-red { color: #DC2626; font-weight: 700; }
    .amt-green { color: #059669; font-weight: 700; }
    .amt-navy { color: #1E3A8A; font-weight: 800; }
    .footer {
      margin-top: 28px;
      padding-top: 14px;
      border-top: 1px dashed #CBD5E1;
      display: flex;
      justify-content: space-between;
      font-size: 12px;
      color: #64748B;
    }
    .print-bar {
      text-align: left;
      max-width: 960px;
      margin: 0 auto 12px auto;
    }
    .print-btn {
      background: #1E3A8A;
      color: #FFF;
      border: none;
      border-radius: 8px;
      padding: 8px 16px;
      font-size: 13px;
      font-weight: 700;
      cursor: pointer;
    }
    @page {
      size: A4 portrait;
      margin: 8mm;
    }
    @media print {
      body {
        background: #FFF !important;
        padding: 0 !important;
        margin: 0 !important;
        -webkit-print-color-adjust: exact !important;
        print-color-adjust: exact !important;
      }
      .page {
        max-width: 100% !important;
        width: 100% !important;
        border: none !important;
        border-radius: 0 !important;
        padding: 4px !important;
        box-shadow: none !important;
      }
      .print-bar { display: none !important; }
      .header { padding-bottom: 10px; margin-bottom: 12px; }
      .report-title { padding: 8px 12px; margin-bottom: 12px; font-size: 14px; }
      .grid {
        grid-template-columns: repeat(5, minmax(0, 1fr)) !important;
        gap: 8px !important;
        margin-bottom: 14px !important;
      }
      .kpi { padding: 8px 10px !important; border-radius: 8px !important; }
      .kpi .label { font-size: 10.5px !important; }
      .kpi .val { font-size: 13.5px !important; white-space: nowrap !important; }
      h2 { font-size: 13.5px !important; margin: 14px 0 8px 0 !important; }
      table { font-size: 11px !important; }
      thead { display: table-header-group; }
      tr { break-inside: avoid; page-break-inside: avoid; }
      th { padding: 6px 7px !important; white-space: nowrap !important; }
      td { padding: 5px 7px !important; }
      td:first-child, .amt-red, .amt-green, .amt-navy { white-space: nowrap !important; }
      .footer { margin-top: 16px; padding-top: 10px; font-size: 11px; }
    }
  </style>
</head>
<body>
  <div class="print-bar">
    <button class="print-btn" onclick="window.print()">طباعة / حفظ كملف PDF</button>
  </div>
  <div class="page">
    <div class="header">
      <div class="brand">
        <h1>${_htmlEscape(businessName)}</h1>
        ${ownerName.isNotEmpty ? '<p>المالك: ${_htmlEscape(ownerName)}</p>' : ''}
        ${businessPhone.isNotEmpty ? '<p dir="ltr" style="text-align:right">📞 ${_htmlEscape(businessPhone)}</p>' : ''}
      </div>
      <div class="meta">
        <div><strong>تاريخ الإصدار:</strong> $nowStr</div>
        <div>نظام إدارة المشاريع التجارية والمخزون والديون</div>
      </div>
    </div>
    $bodyContent
    <div class="footer">
      <div>توقيع المحاسب / المسؤول: ____________________</div>
      <div>تم التوليد محلياً بدون إنترنت</div>
    </div>
  </div>
</body>
</html>''';
  }

  static String buildAccountStatementHtml({
    required Contact contact,
    required List<StatementLine> lines,
    required double openingBalance,
    required double totalDebts,
    required double totalPayments,
    required double closingBalance,
    required String periodLabel,
    required CurrencyConfig currency,
    required String businessName,
    String ownerName = '',
    String businessPhone = '',
  }) {
    String fmt(double v) => AppFormatters.formatMoney(v, currency);
    final rowsHtml = StringBuffer();
    if (lines.isEmpty) {
      rowsHtml.writeln(
        '<tr><td colspan="6" style="text-align:center;color:#64748B;padding:18px;">لا توجد حركات خلال هذه الفترة</td></tr>',
      );
    } else {
      for (final line in lines) {
        final tx = line.transaction;
        rowsHtml.writeln('''
<tr>
  <td>${_htmlEscape(AppFormatters.formatDateTime(tx.createdAt))}</td>
  <td>${_htmlEscape(tx.invoiceId != null ? 'فاتورة بيع آجلة' : tx.type.label)}</td>
  <td>${_htmlEscape(tx.note.isEmpty ? '-' : tx.note)}</td>
  <td class="${tx.isDebt ? 'amt-red' : ''}">${tx.isDebt ? fmt(tx.amount) : '-'}</td>
  <td class="${tx.isPayment ? 'amt-green' : ''}">${tx.isPayment ? fmt(tx.amount) : '-'}</td>
  <td class="amt-navy">${fmt(line.runningBalance)}</td>
</tr>''');
      }
    }

    final body = '''
<div class="report-title">
  <span>كشف حساب ${contact.type.label}: ${_htmlEscape(contact.name)}</span>
  <span style="font-size:12.5px;font-weight:600;">الفترة: ${_htmlEscape(periodLabel)}</span>
</div>
<div class="grid">
  <div class="kpi">
    <div class="label">الهاتف</div>
    <div class="val" style="font-size:15px;" dir="ltr">${_htmlEscape(contact.phone.isEmpty ? '-' : contact.phone)}</div>
  </div>
  <div class="kpi">
    <div class="label">الرصيد الافتتاحي</div>
    <div class="val">${fmt(openingBalance)}</div>
  </div>
  <div class="kpi red">
    <div class="label">إجمالي الديون</div>
    <div class="val">${fmt(totalDebts)}</div>
  </div>
  <div class="kpi green">
    <div class="label">إجمالي السداد</div>
    <div class="val">${fmt(totalPayments)}</div>
  </div>
  <div class="kpi navy">
    <div class="label">${contact.isCustomer ? 'الرصيد المستحق لنا' : 'الرصيد المستحق علينا'}</div>
    <div class="val">${fmt(closingBalance)}</div>
  </div>
</div>
<h2>تفاصيل الحركات المالية</h2>
<table>
  <thead>
    <tr>
      <th>التاريخ والوقت</th>
      <th>النوع</th>
      <th>البيان</th>
      <th>مدين (دين)</th>
      <th>دائن (سداد)</th>
      <th>الرصيد التراكمي</th>
    </tr>
  </thead>
  <tbody>
    $rowsHtml
  </tbody>
</table>
''';

    return _wrapHtmlDocument(
      title: 'كشف حساب - ${contact.name}',
      businessName: businessName,
      ownerName: ownerName,
      businessPhone: businessPhone,
      bodyContent: body,
    );
  }

  static String buildProfitLossReportHtml({
    required String periodLabel,
    required double totalSales,
    required double totalCost,
    required double grossProfit,
    required double extraIncome,
    required double operatingExpenses,
    required double netProfit,
    required double inventoryCostValue,
    required double inventorySellingValue,
    required double customerDebts,
    required double supplierDebts,
    required List<Invoice> invoices,
    required Map<String, double> expensesByCategory,
    required CurrencyConfig currency,
    required String businessName,
    String ownerName = '',
    String businessPhone = '',
  }) {
    String fmt(double v) => AppFormatters.formatMoney(v, currency);

    final expRows = expensesByCategory.isEmpty
        ? '<tr><td colspan="2" style="text-align:center;color:#64748B;">لا توجد مصاريف خلال الفترة</td></tr>'
        : expensesByCategory.entries
            .map((e) =>
                '<tr><td>${_htmlEscape(e.key)}</td><td class="amt-red">${fmt(e.value)}</td></tr>')
            .join('\n');

    final invRows = invoices.isEmpty
        ? '<tr><td colspan="6" style="text-align:center;color:#64748B;">لا توجد فواتير خلال الفترة</td></tr>'
        : invoices
            .take(50)
            .map((inv) => '''
<tr>
  <td>${_htmlEscape(inv.invoiceNumber)}</td>
  <td>${_htmlEscape(AppFormatters.formatDate(inv.createdAt))}</td>
  <td>${_htmlEscape(inv.customerName.isEmpty ? '-' : inv.customerName)}</td>
  <td>${_htmlEscape(inv.paymentType.label)}</td>
  <td class="amt-navy">${fmt(inv.totalAmount)}</td>
  <td class="amt-green">${fmt(inv.totalProfit)}</td>
</tr>''')
            .join('\n');

    final body = '''
<div class="report-title">
  <span>التقرير المالي الشامل (الأرباح والخسائر والميزانية)</span>
  <span style="font-size:12.5px;font-weight:600;">الفترة: ${_htmlEscape(periodLabel)}</span>
</div>
<div class="grid">
  <div class="kpi navy">
    <div class="label">إجمالي المبيعات</div>
    <div class="val">${fmt(totalSales)}</div>
  </div>
  <div class="kpi">
    <div class="label">تكلفة البضاعة المباعة</div>
    <div class="val">${fmt(totalCost)}</div>
  </div>
  <div class="kpi green">
    <div class="label">أرباح المبيعات</div>
    <div class="val">${fmt(grossProfit)}</div>
  </div>
  <div class="kpi green">
    <div class="label">إيرادات إضافية</div>
    <div class="val">${fmt(extraIncome)}</div>
  </div>
  <div class="kpi red">
    <div class="label">المصاريف التشغيلية</div>
    <div class="val">${fmt(operatingExpenses)}</div>
  </div>
  <div class="kpi ${netProfit >= 0 ? 'green' : 'red'}">
    <div class="label">صافي الربح</div>
    <div class="val">${fmt(netProfit)}</div>
  </div>
</div>

<h2>ملخص المركز المالي والمخزون</h2>
<div class="grid">
  <div class="kpi navy">
    <div class="label">رأس المال بالبضائع (بالتكلفة)</div>
    <div class="val">${fmt(inventoryCostValue)}</div>
  </div>
  <div class="kpi">
    <div class="label">القيمة البيعية المتوقعة للمخزون</div>
    <div class="val">${fmt(inventorySellingValue)}</div>
  </div>
  <div class="kpi green">
    <div class="label">ديون لنا (العملاء)</div>
    <div class="val">${fmt(customerDebts)}</div>
  </div>
  <div class="kpi red">
    <div class="label">ديون علينا (الموردين)</div>
    <div class="val">${fmt(supplierDebts)}</div>
  </div>
</div>

<h2>توزيع المصاريف حسب الفئة</h2>
<table>
  <thead>
    <tr><th>الفئة</th><th>الإجمالي</th></tr>
  </thead>
  <tbody>$expRows</tbody>
</table>

<h2>ملخص الفواتير (${invoices.length} فاتورة)</h2>
<table>
  <thead>
    <tr>
      <th>رقم الفاتورة</th>
      <th>التاريخ</th>
      <th>العميل</th>
      <th>طريقة الدفع</th>
      <th>الإجمالي</th>
      <th>صافي الربح</th>
    </tr>
  </thead>
  <tbody>$invRows</tbody>
</table>
''';

    return _wrapHtmlDocument(
      title: 'التقرير المالي الشامل - $periodLabel',
      businessName: businessName,
      ownerName: ownerName,
      businessPhone: businessPhone,
      bodyContent: body,
    );
  }

  // ===================== FILE SAVE & OPEN HELPERS =====================

  static String sanitizeFileName(String name) {
    return name.replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '_');
  }

  static Future<String> saveBytesWithDialog({
    required String fileName,
    required Uint8List bytes,
    required String extension,
    String dialogTitle = 'حفظ الملف',
  }) async {
    try {
      final savedUri = await FilePicker.saveFile(
        fileName: fileName,
        bytes: bytes,
        dialogTitle: dialogTitle,
        windowsOptions: WindowsOptions(saveExtensions: [extension]),
      );
      if (savedUri != null) {
        return savedUri.scheme == 'file'
            ? savedUri.toFilePath()
            : savedUri.toString();
      }
    } catch (_) {
      // Fallback below writes to Documents directory
    }

    final docsDir = await getApplicationDocumentsDirectory();
    final exportDir = Directory(p.join(docsDir.path, 'BusinessManagerExports'));
    if (!await exportDir.exists()) {
      await exportDir.create(recursive: true);
    }
    final file = File(p.join(exportDir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  static Future<String> saveTextWithDialog({
    required String fileName,
    required String content,
    required String extension,
    String dialogTitle = 'حفظ التقرير',
  }) async {
    return saveBytesWithDialog(
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(content)),
      extension: extension,
      dialogTitle: dialogTitle,
    );
  }

  static Future<File> writeTempReportFile({
    required String fileName,
    required String content,
  }) async {
    final docsDir = await getApplicationDocumentsDirectory();
    final exportDir = Directory(p.join(docsDir.path, 'BusinessManagerExports'));
    if (!await exportDir.exists()) {
      await exportDir.create(recursive: true);
    }
    final file = File(p.join(exportDir.path, fileName));
    return file.writeAsString(content, flush: true);
  }

  static Future<bool> openFileInBrowser(String filePath) async {
    if (Platform.isAndroid || Platform.isIOS) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(filePath)],
          text: 'تقرير / كشف حساب (افتحه في المتصفح للطباعة أو الحفظ PDF)',
        ),
      );
      return true;
    }
    final uri = Uri.file(filePath);
    if (await canLaunchUrl(uri)) {
      return launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    return false;
  }

  static Future<void> shareOrRevealFile(String filePath, {String? text}) async {
    if (Platform.isWindows) {
      await openFileInBrowser(p.dirname(filePath));
      return;
    }
    await SharePlus.instance.share(
      ShareParams(files: [XFile(filePath)], text: text),
    );
  }

  static Future<File?> pickBackupFile({
    List<String> allowedExtensions = const ['json', 'db'],
  }) async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'اختر ملف النسخة الاحتياطية',
      type: FileType.custom,
      allowedExtensions: allowedExtensions,
    );
    if (files.isEmpty) return null;
    final path = files.first.path;
    if (path == null) return null;
    return File(path);
  }
}
