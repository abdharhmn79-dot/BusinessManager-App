import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/contact.dart';
import '../models/debt_transaction.dart';
import '../models/financial_transaction.dart';
import '../models/invoice.dart';
import '../models/product.dart';

class SyncMergeResult {
  final int productsAdded;
  final int contactsAdded;
  final int invoicesAdded;
  final int debtTransactionsAdded;
  final int financialTransactionsAdded;

  const SyncMergeResult({
    this.productsAdded = 0,
    this.contactsAdded = 0,
    this.invoicesAdded = 0,
    this.debtTransactionsAdded = 0,
    this.financialTransactionsAdded = 0,
  });

  int get totalAdded =>
      productsAdded +
      contactsAdded +
      invoicesAdded +
      debtTransactionsAdded +
      financialTransactionsAdded;
}

class DatabaseHelper {
  DatabaseHelper._internal();
  static final DatabaseHelper instance = DatabaseHelper._internal();

  static const String _dbName = 'business_manager.db';
  static const int _dbVersion = 1;

  Database? _database;

  Future<Database> get database async {
    if (_database != null && _database!.isOpen) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<String> getDatabaseFilePath() async {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      final supportDir = await getApplicationSupportDirectory();
      final appDir = Directory(p.join(supportDir.path, 'BusinessManager'));
      if (!await appDir.exists()) {
        await appDir.create(recursive: true);
      }
      return p.join(appDir.path, _dbName);
    }
    final dbDir = await getDatabasesPath();
    return p.join(dbDir, _dbName);
  }

  Future<void> closeDatabase() async {
    if (_database != null && _database!.isOpen) {
      await _database!.close();
    }
    _database = null;
  }

