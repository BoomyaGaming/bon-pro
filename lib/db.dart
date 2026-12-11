import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'utils.dart';

/// Ligne en cours de saisie (vente/achat/transfert)
class LineDraft {
  int? productId;
  String name;
  String? nameAr;
  String? unit;
  double qty;
  double price;
  double tva;
  LineDraft({
    this.productId,
    required this.name,
    this.nameAr,
    this.unit,
    required this.qty,
    required this.price,
    this.tva = 0,
  });
  double get total => qty * price;
}

/// Paiement en cours de saisie
class PaymentDraft {
  double amount;
  String method; // cash, cheque, effet, virement, autre
  String? chequeNo;
  String? bank;
  String? dueDate;
  String? notes;
  PaymentDraft({
    required this.amount,
    this.method = 'cash',
    this.chequeNo,
    this.bank,
    this.dueDate,
    this.notes,
  });
  bool get isPaper => method == 'cheque' || method == 'effet';
}

const paymentMethods = ['cash', 'cheque', 'effet', 'virement', 'autre'];

String methodLabelFr(String m) {
  switch (m) {
    case 'cash':
      return 'Espèces';
    case 'cheque':
      return 'Chèque';
    case 'effet':
      return 'Effet (LCN)';
    case 'virement':
      return 'Virement';
    default:
      return 'Autre';
  }
}

String methodLabelAr(String m) {
  switch (m) {
    case 'cash':
      return 'نقدا';
    case 'cheque':
      return 'شيك';
    case 'effet':
      return 'كمبيالة';
    case 'virement':
      return 'تحويل';
    default:
      return 'أخرى';
  }
}

class DB {
  static late Database db;
  static final Map<String, String> settings = {};
  static const fileName = 'bon_pro.db';

  static Future<String> path() async => p.join(await getDatabasesPath(), fileName);

  static Future<void> init() async {
    db = await openDatabase(
      await path(),
      version: 2,
      onUpgrade: (d, oldV, newV) async {
        if (oldV < 2) {
          await d.execute('ALTER TABLE products ADD COLUMN photo BLOB');
          await d.execute('ALTER TABLE products ADD COLUMN min_stock REAL NOT NULL DEFAULT 0');
          await d.execute('ALTER TABLE doc_lines ADD COLUMN cost REAL NOT NULL DEFAULT 0');
          await d.execute('''UPDATE doc_lines SET cost = IFNULL((SELECT buy_price FROM products
              WHERE products.id = doc_lines.product_id), 0)''');
        }
      },
      onCreate: (d, v) async {
        await d.execute('CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)');
        await d.execute('''CREATE TABLE locations(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          type TEXT NOT NULL DEFAULT 'depot',
          active INTEGER NOT NULL DEFAULT 1)''');
        await d.execute('''CREATE TABLE products(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          name_ar TEXT,
          code TEXT,
          unit TEXT,
          sell_price REAL NOT NULL DEFAULT 0,
          buy_price REAL NOT NULL DEFAULT 0,
          tva REAL NOT NULL DEFAULT 20,
          photo BLOB,
          min_stock REAL NOT NULL DEFAULT 0,
          active INTEGER NOT NULL DEFAULT 1)''');
        await d.execute('''CREATE TABLE stock(
          product_id INTEGER NOT NULL,
          location_id INTEGER NOT NULL,
          qty REAL NOT NULL DEFAULT 0,
          PRIMARY KEY(product_id, location_id))''');
        await d.execute('''CREATE TABLE stock_moves(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          date TEXT NOT NULL,
          product_id INTEGER NOT NULL,
          from_loc INTEGER,
          to_loc INTEGER,
          qty REAL NOT NULL,
          kind TEXT NOT NULL,
          doc_id INTEGER,
          note TEXT)''');
        await d.execute('''CREATE TABLE partners(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          type TEXT NOT NULL,
          name TEXT NOT NULL,
          phone TEXT,
          address TEXT,
          city TEXT,
          ice TEXT,
          credit_limit REAL NOT NULL DEFAULT 0,
          notes TEXT,
          active INTEGER NOT NULL DEFAULT 1)''');
        await d.execute('''CREATE TABLE documents(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          kind TEXT NOT NULL,
          type TEXT NOT NULL,
          number TEXT NOT NULL,
          date TEXT NOT NULL,
          created TEXT,
          partner_id INTEGER,
          location_id INTEGER,
          ref TEXT,
          subtotal REAL NOT NULL DEFAULT 0,
          discount REAL NOT NULL DEFAULT 0,
          total_ht REAL NOT NULL DEFAULT 0,
          total_tva REAL NOT NULL DEFAULT 0,
          total REAL NOT NULL DEFAULT 0,
          notes TEXT)''');
        await d.execute('''CREATE TABLE doc_lines(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          doc_id INTEGER NOT NULL,
          product_id INTEGER,
          name TEXT NOT NULL,
          name_ar TEXT,
          unit TEXT,
          qty REAL NOT NULL,
          price REAL NOT NULL,
          tva REAL NOT NULL DEFAULT 0,
          total REAL NOT NULL,
          cost REAL NOT NULL DEFAULT 0)''');
        await d.execute('''CREATE TABLE payments(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          direction TEXT NOT NULL,
          partner_id INTEGER,
          doc_id INTEGER,
          date TEXT NOT NULL,
          amount REAL NOT NULL,
          method TEXT NOT NULL,
          cheque_no TEXT,
          bank TEXT,
          due_date TEXT,
          status TEXT NOT NULL DEFAULT 'cashed',
          notes TEXT)''');
        await d.execute('CREATE INDEX idx_docs_partner ON documents(partner_id)');
        await d.execute('CREATE INDEX idx_pay_partner ON payments(partner_id)');
        await d.execute('CREATE INDEX idx_pay_doc ON payments(doc_id)');
        await d.execute('CREATE INDEX idx_lines_doc ON doc_lines(doc_id)');
        await d.insert('locations', {'name': 'Dépôt principal', 'type': 'depot'});
        await d.insert('locations', {'name': 'Camion 1', 'type': 'vehicle'});
      },
    );
    await loadSettings();
  }

  static Future<void> close() async {
    await db.close();
  }

  // ---------------- Paramètres ----------------
  static Future<void> loadSettings() async {
    settings.clear();
    final rows = await db.query('settings');
    for (final r in rows) {
      settings[r['key'] as String] = toS(r['value']);
    }
  }

  static String get(String key, [String def = '']) => settings[key] ?? def;

