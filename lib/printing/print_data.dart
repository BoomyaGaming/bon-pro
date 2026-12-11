import '../db.dart';
import '../utils.dart';

/// Toutes les infos nécessaires pour imprimer un document.
class PrintData {
  final Map<String, dynamic> doc;
  final List<Map<String, dynamic>> lines;
  final List<Map<String, dynamic>> payments;
  final Map<String, dynamic>? partner;
  final double paid;

  PrintData({
    required this.doc,
    required this.lines,
    required this.payments,
    required this.partner,
    required this.paid,
  });

  static PrintData fromFull(Map<String, dynamic> f) => PrintData(
        doc: Map<String, dynamic>.from(f['doc'] as Map),
        lines: (f['lines'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        payments: (f['payments'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        partner: f['partner'] == null ? null : Map<String, dynamic>.from(f['partner'] as Map),
        paid: toD(f['paid']),
      );

  static Future<PrintData?> load(int docId) async {
    final f = await DB.docFull(docId);
    return f == null ? null : fromFull(f);
  }

  bool get isSale => doc['kind'] == 'sale';
  bool get isFacture => doc['type'] == 'facture';
  String get number => toS(doc['number']);
  double get total => toD(doc['total']);
  double get subtotal => toD(doc['subtotal']);
  double get discount => toD(doc['discount']);
  double get rest => total - paid;

  String get titleFr {
    if (!isSale) return "BON D'ACHAT";
    return isFacture ? 'FACTURE' : 'BON DE LIVRAISON';
  }

  String get titleAr {
    if (!isSale) return 'وصل الشراء';
    return isFacture ? 'فاتورة' : 'وصل التسليم';
  }

  String get partnerLabelFr => isSale ? 'Client' : 'Fournisseur';
  String get partnerLabelAr => isSale ? 'الزبون' : 'المورد';

  String get partnerName => partner == null
      ? (isSale ? 'Client comptoir' : '-')
      : toS(partner!['name']);

  /// Solde total du client après ce document (crédit)
  double get partnerBalance => toD(partner?['balance']);

  String get methodsText {
    final ms = payments.map((y) => methodLabelFr(toS(y['method']))).toSet().toList();
    return ms.join(' + ');
  }

  /// Ventilation TVA par taux (après remise)
  Map<double, List<double>> tvaBreakdown() {
    final ratio = subtotal == 0 ? 1.0 : total / subtotal;
    final m = <double, List<double>>{};
    for (final l in lines) {
      final rate = toD(l['tva']);
      final ttc = toD(l['total']) * ratio;
      final ht = ttc / (1 + rate / 100);
      final cur = m[rate] ?? [0.0, 0.0];
      cur[0] += ht;
      cur[1] += ttc - ht;
      m[rate] = cur;
    }
    return m;
  }
}

class Company {
  static String get name => DB.get('company_name', 'Ma Société');
  static String get nameAr => DB.get('company_name_ar');
  static String get phone => DB.get('company_phone');
  static String get address => DB.get('company_address');
  static String get ice => DB.get('company_ice');
  static String get rc => DB.get('company_rc');
  static String get iff => DB.get('company_if');
  static String get patente => DB.get('company_patente');
  static String get rib => DB.get('company_rib');
  static String get footer => DB.get('ticket_footer', 'Merci pour votre confiance');

  static String legalLine() {
    final parts = <String>[];
    if (ice.isNotEmpty) parts.add('ICE: $ice');
    if (rc.isNotEmpty) parts.add('RC: $rc');
    if (iff.isNotEmpty) parts.add('IF: $iff');
    if (patente.isNotEmpty) parts.add('Patente: $patente');
    return parts.join('  |  ');
  }
}

/// Facture groupée (plusieurs bons) -> données d'impression
PrintData invoicePrintData(Map<String, dynamic> f) {
  final inv = Map<String, dynamic>.from(f['invoice'] as Map);
  final bons = (f['bons'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  final src = (f['lines'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  final grouped = toI(inv['grouped']) == 1;
  final lines = <Map<String, dynamic>>[];
  if (grouped) {
    final idx = <String, Map<String, dynamic>>{};
    for (final l in src) {
      final key = '${l['product_id']}|${l['name']}|${toD(l['price'])}|${toD(l['tva'])}';
      final cur = idx[key];
      if (cur == null) {
        final c = Map<String, dynamic>.from(l);
        idx[key] = c;
        lines.add(c);
      } else {
        cur['qty'] = toD(cur['qty']) + toD(l['qty']);
        cur['total'] = toD(cur['total']) + toD(l['total']);
      }
    }
  } else {
    for (final l in src) {
      final c = Map<String, dynamic>.from(l);
      c['name'] = '${toS(l['name'])} (${toS(l['doc_number'])})';
      lines.add(c);
    }
  }
  final doc = <String, dynamic>{
    'kind': 'sale',
    'type': 'facture',
    'number': inv['number'],
    'date': inv['date'],
    'created': inv['created'],
    'subtotal': toD(inv['subtotal']),
    'discount': toD(inv['discount']),
    'total_ht': toD(inv['total_ht']),
    'total_tva': toD(inv['total_tva']),
    'total': toD(inv['total']),
    'notes': 'Bons de livraison N° ${bons.map((b) => toS(b['number'])).join(', ')}',
    'location_name': '',
  };
  return PrintData(
    doc: doc,
    lines: lines,
    payments: (f['payments'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
    partner: f['partner'] == null ? null : Map<String, dynamic>.from(f['partner'] as Map),
    paid: toD(f['paid']),
  );
}

Future<PrintData?> loadInvoicePrintData(int invoiceId) async {
  final f = await DB.invoiceFull(invoiceId);
  return f == null ? null : invoicePrintData(f);
}