  Future<Database> _initDatabase() async {
    final path = await getDatabaseFilePath();
    return openDatabase(
      path,
      version: _dbVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _onCreate,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'عام',
        purchase_price REAL NOT NULL DEFAULT 0,
        selling_price REAL NOT NULL DEFAULT 0,
        quantity INTEGER NOT NULL DEFAULT 0,
        low_stock_threshold INTEGER NOT NULL DEFAULT 5,
        unit TEXT NOT NULL DEFAULT 'قطعة',
        sku TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE contacts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT NOT NULL DEFAULT '',
        type TEXT NOT NULL CHECK(type IN ('customer', 'supplier')),
        notes TEXT NOT NULL DEFAULT '',
        balance REAL NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE invoices (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice_number TEXT NOT NULL UNIQUE,
        payment_type TEXT NOT NULL CHECK(payment_type IN ('cash', 'credit')),
        customer_id INTEGER,
        customer_name TEXT NOT NULL DEFAULT '',
        total_amount REAL NOT NULL DEFAULT 0,
        total_cost REAL NOT NULL DEFAULT 0,
        total_profit REAL NOT NULL DEFAULT 0,
        discount REAL NOT NULL DEFAULT 0,
        notes TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        FOREIGN KEY (customer_id) REFERENCES contacts(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE invoice_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice_id INTEGER NOT NULL,
        product_id INTEGER,
        product_name TEXT NOT NULL,
        quantity INTEGER NOT NULL,
        purchase_price REAL NOT NULL,
        selling_price REAL NOT NULL,
        subtotal REAL NOT NULL,
        profit REAL NOT NULL,
        FOREIGN KEY (invoice_id) REFERENCES invoices(id) ON DELETE CASCADE,
        FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE debt_transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        contact_id INTEGER NOT NULL,
        type TEXT NOT NULL CHECK(type IN ('debt', 'payment')),
        amount REAL NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        invoice_id INTEGER,
        created_at TEXT NOT NULL,
        FOREIGN KEY (contact_id) REFERENCES contacts(id) ON DELETE CASCADE,
        FOREIGN KEY (invoice_id) REFERENCES invoices(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE financial_transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL CHECK(type IN ('income', 'expense')),
        category TEXT NOT NULL,
        amount REAL NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        reference_type TEXT NOT NULL DEFAULT 'manual',
        reference_id INTEGER,
        created_at TEXT NOT NULL
      )
    ''');

    // Indexes for fast filtering and lookups
    await db.execute('CREATE INDEX idx_products_name ON products(name)');
    await db.execute('CREATE INDEX idx_contacts_type ON contacts(type)');
    await db.execute(
        'CREATE INDEX idx_debt_tx_contact ON debt_transactions(contact_id)');
    await db.execute(
        'CREATE INDEX idx_invoice_items_inv ON invoice_items(invoice_id)');
    await db.execute(
        'CREATE INDEX idx_fin_tx_created ON financial_transactions(created_at)');
    await db.execute(
        'CREATE INDEX idx_invoices_created ON invoices(created_at)');

    // Default settings
    await db.insert('settings', {'key': 'currency', 'value': 'YER'});
    await db.insert('settings', {'key': 'business_name', 'value': 'متجري التجاري'});
    await db.insert('settings', {'key': 'owner_name', 'value': ''});
    await db.insert('settings', {'key': 'business_phone', 'value': ''});
  }

  // ===================== SETTINGS =====================

  Future<Map<String, String>> getAllSettings() async {
    final db = await database;
    final rows = await db.query('settings');
    return {
      for (final r in rows) r['key'] as String: r['value'] as String,
    };
  }

  Future<void> setSetting(String key, String value) async {
    final db = await database;
    await db.insert(
      'settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ===================== PRODUCTS =====================

  Future<List<Product>> getProducts() async {
    final db = await database;
    final rows = await db.query('products', orderBy: 'name ASC');
    return rows.map(Product.fromMap).toList();
  }

  Future<int> insertProduct(Product product) async {
    final db = await database;
    return db.insert('products', product.toMap());
  }

  Future<int> updateProduct(Product product) async {
    final db = await database;
    return db.update(
      'products',
      product.toMap(),
      where: 'id = ?',
      whereArgs: [product.id],
    );
  }

  Future<int> deleteProduct(int id) async {
    final db = await database;
    return db.delete('products', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> adjustProductStock(int productId, int delta) async {
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'products',
        columns: ['quantity'],
        where: 'id = ?',
        whereArgs: [productId],
      );
      if (rows.isEmpty) return;
      final current = (rows.first['quantity'] as num).toInt();
      final next = (current + delta).clamp(0, 100000000);
      await txn.update(
        'products',
        {
          'quantity': next,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [productId],
      );
    });
  }

  // ===================== CONTACTS =====================

  Future<List<Contact>> getContacts({ContactType? type}) async {
    final db = await database;
    final rows = type == null
        ? await db.query('contacts', orderBy: 'balance DESC, name ASC')
        : await db.query(
            'contacts',
            where: 'type = ?',
            whereArgs: [type.value],
            orderBy: 'balance DESC, name ASC',
          );
    return rows.map(Contact.fromMap).toList();
  }

  Future<Contact?> getContactById(int id) async {
    final db = await database;
    final rows = await db.query('contacts', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return Contact.fromMap(rows.first);
  }

  Future<int> insertContact(Contact contact, {double initialDebt = 0.0}) async {
    final db = await database;
    return db.transaction((txn) async {
      final now = DateTime.now();
      final id = await txn.insert(
        'contacts',
        contact.copyWith(balance: initialDebt > 0 ? initialDebt : 0.0).toMap(),
      );
      if (initialDebt > 0) {
        await txn.insert(
          'debt_transactions',
          DebtTransaction(
            contactId: id,
            type: DebtTransactionType.debt,
            amount: initialDebt,
            note: 'رصيد افتتاحي',
            createdAt: now,
          ).toMap(),
        );
      }
      return id;
    });
  }

  Future<int> updateContact(Contact contact) async {
    final db = await database;
    return db.update(
      'contacts',
      {
        'name': contact.name,
        'phone': contact.phone,
        'notes': contact.notes,
      },
      where: 'id = ?',
      whereArgs: [contact.id],
    );
  }

  Future<int> deleteContact(int id) async {
    final db = await database;
    return db.delete('contacts', where: 'id = ?', whereArgs: [id]);
  }

  // ===================== DEBT TRANSACTIONS =====================

  Future<List<DebtTransaction>> getDebtTransactions(int contactId) async {
    final db = await database;
    final rows = await db.query(
      'debt_transactions',
      where: 'contact_id = ?',
      whereArgs: [contactId],
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(DebtTransaction.fromMap).toList();
  }

  Future<void> addDebtTransaction({
    required Contact contact,
    required DebtTransactionType type,
    required double amount,
    required String note,
    DateTime? date,
    bool recordInCashbox = true,
  }) async {
    final db = await database;
    final txDate = date ?? DateTime.now();

    await db.transaction((txn) async {
      final rows = await txn.query(
        'contacts',
        columns: ['balance'],
        where: 'id = ?',
        whereArgs: [contact.id],
      );
      if (rows.isEmpty) {
        throw StateError('الحساب غير موجود');
      }
      final currentBalance = (rows.first['balance'] as num).toDouble();
      final delta = type == DebtTransactionType.debt ? amount : -amount;
      final newBalance = currentBalance + delta;

      final debtTxId = await txn.insert(
        'debt_transactions',
        DebtTransaction(
          contactId: contact.id!,
          type: type,
          amount: amount,
          note: note,
          createdAt: txDate,
        ).toMap(),
      );

      await txn.update(
        'contacts',
        {'balance': newBalance < 0 ? 0.0 : newBalance},
        where: 'id = ?',
        whereArgs: [contact.id],
      );

      if (recordInCashbox && type == DebtTransactionType.payment) {
        await txn.insert(
          'financial_transactions',
          FinancialTransaction(
            type: contact.isCustomer
                ? TransactionType.income
                : TransactionType.expense,
            category: contact.isCustomer ? 'تحصيل دين' : 'سداد مورد',
            amount: amount,
            description: note.isNotEmpty
                ? '${contact.name} - $note'
                : '${contact.isCustomer ? "تحصيل دفعة من" : "سداد دفعة إلى"} ${contact.name}',
            referenceType: 'debt_payment',
            referenceId: debtTxId,
            createdAt: txDate,
          ).toMap(),
        );
      }
    });
  }

  Future<void> deleteDebtTransaction(DebtTransaction tx) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(
        'debt_transactions',
        where: 'id = ?',
        whereArgs: [tx.id],
      );

      if (tx.type == DebtTransactionType.payment) {
        await txn.delete(
          'financial_transactions',
          where: 'reference_type = ? AND reference_id = ?',
          whereArgs: ['debt_payment', tx.id],
        );
      }

      // Recompute balance accurately from remaining ledger rows
      await _recomputeContactBalance(txn, tx.contactId);
    });
  }

  Future<void> _recomputeContactBalance(DatabaseExecutor txn, int contactId) async {
    final rows = await txn.query(
      'debt_transactions',
      where: 'contact_id = ?',
      whereArgs: [contactId],
    );
    double balance = 0.0;
    for (final r in rows) {
      final type = r['type'] as String;
      final amt = (r['amount'] as num).toDouble();
      balance += type == 'debt' ? amt : -amt;
    }
    await txn.update(
      'contacts',
      {'balance': balance < 0 ? 0.0 : balance},
      where: 'id = ?',
      whereArgs: [contactId],
    );
  }

  // ===================== INVOICES & POS =====================

  Future<String> generateInvoiceNumber() async {
    final db = await database;
    final rows = await db.rawQuery('SELECT MAX(id) as max_id FROM invoices');
    final nextId = ((rows.first['max_id'] as num?)?.toInt() ?? 0) + 1;
    final now = DateTime.now();
    final datePart =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    return 'INV-$datePart-${nextId.toString().padLeft(4, '0')}';
  }

  Future<Invoice> createInvoice({
    required PaymentType paymentType,
    required List<InvoiceItem> items,
    double discount = 0.0,
    int? customerId,
    String customerName = '',
    String notes = '',
  }) async {
    if (items.isEmpty) {
      throw ArgumentError('يجب إضافة منتج واحد على الأقل للفاتورة');
    }
    if (paymentType == PaymentType.credit && customerId == null) {
      throw ArgumentError('يرجى اختيار العميل للفاتورة الآجلة');
    }

    final db = await database;
    final now = DateTime.now();

    return db.transaction((txn) async {
      // Validate stock & calculate accurate totals
      double totalCost = 0.0;
      double grossSales = 0.0;
      final verifiedItems = <InvoiceItem>[];

      for (final item in items) {
        if (item.productId != null) {
          final prodRows = await txn.query(
            'products',
            where: 'id = ?',
            whereArgs: [item.productId],
          );
          if (prodRows.isEmpty) {
            throw StateError('المنتج "${item.productName}" غير موجود');
          }
          final available = (prodRows.first['quantity'] as num).toInt();
          if (available < item.quantity) {
            throw StateError(
              'الكمية المتوفرة من "${item.productName}" هي $available فقط',
            );
          }

          await txn.update(
            'products',
            {
              'quantity': available - item.quantity,
              'updated_at': now.toIso8601String(),
            },
            where: 'id = ?',
            whereArgs: [item.productId],
          );
        }

        final subtotal = item.sellingPrice * item.quantity;
        final cost = item.purchasePrice * item.quantity;
        final profit = subtotal - cost;
        grossSales += subtotal;
        totalCost += cost;

        verifiedItems.add(InvoiceItem(
          productId: item.productId,
          productName: item.productName,
          quantity: item.quantity,
          purchasePrice: item.purchasePrice,
          sellingPrice: item.sellingPrice,
          subtotal: subtotal,
          profit: profit,
        ));
      }

      final clampedDiscount = discount.clamp(0.0, grossSales);
      final totalAmount = grossSales - clampedDiscount;
      final totalProfit = totalAmount - totalCost;

      final maxRows = await txn.rawQuery('SELECT MAX(id) as max_id FROM invoices');
      final nextId = ((maxRows.first['max_id'] as num?)?.toInt() ?? 0) + 1;
      final datePart =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
      final invoiceNumber = 'INV-$datePart-${nextId.toString().padLeft(4, '0')}';

      final invoice = Invoice(
        invoiceNumber: invoiceNumber,
        paymentType: paymentType,
        customerId: customerId,
        customerName: customerName,
        totalAmount: totalAmount,
        totalCost: totalCost,
        totalProfit: totalProfit,
        discount: clampedDiscount,
        notes: notes,
        createdAt: now,
        items: verifiedItems,
      );

      final invoiceId = await txn.insert('invoices', invoice.toMap());

      for (final item in verifiedItems) {
        await txn.insert(
          'invoice_items',
          item.toMap(overrideInvoiceId: invoiceId),
        );
      }

      if (paymentType == PaymentType.credit && customerId != null) {
        await txn.insert(
          'debt_transactions',
          DebtTransaction(
            contactId: customerId,
            type: DebtTransactionType.debt,
            amount: totalAmount,
            note: 'فاتورة بيع آجلة رقم $invoiceNumber',
            invoiceId: invoiceId,
            createdAt: now,
          ).toMap(),
        );

        final cRows = await txn.query(
          'contacts',
          columns: ['balance'],
          where: 'id = ?',
          whereArgs: [customerId],
        );
        if (cRows.isNotEmpty) {
          final currentBal = (cRows.first['balance'] as num).toDouble();
          await txn.update(
            'contacts',
            {'balance': currentBal + totalAmount},
            where: 'id = ?',
            whereArgs: [customerId],
          );
        }
      } else {
        await txn.insert(
          'financial_transactions',
          FinancialTransaction(
            type: TransactionType.income,
            category: 'مبيعات نقدية',
            amount: totalAmount,
            description: customerName.isNotEmpty
                ? 'فاتورة $invoiceNumber - $customerName'
                : 'فاتورة بيع نقدية $invoiceNumber',
            referenceType: 'invoice',
            referenceId: invoiceId,
            createdAt: now,
          ).toMap(),
        );
      }

      return invoice.copyWith(id: invoiceId);
    });
  }

  Future<List<Invoice>> getInvoices() async {
    final db = await database;
    final rows = await db.query('invoices', orderBy: 'created_at DESC, id DESC');
    if (rows.isEmpty) return [];

    final itemRows = await db.query('invoice_items', orderBy: 'id ASC');
    final itemsByInvoice = <int, List<InvoiceItem>>{};
    for (final row in itemRows) {
      final item = InvoiceItem.fromMap(row);
      if (item.invoiceId != null) {
        itemsByInvoice.putIfAbsent(item.invoiceId!, () => []).add(item);
      }
    }

    return rows.map((row) {
      final id = row['id'] as int;
      return Invoice.fromMap(row, items: itemsByInvoice[id] ?? const []);
    }).toList();
  }

  Future<void> deleteInvoice(Invoice invoice) async {
    final db = await database;
    await db.transaction((txn) async {
      // Restore sold quantities to stock
      final itemRows = await txn.query(
        'invoice_items',
        where: 'invoice_id = ?',
        whereArgs: [invoice.id],
      );
      for (final row in itemRows) {
        final productId = (row['product_id'] as num?)?.toInt();
        final qty = (row['quantity'] as num).toInt();
        if (productId != null) {
          final pRows = await txn.query(
            'products',
            columns: ['quantity'],
            where: 'id = ?',
            whereArgs: [productId],
          );
          if (pRows.isNotEmpty) {
            final current = (pRows.first['quantity'] as num).toInt();
            await txn.update(
              'products',
              {
                'quantity': current + qty,
                'updated_at': DateTime.now().toIso8601String(),
              },
              where: 'id = ?',
              whereArgs: [productId],
            );
          }
        }
      }

      // Remove linked cashbox entry or debt transaction
      if (invoice.isCredit && invoice.customerId != null) {
        await txn.delete(
          'debt_transactions',
          where: 'invoice_id = ?',
          whereArgs: [invoice.id],
        );
        await _recomputeContactBalance(txn, invoice.customerId!);
      } else {
        await txn.delete(
          'financial_transactions',
          where: 'reference_type = ? AND reference_id = ?',
          whereArgs: ['invoice', invoice.id],
        );
      }

      await txn.delete('invoices', where: 'id = ?', whereArgs: [invoice.id]);
    });
  }

  // ===================== FINANCIAL TRANSACTIONS =====================

  Future<List<FinancialTransaction>> getFinancialTransactions() async {
    final db = await database;
    final rows = await db.query(
      'financial_transactions',
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(FinancialTransaction.fromMap).toList();
  }

  Future<int> insertFinancialTransaction(FinancialTransaction tx) async {
    final db = await database;
    return db.insert('financial_transactions', tx.toMap());
  }

  Future<int> deleteFinancialTransaction(int id) async {
    final db = await database;
    return db.delete(
      'financial_transactions',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ===================== BACKUP & RESTORE =====================

  Future<String> exportDatabaseAsJson() async {
    final db = await database;
    final payload = {
      'app': 'business_manager_app',
      'version': _dbVersion,
      'exported_at': DateTime.now().toIso8601String(),
      'settings': await db.query('settings'),
      'products': await db.query('products'),
      'contacts': await db.query('contacts'),
      'invoices': await db.query('invoices'),
      'invoice_items': await db.query('invoice_items'),
      'debt_transactions': await db.query('debt_transactions'),
      'financial_transactions': await db.query('financial_transactions'),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<File> writeJsonBackupFile() async {
    final jsonStr = await exportDatabaseAsJson();
    final dir = await getApplicationDocumentsDirectory();
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    final file = File(p.join(dir.path, 'business_backup_$stamp.json'));
    return file.writeAsString(jsonStr, flush: true);
  }

  Future<File> copySqliteBackupFile() async {
    final sourcePath = await getDatabaseFilePath();
    final sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) {
      await database;
    }
    final dir = await getApplicationDocumentsDirectory();
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    final targetPath = p.join(dir.path, 'business_backup_$stamp.db');
    return sourceFile.copy(targetPath);
  }

  Future<int> getDatabaseSizeBytes() async {
    final path = await getDatabaseFilePath();
    final file = File(path);
    if (await file.exists()) {
      return file.length();
    }
    return 0;
  }

  Future<void> importDatabaseFromJson(String jsonString) async {
    final decoded = jsonDecode(jsonString);
    if (decoded is! Map<String, dynamic> ||
        decoded['app'] != 'business_manager_app') {
      throw const FormatException('ملف النسخة الاحتياطية غير صالح');
    }

    final db = await database;
    await db.transaction((txn) async {
      await txn.execute('PRAGMA foreign_keys = OFF');
      for (final table in [
        'invoice_items',
        'debt_transactions',
        'invoices',
        'financial_transactions',
        'contacts',
        'products',
        'settings',
      ]) {
        await txn.delete(table);
        final rows = decoded[table];
        if (rows is List) {
          for (final row in rows) {
            if (row is Map<String, dynamic>) {
              await txn.insert(
                table,
                row,
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            }
          }
        }
      }
      await txn.execute('PRAGMA foreign_keys = ON');
    });
  }

  /// Smart merge: adds records from another device (Android <-> Windows)
  /// without wiping local data or duplicating existing entries.
  Future<SyncMergeResult> mergeDatabaseFromJson(String jsonString) async {
    final decoded = jsonDecode(jsonString);
    if (decoded is! Map<String, dynamic> ||
        decoded['app'] != 'business_manager_app') {
      throw const FormatException('ملف المزامنة غير صالح أو لا يخص التطبيق');
    }

    final db = await database;
    int productsAdded = 0;
    int contactsAdded = 0;
    int invoicesAdded = 0;
    int debtTxAdded = 0;
    int finTxAdded = 0;

    await db.transaction((txn) async {
      // 1. Settings: only add missing keys so local preferences are preserved
      final settingsRows = decoded['settings'];
      if (settingsRows is List) {
        for (final row in settingsRows) {
          if (row is Map<String, dynamic>) {
            final key = row['key'] as String?;
            final value = row['value'] as String?;
            if (key != null && value != null) {
              await txn.insert(
                'settings',
                {'key': key, 'value': value},
                conflictAlgorithm: ConflictAlgorithm.ignore,
              );
            }
          }
        }
      }

      // 2. Products: match by (name, category) and map oldId -> localId
      final productIdMap = <int, int>{};
      final existingProducts = await txn.query('products');
      final existingProdByKey = <String, int>{};
      for (final pRow in existingProducts) {
        final key =
            '${(pRow['name'] as String? ?? '').trim().toLowerCase()}|${(pRow['category'] as String? ?? '').trim().toLowerCase()}';
        existingProdByKey[key] = pRow['id'] as int;
      }

      final incomingProducts = decoded['products'];
      if (incomingProducts is List) {
        for (final raw in incomingProducts) {
          if (raw is! Map<String, dynamic>) continue;
          final oldId = (raw['id'] as num?)?.toInt();
          final name = (raw['name'] as String? ?? '').trim();
          final category = (raw['category'] as String? ?? 'عام').trim();
          final key = '${name.toLowerCase()}|${category.toLowerCase()}';
          if (existingProdByKey.containsKey(key)) {
            if (oldId != null) productIdMap[oldId] = existingProdByKey[key]!;
          } else {
            final copy = Map<String, dynamic>.from(raw)..remove('id');
            final newId = await txn.insert('products', copy);
            existingProdByKey[key] = newId;
            if (oldId != null) productIdMap[oldId] = newId;
            productsAdded++;
          }
        }
      }

      // 3. Contacts: match by (name, type) and map oldId -> localId
      final contactIdMap = <int, int>{};
      final touchedContactIds = <int>{};
      final existingContacts = await txn.query('contacts');
      final existingContactByKey = <String, int>{};
      for (final cRow in existingContacts) {
        final key =
            '${(cRow['name'] as String? ?? '').trim().toLowerCase()}|${cRow['type'] as String? ?? 'customer'}';
        existingContactByKey[key] = cRow['id'] as int;
      }

      final incomingContacts = decoded['contacts'];
      if (incomingContacts is List) {
        for (final raw in incomingContacts) {
          if (raw is! Map<String, dynamic>) continue;
          final oldId = (raw['id'] as num?)?.toInt();
          final name = (raw['name'] as String? ?? '').trim();
          final type = (raw['type'] as String? ?? 'customer').trim();
          final key = '${name.toLowerCase()}|$type';
          if (existingContactByKey.containsKey(key)) {
            if (oldId != null) contactIdMap[oldId] = existingContactByKey[key]!;
          } else {
            final copy = Map<String, dynamic>.from(raw)..remove('id');
            final newId = await txn.insert('contacts', copy);
            existingContactByKey[key] = newId;
            if (oldId != null) contactIdMap[oldId] = newId;
            touchedContactIds.add(newId);
            contactsAdded++;
          }
        }
      }

      // 4. Invoices: match by unique invoice_number
      final invoiceIdMap = <int, int>{};
      final existingInvoices =
          await txn.query('invoices', columns: ['id', 'invoice_number']);
      final existingInvByNum = <String, int>{
        for (final row in existingInvoices)
          (row['invoice_number'] as String): row['id'] as int,
      };

      final incomingInvoices = decoded['invoices'];
      final newlyInsertedInvoiceIds = <int>{};
      if (incomingInvoices is List) {
        for (final raw in incomingInvoices) {
          if (raw is! Map<String, dynamic>) continue;
          final oldInvId = (raw['id'] as num?)?.toInt();
          final invNum = (raw['invoice_number'] as String? ?? '').trim();
          if (invNum.isEmpty) continue;

          if (existingInvByNum.containsKey(invNum)) {
            if (oldInvId != null) invoiceIdMap[oldInvId] = existingInvByNum[invNum]!;
          } else {
            final copy = Map<String, dynamic>.from(raw)..remove('id');
            final oldCustId = (copy['customer_id'] as num?)?.toInt();
            copy['customer_id'] =
                oldCustId != null ? contactIdMap[oldCustId] : null;
            final newInvId = await txn.insert('invoices', copy);
            existingInvByNum[invNum] = newInvId;
            if (oldInvId != null) invoiceIdMap[oldInvId] = newInvId;
            newlyInsertedInvoiceIds.add(newInvId);
            invoicesAdded++;
          }
        }
      }

      // 5. Invoice items: insert only for newly added invoices
      final incomingItems = decoded['invoice_items'];
      if (incomingItems is List) {
        for (final raw in incomingItems) {
          if (raw is! Map<String, dynamic>) continue;
          final oldInvId = (raw['invoice_id'] as num?)?.toInt();
          if (oldInvId == null) continue;
          final mappedInvId = invoiceIdMap[oldInvId];
          if (mappedInvId == null ||
              !newlyInsertedInvoiceIds.contains(mappedInvId)) {
            continue;
          }
          final copy = Map<String, dynamic>.from(raw)..remove('id');
          copy['invoice_id'] = mappedInvId;
          final oldProdId = (copy['product_id'] as num?)?.toInt();
          copy['product_id'] =
              oldProdId != null ? productIdMap[oldProdId] : null;
          await txn.insert('invoice_items', copy);
        }
      }

      // 6. Debt transactions: dedupe by (contact_id, type, amount, created_at)
      final existingDebt = await txn.query('debt_transactions');
      final existingDebtKeys = <String>{
        for (final row in existingDebt)
          '${row['contact_id']}|${row['type']}|${(row['amount'] as num).toStringAsFixed(2)}|${row['created_at']}',
      };
      final incomingDebt = decoded['debt_transactions'];
      if (incomingDebt is List) {
        for (final raw in incomingDebt) {
          if (raw is! Map<String, dynamic>) continue;
          final oldContactId = (raw['contact_id'] as num?)?.toInt();
          if (oldContactId == null) continue;
          final mappedContactId = contactIdMap[oldContactId];
          if (mappedContactId == null) continue;
          final type = raw['type'] as String? ?? 'debt';
          final amount = (raw['amount'] as num?)?.toDouble() ?? 0.0;
          final createdAt = raw['created_at'] as String? ?? '';
          final key =
              '$mappedContactId|$type|${amount.toStringAsFixed(2)}|$createdAt';
          if (existingDebtKeys.contains(key)) continue;

          final copy = Map<String, dynamic>.from(raw)..remove('id');
          copy['contact_id'] = mappedContactId;
          final oldInvId = (copy['invoice_id'] as num?)?.toInt();
          copy['invoice_id'] =
              oldInvId != null ? invoiceIdMap[oldInvId] : null;
          await txn.insert('debt_transactions', copy);
          existingDebtKeys.add(key);
          touchedContactIds.add(mappedContactId);
          debtTxAdded++;
        }
      }

      // Recompute balances for contacts affected by merged debt entries
      for (final cid in touchedContactIds) {
        await _recomputeContactBalance(txn, cid);
      }

      // 7. Financial transactions: dedupe by (type, category, amount, created_at, description)
      final existingFin = await txn.query('financial_transactions');
      final existingFinKeys = <String>{
        for (final row in existingFin)
          '${row['type']}|${row['category']}|${(row['amount'] as num).toStringAsFixed(2)}|${row['created_at']}|${row['description'] ?? ''}',
      };
      final incomingFin = decoded['financial_transactions'];
      if (incomingFin is List) {
        for (final raw in incomingFin) {
          if (raw is! Map<String, dynamic>) continue;
          final type = raw['type'] as String? ?? 'income';
          final category = raw['category'] as String? ?? 'أخرى';
          final amount = (raw['amount'] as num?)?.toDouble() ?? 0.0;
          final createdAt = raw['created_at'] as String? ?? '';
          final desc = raw['description'] as String? ?? '';
          final key =
              '$type|$category|${amount.toStringAsFixed(2)}|$createdAt|$desc';
          if (existingFinKeys.contains(key)) continue;

          final copy = Map<String, dynamic>.from(raw)..remove('id');
          await txn.insert('financial_transactions', copy);
          existingFinKeys.add(key);
          finTxAdded++;
        }
      }
    });

    return SyncMergeResult(
      productsAdded: productsAdded,
      contactsAdded: contactsAdded,
      invoicesAdded: invoicesAdded,
      debtTransactionsAdded: debtTxAdded,
      financialTransactionsAdded: finTxAdded,
    );
  }

  /// Replaces the local SQLite database file with an imported `.db` file
  /// copied from Android or another Windows PC.
  Future<void> replaceDatabaseFile(File sourceFile) async {
    if (!await sourceFile.exists()) {
      throw const FileSystemException('ملف قاعدة البيانات غير موجود');
    }
    final targetPath = await getDatabaseFilePath();
    await closeDatabase();
    await sourceFile.copy(targetPath);
    await database;
  }

  Future<void> clearAllBusinessData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('invoice_items');
      await txn.delete('debt_transactions');
      await txn.delete('invoices');
      await txn.delete('financial_transactions');
      await txn.delete('contacts');
      await txn.delete('products');
    });
  }

  // ===================== DEMO DATA =====================

  Future<void> seedDemoData() async {
    final db = await database;
    final countResult = await db.rawQuery('SELECT COUNT(*) as c FROM products');
    final existingCount = (countResult.first['c'] as num).toInt();
    if (existingCount > 0) {
      return;
    }

    final now = DateTime.now();

    final sampleProducts = [
      Product(
        name: 'أرز بسمتي فاخر 5 كجم',
        category: 'مواد غذائية',
        purchasePrice: 4500,
        sellingPrice: 5400,
        quantity: 28,
        lowStockThreshold: 8,
        unit: 'كيس',
        sku: 'FD-001',
        createdAt: now.subtract(const Duration(days: 40)),
        updatedAt: now,
      ),
      Product(
        name: 'زيت طبخ نباتي 1.8 لتر',
        category: 'مواد غذائية',
        purchasePrice: 2100,
        sellingPrice: 2600,
        quantity: 4,
        lowStockThreshold: 6,
        unit: 'عبوة',
        sku: 'FD-002',
        createdAt: now.subtract(const Duration(days: 35)),
        updatedAt: now,
      ),
      Product(
        name: 'سكر أبيض ناعم 2 كجم',
        category: 'مواد غذائية',
        purchasePrice: 1150,
        sellingPrice: 1450,
        quantity: 45,
        lowStockThreshold: 10,
        unit: 'كيس',
        sku: 'FD-003',
        createdAt: now.subtract(const Duration(days: 30)),
        updatedAt: now,
      ),
      Product(
        name: 'شاحن سريع Type-C 33W',
        category: 'إلكترونيات',
        purchasePrice: 3200,
        sellingPrice: 4800,
        quantity: 12,
        lowStockThreshold: 4,
        unit: 'قطعة',
        sku: 'EL-101',
        createdAt: now.subtract(const Duration(days: 22)),
        updatedAt: now,
      ),
      Product(
        name: 'سماعة بلوتوث لاسلكية',
        category: 'إلكترونيات',
        purchasePrice: 6500,
        sellingPrice: 9200,
        quantity: 3,
        lowStockThreshold: 5,
        unit: 'قطعة',
        sku: 'EL-102',
        createdAt: now.subtract(const Duration(days: 15)),
        updatedAt: now,
      ),
      Product(
        name: 'مسحوق غسيل مركز 3 كجم',
        category: 'منظفات',
        purchasePrice: 2800,
        sellingPrice: 3500,
        quantity: 19,
        lowStockThreshold: 5,
        unit: 'عبوة',
        sku: 'CL-201',
        createdAt: now.subtract(const Duration(days: 18)),
        updatedAt: now,
      ),
    ];

    final productIds = <int>[];
    for (final prod in sampleProducts) {
      productIds.add(await insertProduct(prod));
    }

    // Customers & Suppliers
    final c1 = await insertContact(
      Contact(
        name: 'أحمد محمد الصالح',
        phone: '967771234567',
        type: ContactType.customer,
        notes: 'عميل دائم - بقالة الأمل',
        createdAt: now.subtract(const Duration(days: 25)),
      ),
      initialDebt: 18000,
    );
    await insertContact(
      Contact(
        name: 'خالد عبدالله العلي',
        phone: '967772345678',
        type: ContactType.customer,
        notes: 'سداد أسبوعي',
        createdAt: now.subtract(const Duration(days: 14)),
      ),
      initialDebt: 12500,
    );
    await insertContact(
      Contact(
        name: 'شركة النور للتجارة والتوريد',
        phone: '967773456789',
        type: ContactType.supplier,
        notes: 'مورد المواد الغذائية الرئيسي',
        createdAt: now.subtract(const Duration(days: 60)),
      ),
      initialDebt: 45000,
    );
    await insertContact(
      Contact(
        name: 'مؤسسة التقنية الحديثة',
        phone: '967774567890',
        type: ContactType.supplier,
        notes: 'مورد الإكسسوارات الإلكترونية',
        createdAt: now.subtract(const Duration(days: 45)),
      ),
      initialDebt: 22000,
    );

    // Sample Cash & Credit invoices for today
    await createInvoice(
      paymentType: PaymentType.cash,
      customerName: 'عميل نقدي',
      items: [
        InvoiceItem(
          productId: productIds[0],
          productName: sampleProducts[0].name,
          quantity: 2,
          purchasePrice: sampleProducts[0].purchasePrice,
          sellingPrice: sampleProducts[0].sellingPrice,
          subtotal: sampleProducts[0].sellingPrice * 2,
          profit: sampleProducts[0].profitPerUnit * 2,
        ),
        InvoiceItem(
          productId: productIds[3],
          productName: sampleProducts[3].name,
          quantity: 1,
          purchasePrice: sampleProducts[3].purchasePrice,
          sellingPrice: sampleProducts[3].sellingPrice,
          subtotal: sampleProducts[3].sellingPrice,
          profit: sampleProducts[3].profitPerUnit,
        ),
      ],
    );

    await createInvoice(
      paymentType: PaymentType.credit,
      customerId: c1,
      customerName: 'أحمد محمد الصالح',
      items: [
        InvoiceItem(
          productId: productIds[2],
          productName: sampleProducts[2].name,
          quantity: 5,
          purchasePrice: sampleProducts[2].purchasePrice,
          sellingPrice: sampleProducts[2].sellingPrice,
          subtotal: sampleProducts[2].sellingPrice * 5,
          profit: sampleProducts[2].profitPerUnit * 5,
        ),
      ],
    );

    // Historical income & expenses across the last 5 months for rich chart
    final historical = <FinancialTransaction>[
      FinancialTransaction(
        type: TransactionType.income,
        category: 'مبيعات نقدية',
        amount: 95000,
        description: 'ملخص مبيعات سابقة',
        referenceType: 'historical',
        createdAt: DateTime(now.year, now.month - 4, 15),
      ),
      FinancialTransaction(
        type: TransactionType.expense,
        category: 'إيجار',
        amount: 40000,
        description: 'إيجار المحل',
        createdAt: DateTime(now.year, now.month - 4, 5),
      ),
      FinancialTransaction(
        type: TransactionType.income,
        category: 'مبيعات نقدية',
        amount: 120000,
        description: 'ملخص مبيعات سابقة',
        referenceType: 'historical',
        createdAt: DateTime(now.year, now.month - 3, 18),
      ),
      FinancialTransaction(
        type: TransactionType.expense,
        category: 'رواتب',
        amount: 55000,
        description: 'رواتب ومكافآت',
        createdAt: DateTime(now.year, now.month - 3, 28),
      ),
      FinancialTransaction(
        type: TransactionType.income,
        category: 'مبيعات نقدية',
        amount: 108000,
        description: 'ملخص مبيعات سابقة',
        referenceType: 'historical',
        createdAt: DateTime(now.year, now.month - 2, 12),
      ),
      FinancialTransaction(
        type: TransactionType.expense,
        category: 'كهرباء',
        amount: 18500,
        description: 'فاتورة الكهرباء والمياه',
        createdAt: DateTime(now.year, now.month - 2, 20),
      ),
      FinancialTransaction(
        type: TransactionType.income,
        category: 'مبيعات نقدية',
        amount: 145000,
        description: 'ملخص مبيعات الشهر الماضي',
        referenceType: 'historical',
        createdAt: DateTime(now.year, now.month - 1, 14),
      ),
      FinancialTransaction(
        type: TransactionType.expense,
        category: 'نقل',
        amount: 16000,
        description: 'شحن وتوصيل بضائع',
        createdAt: DateTime(now.year, now.month - 1, 10),
      ),
      FinancialTransaction(
        type: TransactionType.expense,
        category: 'إيجار',
        amount: 40000,
        description: 'إيجار المحل',
        createdAt: DateTime(now.year, now.month, 2),
      ),
      FinancialTransaction(
        type: TransactionType.expense,
        category: 'كهرباء',
        amount: 8500,
        description: 'فاتورة كهرباء المحل',
        createdAt: now.subtract(const Duration(days: 1)),
      ),
      FinancialTransaction(
        type: TransactionType.income,
        category: 'إيراد إضافي',
        amount: 12000,
        description: 'خدمة توصيل وتغليف',
        createdAt: now.subtract(const Duration(days: 2)),
      ),
    ];

    for (final tx in historical) {
      await insertFinancialTransaction(tx);
    }
  }
}