  static Future<void> set(String key, String value) async {
    settings[key] = value;
    await db.insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<String> _nextNumber(Transaction txn, String prefix, String date) async {
    final year = date.substring(0, 4);
    final key = 'seq_${prefix}_$year';
    final r = await txn.query('settings', where: 'key=?', whereArgs: [key]);
    final n = (r.isEmpty ? 0 : int.tryParse(toS(r.first['value'])) ?? 0) + 1;
    await txn.insert('settings', {'key': key, 'value': '$n'},
        conflictAlgorithm: ConflictAlgorithm.replace);
    settings[key] = '$n';
    return '$prefix-$year-${n.toString().padLeft(4, '0')}';
  }

  // ---------------- Emplacements ----------------
  static Future<List<Map<String, dynamic>>> locations() async =>
      db.query('locations', where: 'active=1', orderBy: 'type, name');

  static Future<int> saveLocation(Map<String, dynamic> m) async {
    final id = toI(m['id']);
    final data = Map<String, dynamic>.from(m)..remove('id');
    if (id == null) return db.insert('locations', data);
    await db.update('locations', data, where: 'id=?', whereArgs: [id]);
    return id;
  }

  // ---------------- Produits ----------------
  static Future<List<Map<String, dynamic>>> products({String search = '', int? locationId}) async {
    final s = '%${search.trim()}%';
    return db.rawQuery('''
      SELECT p.*,
        (SELECT IFNULL(SUM(qty),0) FROM stock WHERE product_id=p.id) AS stock_total,
        (SELECT IFNULL(SUM(qty),0) FROM stock WHERE product_id=p.id AND location_id=?) AS stock_here
      FROM products p
      WHERE p.active=1 AND (p.name LIKE ? OR IFNULL(p.name_ar,'') LIKE ? OR IFNULL(p.code,'') LIKE ?)
      ORDER BY p.name COLLATE NOCASE''', [locationId ?? -1, s, s, s]);
  }

  static Future<int> saveProduct(Map<String, dynamic> m) async {
    final id = toI(m['id']);
    final data = Map<String, dynamic>.from(m)..remove('id');
    if (id == null) return db.insert('products', data);
    await db.update('products', data, where: 'id=?', whereArgs: [id]);
    return id;
  }

  static Future<void> deleteProduct(int id) async {
    await db.update('products', {'active': 0}, where: 'id=?', whereArgs: [id]);
  }

  static Future<List<Map<String, dynamic>>> productStock(int productId) async {
    return db.rawQuery('''
      SELECT l.id, l.name, l.type, IFNULL(s.qty,0) AS qty
      FROM locations l LEFT JOIN stock s ON s.location_id=l.id AND s.product_id=?
      WHERE l.active=1 ORDER BY l.type, l.name''', [productId]);
  }

  static Future<List<Map<String, dynamic>>> stockAt(int locationId) async {
    return db.rawQuery('''
      SELECT p.id, p.name, p.name_ar, p.unit, p.buy_price, p.sell_price, s.qty
      FROM stock s JOIN products p ON p.id=s.product_id
      WHERE s.location_id=? AND p.active=1 AND s.qty<>0
      ORDER BY p.name COLLATE NOCASE''', [locationId]);
  }

  static Future<void> _addStock(DatabaseExecutor ex, int productId, int locId, double delta) async {
    final n = await ex.rawUpdate(
        'UPDATE stock SET qty = qty + ? WHERE product_id=? AND location_id=?',
        [delta, productId, locId]);
    if (n == 0) {
      await ex.insert('stock', {'product_id': productId, 'location_id': locId, 'qty': delta});
    }
  }

  static Future<double> stockQty(int productId, int locId) async {
    final r = await db.query('stock',
        where: 'product_id=? AND location_id=?', whereArgs: [productId, locId]);
    return r.isEmpty ? 0 : toD(r.first['qty']);
  }

  static Future<void> transfer({
    required int fromLoc,
    required int toLoc,
    required List<LineDraft> lines,
    required String date,
    String? note,
  }) async {
    await db.transaction((txn) async {
      for (final l in lines) {
        if (l.productId == null || l.qty == 0) continue;
        await _addStock(txn, l.productId!, fromLoc, -l.qty);
        await _addStock(txn, l.productId!, toLoc, l.qty);
        await txn.insert('stock_moves', {
          'date': date,
          'product_id': l.productId,
          'from_loc': fromLoc,
          'to_loc': toLoc,
          'qty': l.qty,
          'kind': 'transfer',
          'note': note,
        });
      }
    });
  }

  static Future<void> adjust(int locId, int productId, double newQty, String? note) async {
    await db.transaction((txn) async {
      final r = await txn.query('stock',
          where: 'product_id=? AND location_id=?', whereArgs: [productId, locId]);
      final cur = r.isEmpty ? 0.0 : toD(r.first['qty']);
      final delta = newQty - cur;
      if (delta == 0) return;
      await _addStock(txn, productId, locId, delta);
      await txn.insert('stock_moves', {
        'date': today(),
        'product_id': productId,
        'from_loc': delta < 0 ? locId : null,
        'to_loc': delta > 0 ? locId : null,
        'qty': delta.abs(),
        'kind': 'adjust',
        'note': note,
      });
    });
  }

  static Future<List<Map<String, dynamic>>> moves({int? locationId, int? productId, int limit = 300}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (locationId != null) {
      where.add('(m.from_loc=? OR m.to_loc=?)');
      args.addAll([locationId, locationId]);
    }
    if (productId != null) {
      where.add('m.product_id=?');
      args.add(productId);
    }
    final w = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    return db.rawQuery('''
      SELECT m.*, p.name AS product_name, p.unit,
        lf.name AS from_name, lt.name AS to_name, d.number AS doc_number
      FROM stock_moves m
      JOIN products p ON p.id=m.product_id
      LEFT JOIN locations lf ON lf.id=m.from_loc
      LEFT JOIN locations lt ON lt.id=m.to_loc
      LEFT JOIN documents d ON d.id=m.doc_id
      $w ORDER BY m.date DESC, m.id DESC LIMIT $limit''', args);
  }

  // ---------------- Clients / Fournisseurs ----------------
  static const _balanceSql = '''
    (SELECT IFNULL(SUM(d.total),0) FROM documents d WHERE d.partner_id=p.id) -
    (SELECT IFNULL(SUM(y.amount),0) FROM payments y WHERE y.partner_id=p.id AND y.status<>'bounced')''';

  static Future<List<Map<String, dynamic>>> partners(String type, {String search = ''}) async {
    final s = '%${search.trim()}%';
    return db.rawQuery('''
      SELECT p.*, $_balanceSql AS balance,
        (SELECT IFNULL(SUM(y.amount),0) FROM payments y WHERE y.partner_id=p.id AND y.status='pending') AS pending
      FROM partners p
      WHERE p.type=? AND p.active=1 AND (p.name LIKE ? OR IFNULL(p.phone,'') LIKE ? OR IFNULL(p.city,'') LIKE ?)
      ORDER BY p.name COLLATE NOCASE''', [type, s, s, s]);
  }

  static Future<Map<String, dynamic>?> partner(int id) async {
    final r = await db.rawQuery('''
      SELECT p.*, $_balanceSql AS balance,
        (SELECT IFNULL(SUM(y.amount),0) FROM payments y WHERE y.partner_id=p.id AND y.status='pending') AS pending
      FROM partners p WHERE p.id=?''', [id]);
    return r.isEmpty ? null : r.first;
  }

  static Future<double> partnerBalance(int id) async {
    final r = await partner(id);
    return toD(r?['balance']);
  }

  static Future<int> savePartner(Map<String, dynamic> m) async {
    final id = toI(m['id']);
    final data = Map<String, dynamic>.from(m)
      ..remove('id')
      ..remove('balance')
      ..remove('pending');
    if (id == null) return db.insert('partners', data);
    await db.update('partners', data, where: 'id=?', whereArgs: [id]);
    return id;
  }

  static Future<void> deletePartner(int id) async {
    await db.update('partners', {'active': 0}, where: 'id=?', whereArgs: [id]);
  }

  /// Relevé : documents (+) et paiements (-) avec solde cumulé
  static Future<List<Map<String, dynamic>>> statement(int partnerId) async {
    final docs = await db.query('documents',
        where: 'partner_id=?', whereArgs: [partnerId], orderBy: 'date, id');
    final pays = await db.rawQuery('''
      SELECT y.*, d.number AS doc_number FROM payments y
      LEFT JOIN documents d ON d.id=y.doc_id
      WHERE y.partner_id=? ORDER BY y.date, y.id''', [partnerId]);
    final items = <Map<String, dynamic>>[];
    for (final d in docs) {
      items.add({
        'date': d['date'],
        'order': 0,
        'kind': 'doc',
        'id': d['id'],
        'label': d['number'],
        'debit': toD(d['total']),
        'credit': 0.0,
      });
    }
    for (final y in pays) {
      final bounced = y['status'] == 'bounced';
      items.add({
        'date': y['date'],
        'order': 1,
        'kind': 'pay',
        'id': y['id'],
        'method': y['method'],
        'status': y['status'],
        'cheque_no': y['cheque_no'],
        'due_date': y['due_date'],
        'doc_number': y['doc_number'],
        'debit': 0.0,
        'credit': bounced ? 0.0 : toD(y['amount']),
        'amount': toD(y['amount']),
      });
    }
    items.sort((a, b) {
      final c = toS(a['date']).compareTo(toS(b['date']));
      if (c != 0) return c;
      return (a['order'] as int).compareTo(b['order'] as int);
    });
    double bal = 0;
    for (final it in items) {
      bal += toD(it['debit']) - toD(it['credit']);
      it['balance'] = bal;
    }
    return items.reversed.toList();
  }

  // ---------------- Documents ----------------
  static Future<int> saveDocument({
    required String kind, // sale | purchase
    required String type, // bon | facture (vente) ; achat
    required String date,
    int? partnerId,
    required int locationId,
    required List<LineDraft> lines,
    double discount = 0,
    String? ref,
    String? notes,
    List<PaymentDraft> payments = const [],
  }) async {
    final subtotal = lines.fold<double>(0, (s, l) => s + l.total);
    final total = subtotal - discount;
    final ratio = subtotal == 0 ? 1.0 : total / subtotal;
    double ht = 0;
    for (final l in lines) {
      ht += (l.total * ratio) / (1 + l.tva / 100);
    }
    // coût d'achat au moment de la vente (pour le bénéfice)
    final costs = <int, double>{};
    if (kind == 'sale') {
      for (final l in lines) {
        if (l.productId == null) continue;
        final r = await db.query('products', columns: ['buy_price'], where: 'id=?', whereArgs: [l.productId]);
        costs[l.productId!] = r.isEmpty ? 0 : toD(r.first['buy_price']);
      }
    }
    final prefix = kind == 'purchase' ? 'BA' : (type == 'facture' ? 'FA' : 'BL');
    return db.transaction<int>((txn) async {
      final number = await _nextNumber(txn, prefix, date);
      final docId = await txn.insert('documents', {
        'kind': kind,
        'type': type,
        'number': number,
        'date': date,
        'created': nowStamp(),
        'partner_id': partnerId,
        'location_id': locationId,
        'ref': ref,
        'subtotal': subtotal,
        'discount': discount,
        'total_ht': ht,
        'total_tva': total - ht,
        'total': total,
        'notes': notes,
      });
      for (final l in lines) {
        await txn.insert('doc_lines', {
          'doc_id': docId,
          'product_id': l.productId,
          'name': l.name,
          'name_ar': l.nameAr,
          'unit': l.unit,
          'qty': l.qty,
          'price': l.price,
          'tva': l.tva,
          'total': l.total,
          'cost': kind == 'sale' ? (costs[l.productId] ?? 0) : l.price,
        });
        if (l.productId != null) {
          final sale = kind == 'sale';
          await _addStock(txn, l.productId!, locationId, sale ? -l.qty : l.qty);
          await txn.insert('stock_moves', {
            'date': date,
            'product_id': l.productId,
            'from_loc': sale ? locationId : null,
            'to_loc': sale ? null : locationId,
            'qty': l.qty,
            'kind': kind,
            'doc_id': docId,
          });
          if (!sale && l.price > 0) {
            await txn.update('products', {'buy_price': l.price},
                where: 'id=?', whereArgs: [l.productId]);
          }
        }
      }
      for (final pay in payments) {
        if (pay.amount <= 0) continue;
        await _insertPayment(txn, pay,
            direction: kind == 'sale' ? 'in' : 'out',
            partnerId: partnerId,
            docId: docId,
            date: date);
      }
      return docId;
    });
  }

  static Future<void> deleteDocument(int id) async {
    await db.transaction((txn) async {
      final d = await txn.query('documents', where: 'id=?', whereArgs: [id]);
      if (d.isEmpty) return;
      final doc = d.first;
      final sale = doc['kind'] == 'sale';
      final loc = toI(doc['location_id']);
      final lines = await txn.query('doc_lines', where: 'doc_id=?', whereArgs: [id]);
      for (final l in lines) {
        final pid = toI(l['product_id']);
        if (pid != null && loc != null) {
          await _addStock(txn, pid, loc, sale ? toD(l['qty']) : -toD(l['qty']));
        }
      }
      await txn.delete('stock_moves', where: 'doc_id=?', whereArgs: [id]);
      await txn.delete('doc_lines', where: 'doc_id=?', whereArgs: [id]);
      await txn.delete('payments', where: 'doc_id=?', whereArgs: [id]);
      await txn.delete('documents', where: 'id=?', whereArgs: [id]);
    });
  }

  static Future<List<Map<String, dynamic>>> documents({
    String? kind,
    String? from,
    String? to,
    String search = '',
    int? partnerId,
    int limit = 500,
  }) async {
    final where = <String>[];
    final args = <Object?>[];
    if (kind != null) {
      where.add('d.kind=?');
      args.add(kind);
    }
    if (from != null) {
      where.add('d.date>=?');
      args.add(from);
    }
    if (to != null) {
      where.add('d.date<=?');
      args.add(to);
    }
    if (partnerId != null) {
      where.add('d.partner_id=?');
      args.add(partnerId);
    }
    if (search.trim().isNotEmpty) {
      where.add("(d.number LIKE ? OR IFNULL(p.name,'') LIKE ?)");
      args.addAll(['%${search.trim()}%', '%${search.trim()}%']);
    }
    final w = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    return db.rawQuery('''
      SELECT d.*, p.name AS partner_name, l.name AS location_name,
        (SELECT IFNULL(SUM(amount),0) FROM payments y WHERE y.doc_id=d.id AND y.status<>'bounced') AS paid
      FROM documents d
      LEFT JOIN partners p ON p.id=d.partner_id
      LEFT JOIN locations l ON l.id=d.location_id
      $w ORDER BY d.date DESC, d.id DESC LIMIT $limit''', args);
  }

  static Future<Map<String, dynamic>?> docFull(int id) async {
    final d = await db.rawQuery('''
      SELECT d.*, l.name AS location_name FROM documents d
      LEFT JOIN locations l ON l.id=d.location_id WHERE d.id=?''', [id]);
    if (d.isEmpty) return null;
    final doc = Map<String, dynamic>.from(d.first);
    final lines = await db.query('doc_lines', where: 'doc_id=?', whereArgs: [id], orderBy: 'id');
    final pays = await db.query('payments', where: 'doc_id=?', whereArgs: [id], orderBy: 'date, id');
    Map<String, dynamic>? partner;
    final pid = toI(doc['partner_id']);
    if (pid != null) partner = await DB.partner(pid);
    final paid = pays
        .where((y) => y['status'] != 'bounced')
        .fold<double>(0, (s, y) => s + toD(y['amount']));
    return {
      'doc': doc,
      'lines': lines,
      'payments': pays,
      'partner': partner,
      'paid': paid,
    };
  }

  // ---------------- Paiements / chèques ----------------
  static Future<int> _insertPayment(
    DatabaseExecutor ex,
    PaymentDraft pay, {
    required String direction,
    int? partnerId,
    int? docId,
    required String date,
  }) {
    return ex.insert('payments', {
      'direction': direction,
      'partner_id': partnerId,
      'doc_id': docId,
      'date': date,
      'amount': pay.amount,
      'method': pay.method,
      'cheque_no': pay.isPaper ? pay.chequeNo : null,
      'bank': pay.isPaper ? pay.bank : null,
      'due_date': pay.isPaper ? (pay.dueDate ?? date) : null,
      'status': pay.isPaper ? 'pending' : 'cashed',
      'notes': pay.notes,
    });
  }

  static Future<int> addPayment(PaymentDraft pay,
      {required String direction, int? partnerId, int? docId, required String date}) {
    return _insertPayment(db, pay,
        direction: direction, partnerId: partnerId, docId: docId, date: date);
  }

  static Future<void> setPaymentStatus(int id, String status) async {
    await db.update('payments', {'status': status}, where: 'id=?', whereArgs: [id]);
  }

  static Future<void> deletePayment(int id) async {
    await db.delete('payments', where: 'id=?', whereArgs: [id]);
  }

  static Future<List<Map<String, dynamic>>> cheques({required String direction, String? status}) async {
    final args = <Object?>[direction];
    var w = "y.direction=? AND y.method IN ('cheque','effet')";
    if (status != null) {
      w += ' AND y.status=?';
      args.add(status);
    }
    return db.rawQuery('''
      SELECT y.*, p.name AS partner_name, d.number AS doc_number
      FROM payments y
      LEFT JOIN partners p ON p.id=y.partner_id
      LEFT JOIN documents d ON d.id=y.doc_id
      WHERE $w ORDER BY y.due_date, y.id''', args);
  }

  // ---------------- Tableau de bord ----------------
  static Future<Map<String, double>> dashboard() async {
    final t = today();
    final in7 = isoDate(DateTime.now().add(const Duration(days: 7)));
    Future<double> one(String sql, [List<Object?> a = const []]) async {
      final r = await db.rawQuery(sql, a);
      return r.isEmpty ? 0 : toD(r.first.values.first);
    }

    return {
      'sales_today': await one(
          "SELECT IFNULL(SUM(total),0) FROM documents WHERE kind='sale' AND date=?", [t]),
      'count_today': await one(
          "SELECT COUNT(*) FROM documents WHERE kind='sale' AND date=?", [t]),
      'cash_today': await one(
          "SELECT IFNULL(SUM(amount),0) FROM payments WHERE direction='in' AND method='cash' AND date=?",
          [t]),
      'client_credit': await one('''
          SELECT IFNULL(SUM(b),0) FROM (SELECT $_balanceSql AS b FROM partners p
          WHERE p.type='client' AND p.active=1) WHERE b>0'''),
      'supplier_debt': await one('''
          SELECT IFNULL(SUM(b),0) FROM (SELECT $_balanceSql AS b FROM partners p
          WHERE p.type='supplier' AND p.active=1) WHERE b>0'''),
      'cheq_in_7': await one('''
          SELECT IFNULL(SUM(amount),0) FROM payments WHERE direction='in' AND status='pending'
          AND method IN ('cheque','effet') AND due_date<=?''', [in7]),
      'low_stock': (await lowStockCount()).toDouble(),
      'cheq_out_7': await one('''
          SELECT IFNULL(SUM(amount),0) FROM payments WHERE direction='out' AND status='pending'
          AND method IN ('cheque','effet') AND due_date<=?''', [in7]),
    };
  }

  /// Rapport d'une journée : ventes par emplacement + encaissements par mode
  static Future<Map<String, dynamic>> dayReport(String date) async {
    final byLoc = await db.rawQuery('''
      SELECT l.name, COUNT(d.id) AS n, IFNULL(SUM(d.total),0) AS total
      FROM documents d LEFT JOIN locations l ON l.id=d.location_id
      WHERE d.kind='sale' AND d.date=? GROUP BY d.location_id''', [date]);
    final byMethod = await db.rawQuery('''
      SELECT method, IFNULL(SUM(amount),0) AS total FROM payments
      WHERE direction='in' AND date=? GROUP BY method''', [date]);
    final products = await db.rawQuery('''
      SELECT dl.name, dl.unit, SUM(dl.qty) AS qty, SUM(dl.total) AS total
      FROM doc_lines dl JOIN documents d ON d.id=dl.doc_id
      WHERE d.kind='sale' AND d.date=? GROUP BY dl.product_id, dl.name ORDER BY total DESC''', [date]);
    return {'byLoc': byLoc, 'byMethod': byMethod, 'products': products};
  }

  // ---------------- Bénéfice ----------------
  static const _rev = '(dl.total * CASE WHEN d.subtotal = 0 THEN 1 ELSE d.total / d.subtotal END)';

  static Future<Map<String, dynamic>> profit(String from, String to) async {
    final tot = await db.rawQuery('''
      SELECT IFNULL(SUM($_rev),0) AS revenue, IFNULL(SUM(dl.qty * dl.cost),0) AS cost,
        COUNT(DISTINCT d.id) AS n
      FROM doc_lines dl JOIN documents d ON d.id = dl.doc_id
      WHERE d.kind = 'sale' AND d.date >= ? AND d.date <= ?''', [from, to]);
    final byProduct = await db.rawQuery('''
      SELECT dl.name, dl.unit, SUM(dl.qty) AS qty, SUM($_rev) AS revenue, SUM(dl.qty * dl.cost) AS cost
      FROM doc_lines dl JOIN documents d ON d.id = dl.doc_id
      WHERE d.kind = 'sale' AND d.date >= ? AND d.date <= ?
      GROUP BY dl.product_id, dl.name ORDER BY (SUM($_rev) - SUM(dl.qty * dl.cost)) DESC''', [from, to]);
    final byLoc = await db.rawQuery('''
      SELECT l.name, SUM($_rev) AS revenue, SUM(dl.qty * dl.cost) AS cost
      FROM doc_lines dl JOIN documents d ON d.id = dl.doc_id
      LEFT JOIN locations l ON l.id = d.location_id
      WHERE d.kind = 'sale' AND d.date >= ? AND d.date <= ?
      GROUP BY d.location_id ORDER BY revenue DESC''', [from, to]);
    final byDay = await db.rawQuery('''
      SELECT d.date, SUM($_rev) AS revenue, SUM(dl.qty * dl.cost) AS cost
      FROM doc_lines dl JOIN documents d ON d.id = dl.doc_id
      WHERE d.kind = 'sale' AND d.date >= ? AND d.date <= ?
      GROUP BY d.date ORDER BY d.date DESC''', [from, to]);
    return {
      'total': tot.isEmpty ? <String, Object?>{} : tot.first,
      'byProduct': byProduct,
      'byLoc': byLoc,
      'byDay': byDay,
    };
  }

  // ---------------- État de stock ----------------
  /// locationId null = tous les emplacements
  static Future<List<Map<String, dynamic>>> stockState({int? locationId}) async {
    final cond = locationId == null ? '' : 'AND s.location_id = $locationId';
    return db.rawQuery('''
      SELECT p.id, p.name, p.name_ar, p.unit, p.code, p.buy_price, p.sell_price, p.min_stock,
        IFNULL((SELECT SUM(s.qty) FROM stock s WHERE s.product_id = p.id $cond), 0) AS qty,
        IFNULL((SELECT SUM(s.qty) FROM stock s WHERE s.product_id = p.id), 0) AS qty_total
      FROM products p WHERE p.active = 1
      ORDER BY p.name COLLATE NOCASE''');
  }

  static Future<int> lowStockCount() async {
    final r = await db.rawQuery('''
      SELECT COUNT(*) AS n FROM products p WHERE p.active = 1 AND p.min_stock > 0 AND
        IFNULL((SELECT SUM(s.qty) FROM stock s WHERE s.product_id = p.id), 0) <= p.min_stock''');
    return r.isEmpty ? 0 : toI(r.first['n']) ?? 0;
  }
}
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'utils.dart';

/// Ligne en cours de saisie (vente/achat/transfert)
class LineDraft {
  int? productId;
  String name;
  String? nameAr;
  String? unit;
  double qty;
  double price;
  double tva;
  LineDraft({
    this.productId,
    required this.name,
    this.nameAr,
    this.unit,
    required this.qty,
    required this.price,
    this.tva = 0,
  });
  double get total => qty * price;
}

/// Paiement en cours de saisie
class PaymentDraft {
  double amount;
  String method; // cash, cheque, effet, virement, autre
  String? chequeNo;
  String? bank;
  String? dueDate;
  String? notes;
  PaymentDraft({
    required this.amount,
    this.method = 'cash',
    this.chequeNo,
    this.bank,
    this.dueDate,
    this.notes,
  });
  bool get isPaper => method == 'cheque' || method == 'effet';
}

const paymentMethods = ['cash', 'cheque', 'effet', 'virement', 'autre'];

String methodLabelFr(String m) {
  switch (m) {
    case 'cash':
      return 'Espèces';
    case 'cheque':
      return 'Chèque';
    case 'effet':
      return 'Effet (LCN)';
    case 'virement':
      return 'Virement';
    default:
      return 'Autre';
  }
}

String methodLabelAr(String m) {
  switch (m) {
    case 'cash':
      return 'نقدا';
    case 'cheque':
      return 'شيك';
    case 'effet':
      return 'كمبيالة';
    case 'virement':
      return 'تحويل';
    default:
      return 'أخرى';
  }
}

class DB {
  static late Database db;
  static final Map<String, String> settings = {};
  static const fileName = 'bon_pro.db';

