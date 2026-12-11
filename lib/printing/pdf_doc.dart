import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../db.dart' show methodLabelFr;
import '../utils.dart';
import 'print_data.dart';

pw.ThemeData? _theme;

Future<pw.ThemeData> _loadTheme() async {
  if (_theme != null) return _theme!;
  final reg = pw.Font.ttf(await rootBundle.load('assets/fonts/Tajawal-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Tajawal-Bold.ttf'));
  _theme = pw.ThemeData.withFont(base: reg, bold: bold);
  return _theme!;
}

pw.Widget _t(String s,
    {double size = 10, bool bold = false, pw.TextAlign? align, PdfColor? color}) {
  final ar = hasArabic(s);
  return pw.Text(
    s,
    textDirection: ar ? pw.TextDirection.rtl : pw.TextDirection.ltr,
    textAlign: align,
    style: pw.TextStyle(
      fontSize: size,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: color,
    ),
  );
}

pw.Widget _cell(String s, double fs,
    {bool bold = false, pw.TextAlign align = pw.TextAlign.left, PdfColor? bg}) {
  return pw.Container(
    color: bg,
    padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
    child: _t(s, size: fs, bold: bold, align: align),
  );
}

pw.Widget _header(double fs, PrintData? d, {String? titleFr, String? titleAr}) {
  final left = <pw.Widget>[
    _t(Company.name, size: fs * 1.7, bold: true, color: PdfColors.blue900),
    if (Company.nameAr.isNotEmpty) _t(Company.nameAr, size: fs * 1.4, bold: true),
    if (Company.address.isNotEmpty) _t(Company.address, size: fs),
    if (Company.phone.isNotEmpty) _t('Tél : ${Company.phone}', size: fs),
  ];
  final right = <pw.Widget>[
    pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: const pw.BoxDecoration(color: PdfColors.blue900),
      child: pw.Column(children: [
        _t(titleFr ?? d!.titleFr, size: fs * 1.5, bold: true, color: PdfColors.white),
        _t(titleAr ?? d!.titleAr, size: fs * 1.3, bold: true, color: PdfColors.white),
      ]),
    ),
    pw.SizedBox(height: 4),
    if (d != null) _t('N° : ${d.number}', size: fs * 1.1, bold: true),
    _t('Date : ${showDate(d == null ? today() : toS(d.doc['date']))}', size: fs),
  ];
  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: left)),
      pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: right),
    ],
  );
}

pw.Widget _footer(pw.Context ctx, double fs) {
  final legal = Company.legalLine();
  return pw.Column(children: [
    pw.Divider(thickness: 0.5, color: PdfColors.grey600),
    if (legal.isNotEmpty) _t(legal, size: fs * 0.8, align: pw.TextAlign.center),
    if (Company.rib.isNotEmpty) _t('RIB : ${Company.rib}', size: fs * 0.8, align: pw.TextAlign.center),
    _t('Page ${ctx.pageNumber}/${ctx.pagesCount}', size: fs * 0.7, color: PdfColors.grey700),
  ]);
}

pw.Widget _partnerBox(PrintData d, double fs) {
  final p = d.partner;
  final rows = <pw.Widget>[
    _t('${d.partnerLabelFr} / ${d.partnerLabelAr}', size: fs * 0.85, color: PdfColors.grey700),
    _t(d.partnerName, size: fs * 1.2, bold: true),
  ];
  if (p != null) {
    final addr = [toS(p['address']), toS(p['city'])].where((e) => e.isNotEmpty).join(' - ');
    if (addr.isNotEmpty) rows.add(_t(addr, size: fs));
    if (toS(p['phone']).isNotEmpty) rows.add(_t('Tél : ${toS(p['phone'])}', size: fs));
    if (toS(p['ice']).isNotEmpty) rows.add(_t('ICE : ${toS(p['ice'])}', size: fs, bold: true));
  }
  final ref = toS(d.doc['ref']);
  return pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
    pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(6),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(width: 0.6, color: PdfColors.grey600),
          borderRadius: pw.BorderRadius.circular(4),
        ),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: rows),
      ),
    ),
    pw.SizedBox(width: 10),
    pw.Container(
      width: 150,
      padding: const pw.EdgeInsets.all(6),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        if (toS(d.doc['location_name']).isNotEmpty) _t('Départ : ${toS(d.doc['location_name'])}', size: fs * 0.9),
        if (ref.isNotEmpty) _t('Réf : $ref', size: fs * 0.9),
      ]),
    ),
  ]);
}