  static Future<String> path() async => p.join(await getDatabasesPath(), fileName);

  static Future<void> init() async {
    db = await openDatabase(
      await path(),
      version: 1,
      onCreate: (d, v) async {
        await d.execute('CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)');
        await d.execute('''CREATE TABLE locations(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          type TEXT NOT NULL DEFAULT 'depot',
          active INTEGER NOT NULL DEFAULT 1)''');
        await d.execute('''CREATE TABLE products(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          name_ar TEXT,
          code TEXT,
          unit TEXT,
          sell_price REAL NOT NULL DEFAULT 0,
          buy_price REAL NOT NULL DEFAULT 0,
          tva REAL NOT NULL DEFAULT 20,
          active INTEGER NOT NULL DEFAULT 1)''');
        await d.execute('''CREATE TABLE stock(
          product_id INTEGER NOT NULL,
          location_id INTEGER NOT NULL,
          qty REAL NOT NULL DEFAULT 0,
          PRIMARY KEY(product_id, location_id))''');
        await d.execute('''CREATE TABLE stock_moves(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          date TEXT NOT NULL,
          product_id INTEGER NOT NULL,
          from_loc INTEGER,
          to_loc INTEGER,
          qty REAL NOT NULL,
          kind TEXT NOT NULL,
          doc_id INTEGER,
          note TEXT)''');
        await d.execute('''CREATE TABLE partners(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          type TEXT NOT NULL,
          name TEXT NOT NULL,
          phone TEXT,
          address TEXT,
          city TEXT,
          ice TEXT,
          credit_limit REAL NOT NULL DEFAULT 0,
          notes TEXT,
          active INTEGER NOT NULL DEFAULT 1)''');
        await d.execute('''CREATE TABLE documents(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          kind TEXT NOT NULL,
          type TEXT NOT NULL,
          number TEXT NOT NULL,
          date TEXT NOT NULL,
          created TEXT,
          partner_id INTEGER,
          location_id INTEGER,
          ref TEXT,
          subtotal REAL NOT NULL DEFAULT 0,
          discount REAL NOT NULL DEFAULT 0,
          total_ht REAL NOT NULL DEFAULT 0,
          total_tva REAL NOT NULL DEFAULT 0,
          total REAL NOT NULL DEFAULT 0,
          notes TEXT)''');
        await d.execute('''CREATE TABLE doc_lines(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          doc_id INTEGER NOT NULL,
          product_id INTEGER,
          name TEXT NOT NULL,
          name_ar TEXT,
          unit TEXT,
          qty REAL NOT NULL,
          price REAL NOT NULL,
          tva REAL NOT NULL DEFAULT 0,
          total REAL NOT NULL)''');
        await d.execute('''CREATE TABLE payments(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          direction TEXT NOT NULL,
          partner_id INTEGER,
          doc_id INTEGER,
          date TEXT NOT NULL,
          amount REAL NOT NULL,
          method TEXT NOT NULL,
          cheque_no TEXT,
          bank TEXT,
          due_date TEXT,
          status TEXT NOT NULL DEFAULT 'cashed',
          notes TEXT)''');
        await d.execute('CREATE INDEX idx_docs_partner ON documents(partner_id)');
        await d.execute('CREATE INDEX idx_pay_partner ON payments(partner_id)');
        await d.execute('CREATE INDEX idx_pay_doc ON payments(doc_id)');
        await d.execute('CREATE INDEX idx_lines_doc ON doc_lines(doc_id)');
        await d.insert('locations', {'name': 'Dépôt principal', 'type': 'depot'});
        await d.insert('locations', {'name': 'Camion 1', 'type': 'vehicle'});
      },
    );
    await loadSettings();
  }