pw.Widget _linesTable(PrintData d, double fs) {
  final fact = d.isFacture;
  const head = PdfColors.blue100;
  final header = fact
      ? ['Désignation', 'Qté', 'P.U. HT', 'TVA', 'Montant HT']
      : ['Désignation', 'Qté', 'P.U.', 'Montant'];
  final rows = <pw.TableRow>[
    pw.TableRow(children: [
      for (int i = 0; i < header.length; i++)
        _cell(header[i], fs, bold: true, bg: head, align: i == 0 ? pw.TextAlign.left : pw.TextAlign.right),
    ]),
  ];
  for (final l in d.lines) {
    final name = toS(l['name']);
    final ar = toS(l['name_ar']);
    final unit = toS(l['unit']);
    final rate = toD(l['tva']);
    final price = toD(l['price']);
    final tot = toD(l['total']);
    final pu = fact ? price / (1 + rate / 100) : price;
    final mt = fact ? tot / (1 + rate / 100) : tot;
    final desc = pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        _t(name, size: fs),
        if (ar.isNotEmpty && ar != name) _t(ar, size: fs * 0.9, color: PdfColors.grey800),
      ]),
    );
    rows.add(pw.TableRow(children: [
      desc,
      _cell('${qtyFmt(toD(l['qty']))}${unit.isEmpty ? '' : ' $unit'}', fs, align: pw.TextAlign.right),
      _cell(money(pu, dh: false), fs, align: pw.TextAlign.right),
      if (fact) _cell('${qtyFmt(rate)}%', fs, align: pw.TextAlign.right),
      _cell(money(mt, dh: false), fs, align: pw.TextAlign.right),
    ]));
  }
  return pw.Table(
    border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey600),
    columnWidths: fact
        ? {
            0: const pw.FlexColumnWidth(5),
            1: const pw.FlexColumnWidth(1.3),
            2: const pw.FlexColumnWidth(1.8),
            3: const pw.FlexColumnWidth(1),
            4: const pw.FlexColumnWidth(2),
          }
        : {
            0: const pw.FlexColumnWidth(5),
            1: const pw.FlexColumnWidth(1.3),
            2: const pw.FlexColumnWidth(1.8),
            3: const pw.FlexColumnWidth(2),
          },
    children: rows,
  );
}

pw.Widget _totRow(String fr, String ar, String v, double fs, {bool big = false}) {
  return pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    color: big ? PdfColors.blue900 : null,
    child: pw.Row(children: [
      _t(fr, size: big ? fs * 1.2 : fs, bold: big, color: big ? PdfColors.white : null),
      pw.SizedBox(width: 4),
      _t(ar, size: big ? fs * 1.1 : fs * 0.9, bold: big, color: big ? PdfColors.white : PdfColors.grey700),
      pw.Spacer(),
      _t(v, size: big ? fs * 1.2 : fs, bold: true, color: big ? PdfColors.white : null),
    ]),
  );
}

pw.Widget _totals(PrintData d, double fs) {
  final rows = <pw.Widget>[];
  if (d.isFacture) {
    double htBefore = 0;
    for (final l in d.lines) {
      htBefore += toD(l['total']) / (1 + toD(l['tva']) / 100);
    }
    final ht = toD(d.doc['total_ht']);
    if (d.discount != 0) {
      rows.add(_totRow('Total HT brut', '', money(htBefore), fs));
      rows.add(_totRow('Remise HT', 'التخفيض', '-${money(htBefore - ht)}', fs));
    }
    rows.add(_totRow('Total HT', 'بدون ضريبة', money(ht), fs));
    d.tvaBreakdown().forEach((rate, v) {
      rows.add(_totRow('TVA ${qtyFmt(rate)}%', 'الضريبة', money(v[1]), fs));
    });
    rows.add(_totRow('Total TTC', 'المجموع', money(d.total), fs, big: true));
  } else {
    if (d.discount != 0) {
      rows.add(_totRow('Sous-total', '', money(d.subtotal), fs));
      rows.add(_totRow('Remise', 'التخفيض', '-${money(d.discount)}', fs));
    }
    rows.add(_totRow('Total', 'المجموع', money(d.total), fs, big: true));
  }
  rows.add(_totRow('Payé', 'المدفوع', money(d.paid), fs));
  rows.add(_totRow('Reste', 'الباقي', money(d.rest), fs));
  if (d.isSale && d.partner != null) {
    rows.add(_totRow('Solde client', 'رصيد الزبون', money(d.partnerBalance), fs));
  }
  return pw.Container(
    width: 250,
    decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.5, color: PdfColors.grey600)),
    child: pw.Column(children: rows),
  );
}

pw.Widget _paymentsInfo(PrintData d, double fs) {
  if (d.payments.isEmpty) return pw.SizedBox();
  final rows = <pw.Widget>[_t('Règlement :', size: fs, bold: true)];
  for (final y in d.payments) {
    final m = toS(y['method']);
    var s = '${methodLabelFr(m)} : ${money(toD(y['amount']))}';
    if (m == 'cheque' || m == 'effet') {
      s += '  N° ${toS(y['cheque_no'])}  ${toS(y['bank'])}  échéance ${showDate(toS(y['due_date']))}';
    }
    rows.add(_t(s, size: fs * 0.9));
  }
  return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: rows);
}

Future<Uint8List> buildDocPdf(PrintData d, PdfPageFormat format) async {
  final theme = await _loadTheme();
  final a5 = format.width < 450;
  final fs = a5 ? 8.0 : 10.0;
  final doc = pw.Document(title: d.number);
  doc.addPage(pw.MultiPage(
    pageFormat: format,
    theme: theme,
    margin: pw.EdgeInsets.all(a5 ? 18 : 32),
    footer: (ctx) => _footer(ctx, fs),
    build: (ctx) => [
      _header(fs, d),
      pw.SizedBox(height: 10),
      _partnerBox(d, fs),
      pw.SizedBox(height: 10),
      _linesTable(d, fs),
      pw.SizedBox(height: 8),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(child: _paymentsInfo(d, fs)),
        pw.SizedBox(width: 10),
        _totals(d, fs),
      ]),
      pw.SizedBox(height: 10),
      if (d.isFacture)
        _t('Arrêtée la présente facture à la somme de : ${amountInWords(d.total)} TTC.',
            size: fs, bold: true),
      if (toS(d.doc['notes']).isNotEmpty) ...[
        pw.SizedBox(height: 6),
        _t('Note : ${toS(d.doc['notes'])}', size: fs),
      ],
      pw.SizedBox(height: 24),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        _t(d.isSale ? 'Signature client / توقيع الزبون' : 'Signature', size: fs),
        _t('Cachet et signature / الختم والتوقيع', size: fs),
      ]),
    ],
  ));
  return doc.save();
}

Future<Uint8List> buildStatementPdf(
    Map<String, dynamic> partner, List<Map<String, dynamic>> st, PdfPageFormat format) async {
  final theme = await _loadTheme();
  const fs = 10.0;
  final isClient = partner['type'] == 'client';
  final doc = pw.Document(title: 'Releve ${toS(partner['name'])}');
  final chrono = st.reversed.toList();
  doc.addPage(pw.MultiPage(
    pageFormat: format,
    theme: theme,
    margin: const pw.EdgeInsets.all(32),
    footer: (ctx) => _footer(ctx, fs),
    build: (ctx) => [
      _header(fs, null, titleFr: 'RELEVÉ DE COMPTE', titleAr: 'كشف الحساب'),
      pw.SizedBox(height: 10),
      _t('${isClient ? 'Client' : 'Fournisseur'} : ${toS(partner['name'])}', size: fs * 1.3, bold: true),
      if (toS(partner['phone']).isNotEmpty) _t('Tél : ${toS(partner['phone'])}', size: fs),
      pw.SizedBox(height: 10),
      pw.Table(
        border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey600),
        columnWidths: const {
          0: pw.FlexColumnWidth(1.4),
          1: pw.FlexColumnWidth(3.5),
          2: pw.FlexColumnWidth(1.6),
          3: pw.FlexColumnWidth(1.6),
          4: pw.FlexColumnWidth(1.8),
        },
        children: [
          pw.TableRow(children: [
            for (final h in ['Date', 'Libellé', 'Débit', 'Crédit', 'Solde'])
              _cell(h, fs, bold: true, bg: PdfColors.blue100),
          ]),
          for (final it in chrono)
            pw.TableRow(children: [
              _cell(showDate(toS(it['date'])), fs),
              _cell(
                  it['kind'] == 'doc'
                      ? toS(it['label'])
                      : '${methodLabelFr(toS(it['method']))}${toS(it['cheque_no']).isNotEmpty ? ' N° ${toS(it['cheque_no'])}' : ''}${it['status'] == 'bounced' ? ' (IMPAYÉ)' : it['status'] == 'pending' ? ' (éch. ${showDate(toS(it['due_date']))})' : ''}',
                  fs),
              _cell(toD(it['debit']) == 0 ? '' : money(toD(it['debit']), dh: false), fs,
                  align: pw.TextAlign.right),
              _cell(toD(it['credit']) == 0 ? '' : money(toD(it['credit']), dh: false), fs,
                  align: pw.TextAlign.right),
              _cell(money(toD(it['balance']), dh: false), fs, align: pw.TextAlign.right),
            ]),
        ],
      ),
      pw.SizedBox(height: 10),
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Container(
          width: 250,
          child: pw.Column(children: [
            _totRow('Solde', 'الرصيد', money(toD(partner['balance'])), fs, big: true),
            if (toD(partner['pending']) > 0)
              _totRow('Chèques en attente', 'شيكات', money(toD(partner['pending'])), fs),
          ]),
        ),
      ),
    ],
  ));
  return doc.save();
}