  static Future<void> close() async {
    await db.close();
  }

  // ---------------- Paramètres ----------------
  static Future<void> loadSettings() async {
    settings.clear();
    final rows = await db.query('settings');
    for (final r in rows) {
      settings[r['key'] as String] = toS(r['value']);
    }
  }

  static String get(String key, [String def = '']) => settings[key] ?? def;

  static Future<void> set(String key, String value) async {
    settings[key] = value;
    await db.insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<String> _nextNumber(Transaction txn, String prefix, String date) async {
    final year = date.substring(0, 4);
    final key = 'seq_${prefix}_$year';
    final r = await txn.query('settings', where: 'key=?', whereArgs: [key]);
    final n = (r.isEmpty ? 0 : int.tryParse(toS(r.first['value'])) ?? 0) + 1;
    await txn.insert('settings', {'key': key, 'value': '$n'},
        conflictAlgorithm: ConflictAlgorithm.replace);
    settings[key] = '$n';
    return '$prefix-$year-${n.toString().padLeft(4, '0')}';
  }

  // ---------------- Emplacements ----------------
  static Future<List<Map<String, dynamic>>> locations() async =>
      db.query('locations', where: 'active=1', orderBy: 'type, name');

  static Future<int> saveLocation(Map<String, dynamic> m) async {
    final id = toI(m['id']);
    final data = Map<String, dynamic>.from(m)..remove('id');
    if (id == null) return db.insert('locations', data);
    await db.update('locations', data, where: 'id=?', whereArgs: [id]);
    return id;
  }

  // ---------------- Produits ----------------
  static Future<List<Map<String, dynamic>>> products({String search = '', int? locationId}) async {
    final s = '%${search.trim()}%';
    return db.rawQuery('''
      SELECT p.*,
        (SELECT IFNULL(SUM(qty),0) FROM stock WHERE product_id=p.id) AS stock_total,
        (SELECT IFNULL(SUM(qty),0) FROM stock WHERE product_id=p.id AND location_id=?) AS stock_here
      FROM products p
      WHERE p.active=1 AND (p.name LIKE ? OR IFNULL(p.name_ar,'') LIKE ? OR IFNULL(p.code,'') LIKE ?)
      ORDER BY p.name COLLATE NOCASE''', [locationId ?? -1, s, s, s]);
  }

  static Future<int> saveProduct(Map<String, dynamic> m) async {
    final id = toI(m['id']);
    final data = Map<String, dynamic>.from(m)..remove('id');
    if (id == null) return db.insert('products', data);
    await db.update('products', data, where: 'id=?', whereArgs: [id]);
    return id;
  }

  static Future<void> deleteProduct(int id) async {
    await db.update('products', {'active': 0}, where: 'id=?', whereArgs: [id]);
  }

  static Future<List<Map<String, dynamic>>> productStock(int productId) async {
    return db.rawQuery('''
      SELECT l.id, l.name, l.type, IFNULL(s.qty,0) AS qty
      FROM locations l LEFT JOIN stock s ON s.location_id=l.id AND s.product_id=?
      WHERE l.active=1 ORDER BY l.type, l.name''', [productId]);
  }

  static Future<List<Map<String, dynamic>>> stockAt(int locationId) async {
    return db.rawQuery('''
      SELECT p.id, p.name, p.name_ar, p.unit, p.buy_price, p.sell_price, s.qty
      FROM stock s JOIN products p ON p.id=s.product_id
      WHERE s.location_id=? AND p.active=1 AND s.qty<>0
      ORDER BY p.name COLLATE NOCASE''', [locationId]);
  }

  static Future<void> _addStock(DatabaseExecutor ex, int productId, int locId, double delta) async {
    final n = await ex.rawUpdate(
        'UPDATE stock SET qty = qty + ? WHERE product_id=? AND location_id=?',
        [delta, productId, locId]);
    if (n == 0) {
      await ex.insert('stock', {'product_id': productId, 'location_id': locId, 'qty': delta});
    }
  }

  static Future<double> stockQty(int productId, int locId) async {
    final r = await db.query('stock',
        where: 'product_id=? AND location_id=?', whereArgs: [productId, locId]);
    return r.isEmpty ? 0 : toD(r.first['qty']);
  }

  static Future<void> transfer({
    required int fromLoc,
    required int toLoc,
    required List<LineDraft> lines,
    required String date,
    String? note,
  }) async {
    await db.transaction((txn) async {
      for (final l in lines) {
        if (l.productId == null || l.qty == 0) continue;
        await _addStock(txn, l.productId!, fromLoc, -l.qty);
        await _addStock(txn, l.productId!, toLoc, l.qty);
        await txn.insert('stock_moves', {
          'date': date,
          'product_id': l.productId,
          'from_loc': fromLoc,
          'to_loc': toLoc,
          'qty': l.qty,
          'kind': 'transfer',
          'note': note,
        });
      }
    });
  }

  static Future<void> adjust(int locId, int productId, double newQty, String? note) async {
    await db.transaction((txn) async {
      final r = await txn.query('stock',
          where: 'product_id=? AND location_id=?', whereArgs: [productId, locId]);
      final cur = r.isEmpty ? 0.0 : toD(r.first['qty']);
      final delta = newQty - cur;
      if (delta == 0) return;
      await _addStock(txn, productId, locId, delta);
      await txn.insert('stock_moves', {
        'date': today(),
        'product_id': productId,
        'from_loc': delta < 0 ? locId : null,
        'to_loc': delta > 0 ? locId : null,
        'qty': delta.abs(),
        'kind': 'adjust',
        'note': note,
      });
    });
  }

  static Future<List<Map<String, dynamic>>> moves({int? locationId, int? productId, int limit = 300}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (locationId != null) {
      where.add('(m.from_loc=? OR m.to_loc=?)');
      args.addAll([locationId, locationId]);
    }
    if (productId != null) {
      where.add('m.product_id=?');
      args.add(productId);
    }
    final w = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    return db.rawQuery('''
      SELECT m.*, p.name AS product_name, p.unit,
        lf.name AS from_name, lt.name AS to_name, d.number AS doc_number
      FROM stock_moves m
      JOIN products p ON p.id=m.product_id
      LEFT JOIN locations lf ON lf.id=m.from_loc
      LEFT JOIN locations lt ON lt.id=m.to_loc
      LEFT JOIN documents d ON d.id=m.doc_id
      $w ORDER BY m.date DESC, m.id DESC LIMIT $limit''', args);
  }

  // ---------------- Clients / Fournisseurs ----------------
  static const _balanceSql = '''
    (SELECT IFNULL(SUM(d.total),0) FROM documents d WHERE d.partner_id=p.id) -
    (SELECT IFNULL(SUM(y.amount),0) FROM payments y WHERE y.partner_id=p.id AND y.status<>'bounced')''';

  static Future<List<Map<String, dynamic>>> partners(String type, {String search = ''}) async {
    final s = '%${search.trim()}%';
    return db.rawQuery('''
      SELECT p.*, $_balanceSql AS balance,
        (SELECT IFNULL(SUM(y.amount),0) FROM payments y WHERE y.partner_id=p.id AND y.status='pending') AS pending
      FROM partners p
      WHERE p.type=? AND p.active=1 AND (p.name LIKE ? OR IFNULL(p.phone,'') LIKE ? OR IFNULL(p.city,'') LIKE ?)
      ORDER BY p.name COLLATE NOCASE''', [type, s, s, s]);
  }

  static Future<Map<String, dynamic>?> partner(int id) async {
    final r = await db.rawQuery('''
      SELECT p.*, $_balanceSql AS balance,
        (SELECT IFNULL(SUM(y.amount),0) FROM payments y WHERE y.partner_id=p.id AND y.status='pending') AS pending
      FROM partners p WHERE p.id=?''', [id]);
    return r.isEmpty ? null : r.first;
  }

  static Future<double> partnerBalance(int id) async {
    final r = await partner(id);
    return toD(r?['balance']);
  }

  static Future<int> savePartner(Map<String, dynamic> m) async {
    final id = toI(m['id']);
    final data = Map<String, dynamic>.from(m)
      ..remove('id')
      ..remove('balance')
      ..remove('pending');
    if (id == null) return db.insert('partners', data);
    await db.update('partners', data, where: 'id=?', whereArgs: [id]);
    return id;
  }

  static Future<void> deletePartner(int id) async {
    await db.update('partners', {'active': 0}, where: 'id=?', whereArgs: [id]);
  }

  /// Relevé : documents (+) et paiements (-) avec solde cumulé
  static Future<List<Map<String, dynamic>>> statement(int partnerId) async {
    final docs = await db.query('documents',
        where: 'partner_id=?', whereArgs: [partnerId], orderBy: 'date, id');
    final pays = await db.rawQuery('''
      SELECT y.*, d.number AS doc_number FROM payments y
      LEFT JOIN documents d ON d.id=y.doc_id
      WHERE y.partner_id=? ORDER BY y.date, y.id''', [partnerId]);
    final items = <Map<String, dynamic>>[];
    for (final d in docs) {
      items.add({
        'date': d['date'],
        'order': 0,
        'kind': 'doc',
        'id': d['id'],
        'label': d['number'],
        'debit': toD(d['total']),
        'credit': 0.0,
      });
    }
    for (final y in pays) {
      final bounced = y['status'] == 'bounced';
      items.add({
        'date': y['date'],
        'order': 1,
        'kind': 'pay',
        'id': y['id'],
        'method': y['method'],
        'status': y['status'],
        'cheque_no': y['cheque_no'],
        'due_date': y['due_date'],
        'doc_number': y['doc_number'],
        'debit': 0.0,
        'credit': bounced ? 0.0 : toD(y['amount']),
        'amount': toD(y['amount']),
      });
    }
    items.sort((a, b) {
      final c = toS(a['date']).compareTo(toS(b['date']));
      if (c != 0) return c;
      return (a['order'] as int).compareTo(b['order'] as int);
    });
    double bal = 0;
    for (final it in items) {
      bal += toD(it['debit']) - toD(it['credit']);
      it['balance'] = bal;
    }
    return items.reversed.toList();
  }

  // ---------------- Documents ----------------
  static Future<int> saveDocument({
    required String kind, // sale | purchase
    required String type, // bon | facture (vente) ; achat
    required String date,
    int? partnerId,
    required int locationId,
    required List<LineDraft> lines,
    double discount = 0,
    String? ref,
    String? notes,
    List<PaymentDraft> payments = const [],
  }) async {
    final subtotal = lines.fold<double>(0, (s, l) => s + l.total);
    final total = subtotal - discount;
    final ratio = subtotal == 0 ? 1.0 : total / subtotal;
    double ht = 0;
    for (final l in lines) {
      ht += (l.total * ratio) / (1 + l.tva / 100);
    }
    final prefix = kind == 'purchase' ? 'BA' : (type == 'facture' ? 'FA' : 'BL');
    return db.transaction<int>((txn) async {
      final number = await _nextNumber(txn, prefix, date);
      final docId = await txn.insert('documents', {
        'kind': kind,
        'type': type,
        'number': number,
        'date': date,
        'created': nowStamp(),
        'partner_id': partnerId,
        'location_id': locationId,
        'ref': ref,
        'subtotal': subtotal,
        'discount': discount,
        'total_ht': ht,
        'total_tva': total - ht,
        'total': total,
        'notes': notes,
      });
      for (final l in lines) {
        await txn.insert('doc_lines', {
          'doc_id': docId,
          'product_id': l.productId,
          'name': l.name,
          'name_ar': l.nameAr,
          'unit': l.unit,
          'qty': l.qty,
          'price': l.price,
          'tva': l.tva,
          'total': l.total,
        });
        if (l.productId != null) {
          final sale = kind == 'sale';
          await _addStock(txn, l.productId!, locationId, sale ? -l.qty : l.qty);
          await txn.insert('stock_moves', {
            'date': date,
            'product_id': l.productId,
            'from_loc': sale ? locationId : null,
            'to_loc': sale ? null : locationId,
            'qty': l.qty,
            'kind': kind,
            'doc_id': docId,
          });
          if (!sale && l.price > 0) {
            await txn.update('products', {'buy_price': l.price},
                where: 'id=?', whereArgs: [l.productId]);
          }
        }
      }
      for (final pay in payments) {
        if (pay.amount <= 0) continue;
        await _insertPayment(txn, pay,
            direction: kind == 'sale' ? 'in' : 'out',
            partnerId: partnerId,
            docId: docId,
            date: date);
      }
      return docId;
    });
  }

  static Future<void> deleteDocument(int id) async {
    await db.transaction((txn) async {
      final d = await txn.query('documents', where: 'id=?', whereArgs: [id]);
      if (d.isEmpty) return;
      final doc = d.first;
      final sale = doc['kind'] == 'sale';
      final loc = toI(doc['location_id']);
      final lines = await txn.query('doc_lines', where: 'doc_id=?', whereArgs: [id]);
      for (final l in lines) {
        final pid = toI(l['product_id']);
        if (pid != null && loc != null) {
          await _addStock(txn, pid, loc, sale ? toD(l['qty']) : -toD(l['qty']));
        }
      }
      await txn.delete('stock_moves', where: 'doc_id=?', whereArgs: [id]);
      await txn.delete('doc_lines', where: 'doc_id=?', whereArgs: [id]);
      await txn.delete('payments', where: 'doc_id=?', whereArgs: [id]);
      await txn.delete('documents', where: 'id=?', whereArgs: [id]);
    });
  }

  static Future<List<Map<String, dynamic>>> documents({
    String? kind,
    String? from,
    String? to,
    String search = '',
    int? partnerId,
    int limit = 500,
  }) async {
    final where = <String>[];
    final args = <Object?>[];
    if (kind != null) {
      where.add('d.kind=?');
      args.add(kind);
    }
    if (from != null) {
      where.add('d.date>=?');
      args.add(from);
    }
    if (to != null) {
      where.add('d.date<=?');
      args.add(to);
    }
    if (partnerId != null) {
      where.add('d.partner_id=?');
      args.add(partnerId);
    }
    if (search.trim().isNotEmpty) {
      where.add("(d.number LIKE ? OR IFNULL(p.name,'') LIKE ?)");
      args.addAll(['%${search.trim()}%', '%${search.trim()}%']);
    }
    final w = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    return db.rawQuery('''
      SELECT d.*, p.name AS partner_name, l.name AS location_name,
        (SELECT IFNULL(SUM(amount),0) FROM payments y WHERE y.doc_id=d.id AND y.status<>'bounced') AS paid
      FROM documents d
      LEFT JOIN partners p ON p.id=d.partner_id
      LEFT JOIN locations l ON l.id=d.location_id
      $w ORDER BY d.date DESC, d.id DESC LIMIT $limit''', args);
  }

  static Future<Map<String, dynamic>?> docFull(int id) async {
    final d = await db.rawQuery('''
      SELECT d.*, l.name AS location_name FROM documents d
      LEFT JOIN locations l ON l.id=d.location_id WHERE d.id=?''', [id]);
    if (d.isEmpty) return null;
    final doc = Map<String, dynamic>.from(d.first);
    final lines = await db.query('doc_lines', where: 'doc_id=?', whereArgs: [id], orderBy: 'id');
    final pays = await db.query('payments', where: 'doc_id=?', whereArgs: [id], orderBy: 'date, id');
    Map<String, dynamic>? partner;
    final pid = toI(doc['partner_id']);
    if (pid != null) partner = await DB.partner(pid);
    final paid = pays
        .where((y) => y['status'] != 'bounced')
        .fold<double>(0, (s, y) => s + toD(y['amount']));
    return {
      'doc': doc,
      'lines': lines,
      'payments': pays,
      'partner': partner,
      'paid': paid,
    };
  }

  // ---------------- Paiements / chèques ----------------
  static Future<int> _insertPayment(
    DatabaseExecutor ex,
    PaymentDraft pay, {
    required String direction,
    int? partnerId,
    int? docId,
    required String date,
  }) {
    return ex.insert('payments', {
      'direction': direction,
      'partner_id': partnerId,
      'doc_id': docId,
      'date': date,
      'amount': pay.amount,
      'method': pay.method,
      'cheque_no': pay.isPaper ? pay.chequeNo : null,
      'bank': pay.isPaper ? pay.bank : null,
      'due_date': pay.isPaper ? (pay.dueDate ?? date) : null,
      'status': pay.isPaper ? 'pending' : 'cashed',
      'notes': pay.notes,
    });
  }

  static Future<int> addPayment(PaymentDraft pay,
      {required String direction, int? partnerId, int? docId, required String date}) {
    return _insertPayment(db, pay,
        direction: direction, partnerId: partnerId, docId: docId, date: date);
  }

  static Future<void> setPaymentStatus(int id, String status) async {
    await db.update('payments', {'status': status}, where: 'id=?', whereArgs: [id]);
  }

  static Future<void> deletePayment(int id) async {
    await db.delete('payments', where: 'id=?', whereArgs: [id]);
  }

  static Future<List<Map<String, dynamic>>> cheques({required String direction, String? status}) async {
    final args = <Object?>[direction];
    var w = "y.direction=? AND y.method IN ('cheque','effet')";
    if (status != null) {
      w += ' AND y.status=?';
      args.add(status);
    }
    return db.rawQuery('''
      SELECT y.*, p.name AS partner_name, d.number AS doc_number
      FROM payments y
      LEFT JOIN partners p ON p.id=y.partner_id
      LEFT JOIN documents d ON d.id=y.doc_id
      WHERE $w ORDER BY y.due_date, y.id''', args);
  }

  // ---------------- Tableau de bord ----------------
  static Future<Map<String, double>> dashboard() async {
    final t = today();
    final in7 = isoDate(DateTime.now().add(const Duration(days: 7)));
    Future<double> one(String sql, [List<Object?> a = const []]) async {
      final r = await db.rawQuery(sql, a);
      return r.isEmpty ? 0 : toD(r.first.values.first);
    }

    return {
      'sales_today': await one(
          "SELECT IFNULL(SUM(total),0) FROM documents WHERE kind='sale' AND date=?", [t]),
      'count_today': await one(
          "SELECT COUNT(*) FROM documents WHERE kind='sale' AND date=?", [t]),
      'cash_today': await one(
          "SELECT IFNULL(SUM(amount),0) FROM payments WHERE direction='in' AND method='cash' AND date=?",
          [t]),
      'client_credit': await one('''
          SELECT IFNULL(SUM(b),0) FROM (SELECT $_balanceSql AS b FROM partners p
          WHERE p.type='client' AND p.active=1) WHERE b>0'''),
      'supplier_debt': await one('''
          SELECT IFNULL(SUM(b),0) FROM (SELECT $_balanceSql AS b FROM partners p
          WHERE p.type='supplier' AND p.active=1) WHERE b>0'''),
      'cheq_in_7': await one('''
          SELECT IFNULL(SUM(amount),0) FROM payments WHERE direction='in' AND status='pending'
          AND method IN ('cheque','effet') AND due_date<=?''', [in7]),
      'cheq_out_7': await one('''
          SELECT IFNULL(SUM(amount),0) FROM payments WHERE direction='out' AND status='pending'
          AND method IN ('cheque','effet') AND due_date<=?''', [in7]),
    };
  }

  /// Rapport d'une journée : ventes par emplacement + encaissements par mode
  static Future<Map<String, dynamic>> dayReport(String date) async {
    final byLoc = await db.rawQuery('''
      SELECT l.name, COUNT(d.id) AS n, IFNULL(SUM(d.total),0) AS total
      FROM documents d LEFT JOIN locations l ON l.id=d.location_id
      WHERE d.kind='sale' AND d.date=? GROUP BY d.location_id''', [date]);
    final byMethod = await db.rawQuery('''
      SELECT method, IFNULL(SUM(amount),0) AS total FROM payments
      WHERE direction='in' AND date=? GROUP BY method''', [date]);
    final products = await db.rawQuery('''
      SELECT dl.name, dl.unit, SUM(dl.qty) AS qty, SUM(dl.total) AS total
      FROM doc_lines dl JOIN documents d ON d.id=dl.doc_id
      WHERE d.kind='sale' AND d.date=? GROUP BY dl.product_id, dl.name ORDER BY total DESC''', [date]);
    return {'byLoc': byLoc, 'byMethod': byMethod, 'products': products};
  }
}