Future<Uint8List> buildStockPdf(List<Map<String, dynamic>> rows, String locName) async {
  final theme = await _loadTheme();
  const fs = 9.5;
  double qt = 0, vb = 0, vs = 0;
  for (final x in rows) {
    final q = toD(x['qty']);
    qt += q;
    vb += q * toD(x['buy_price']);
    vs += q * toD(x['sell_price']);
  }
  final doc = pw.Document(title: 'Etat de stock');
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    theme: theme,
    margin: const pw.EdgeInsets.all(28),
    footer: (ctx) => _footer(ctx, fs),
    build: (ctx) => [
      _header(fs, null, titleFr: 'ÉTAT DE STOCK', titleAr: 'حالة المخزون'),
      pw.SizedBox(height: 8),
      _t('Emplacement : $locName', size: fs * 1.2, bold: true),
      pw.SizedBox(height: 8),
      pw.Table(
        border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey600),
        columnWidths: const {
          0: pw.FlexColumnWidth(4.5),
          1: pw.FlexColumnWidth(1.4),
          2: pw.FlexColumnWidth(1.6),
          3: pw.FlexColumnWidth(1.8),
          4: pw.FlexColumnWidth(1.8),
        },
        children: [
          pw.TableRow(children: [
            for (final h in ['Désignation', 'Qté', 'P.A.', 'Valeur achat', 'Valeur vente'])
              _cell(h, fs, bold: true, bg: PdfColors.blue100),
          ]),
          for (final x in rows)
            pw.TableRow(
              decoration: toD(x['min_stock']) > 0 && toD(x['qty_total']) <= toD(x['min_stock'])
                  ? const pw.BoxDecoration(color: PdfColors.red50)
                  : null,
              children: [
                _cell(toS(x['name']), fs),
                _cell('${qtyFmt(toD(x['qty']))} ${toS(x['unit'])}', fs, align: pw.TextAlign.right),
                _cell(money(toD(x['buy_price']), dh: false), fs, align: pw.TextAlign.right),
                _cell(money(toD(x['qty']) * toD(x['buy_price']), dh: false), fs, align: pw.TextAlign.right),
                _cell(money(toD(x['qty']) * toD(x['sell_price']), dh: false), fs, align: pw.TextAlign.right),
              ],
            ),
        ],
      ),
      pw.SizedBox(height: 10),
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Container(
          width: 260,
          child: pw.Column(children: [
            _totRow('Produits', 'السلع', '${rows.length}  (${qtyFmt(qt)} u.)', fs),
            _totRow('Valeur vente', 'قيمة البيع', money(vs), fs),
            _totRow('Valeur achat', 'قيمة الشراء', money(vb), fs, big: true),
          ]),
        ),
      ),
    ],
  ));
  return doc.save();
}

PdfPageFormat formatFor(String f) => f == 'A5' ? PdfPageFormat.a5 : PdfPageFormat.a4;

class PdfOut {
  static Future<void> stockState(List<Map<String, dynamic>> rows, String locName, {required bool share}) async {
    final bytes = await buildStockPdf(rows, locName);
    if (share) {
      await Printing.sharePdf(bytes: bytes, filename: 'Etat-de-stock-${today()}.pdf');
    } else {
      await Printing.layoutPdf(
          onLayout: (_) async => bytes, name: 'Etat de stock', format: PdfPageFormat.a4, dynamicLayout: false);
    }
  }

  static Future<void> printDoc(PrintData d, String f) async {
    final format = formatFor(f);
    final bytes = await buildDocPdf(d, format);
    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: d.number,
      format: format,
      dynamicLayout: false,
    );
  }

  static Future<void> shareDoc(PrintData d, String f) async {
    final bytes = await buildDocPdf(d, formatFor(f));
    await Printing.sharePdf(bytes: bytes, filename: '${d.number}.pdf');
  }

  static Future<void> shareStatement(Map<String, dynamic> partner, List<Map<String, dynamic>> st) async {
    final bytes = await buildStatementPdf(partner, st, PdfPageFormat.a4);
    final name = toS(partner['name']).replaceAll(RegExp(r'[^A-Za-z0-9_\- ]'), '').trim();
    await Printing.sharePdf(bytes: bytes, filename: 'Releve ${name.isEmpty ? partner['id'] : name}.pdf');
  }

  static Future<void> printStatement(Map<String, dynamic> partner, List<Map<String, dynamic>> st) async {
    final bytes = await buildStatementPdf(partner, st, PdfPageFormat.a4);
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: 'Releve', format: PdfPageFormat.a4, dynamicLayout: false);
  }
}

/// Titre d'un bon de transfert selon son numéro
List<String> transferTitles(String number) {
  if (number.startsWith('BC')) return ['BON DE CHARGEMENT', 'وصل الشحن'];
  if (number.startsWith('BR')) return ['BON DE RETOUR', 'وصل الإرجاع'];
  return ['BON DE TRANSFERT', 'وصل التحويل'];
}

Future<Uint8List> buildTransferPdf(Map<String, dynamic> t, List<Map<String, dynamic>> lines, PdfPageFormat format) async {
  final theme = await _loadTheme();
  final a5 = format.width < 450;
  final fs = a5 ? 8.0 : 10.0;
  final titles = transferTitles(toS(t['number']));
  double qt = 0, val = 0;
  for (final l in lines) {
    qt += toD(l['qty']);
    val += toD(l['qty']) * toD(l['sell_price']);
  }
  final doc = pw.Document(title: toS(t['number']));
  doc.addPage(pw.MultiPage(
    pageFormat: format,
    theme: theme,
    margin: pw.EdgeInsets.all(a5 ? 18 : 32),
    footer: (ctx) => _footer(ctx, fs),
    build: (ctx) => [
      _header(fs, null, titleFr: titles[0], titleAr: titles[1]),
      pw.SizedBox(height: 6),
      _t('N° : ${toS(t['number'])}    Date : ${showDate(toS(t['date']))}', size: fs * 1.1, bold: true),
      pw.SizedBox(height: 6),
      _t('De : ${toS(t['from_name'])}   →   Vers : ${toS(t['to_name'])}', size: fs * 1.1),
      if (toS(t['note']).isNotEmpty) _t('Note : ${toS(t['note'])}', size: fs),
      pw.SizedBox(height: 10),
      pw.Table(
        border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey600),
        columnWidths: const {
          0: pw.FlexColumnWidth(5),
          1: pw.FlexColumnWidth(1.6),
          2: pw.FlexColumnWidth(1.8),
          3: pw.FlexColumnWidth(2),
        },
        children: [
          pw.TableRow(children: [
            for (final h in ['Désignation', 'Qté', 'P.U.', 'Valeur'])
              _cell(h, fs, bold: true, bg: PdfColors.blue100),
          ]),
          for (final l in lines)
            pw.TableRow(children: [
              _cell(toS(l['name']), fs),
              _cell('${qtyFmt(toD(l['qty']))} ${toS(l['unit'])}', fs, align: pw.TextAlign.right),
              _cell(money(toD(l['sell_price']), dh: false), fs, align: pw.TextAlign.right),
              _cell(money(toD(l['qty']) * toD(l['sell_price']), dh: false), fs, align: pw.TextAlign.right),
            ]),
        ],
      ),
      pw.SizedBox(height: 10),
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Container(
          width: 250,
          child: pw.Column(children: [
            _totRow('Articles', 'عدد السلع', '${lines.length}  (${qtyFmt(qt)} u.)', fs),
            _totRow('Valeur (prix vente)', 'القيمة', money(val), fs, big: true),
          ]),
        ),
      ),
      pw.SizedBox(height: 30),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        _t('Magasinier / المخزني', size: fs),
        _t('Chauffeur / السائق', size: fs),
      ]),
    ],
  ));
  return doc.save();
}

Future<void> outputTransferPdf(Map<String, dynamic> t, List<Map<String, dynamic>> lines, String f,
    {required bool share}) async {
  final format = formatFor(f);
  final bytes = await buildTransferPdf(t, lines, format);
  if (share) {
    await Printing.sharePdf(bytes: bytes, filename: '${toS(t['number'])}.pdf');
  } else {
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: toS(t['number']), format: format, dynamicLayout: false);
  }
}
