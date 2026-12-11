import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../db.dart';
import '../utils.dart';
import 'print_data.dart';

/// Le ticket est dessiné comme une image (comme ça l'arabe et le français
/// s'impriment correctement sur n'importe quelle imprimante thermique),
/// puis envoyé en ESC/POS raster (GS v 0).

const int dots58 = 384;
const int dots80 = 576;

TextPainter _tp(String s, double size, bool bold, double maxW, TextAlign align,
    {double? minW}) {
  final tp = TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        fontFamily: 'Tajawal',
        fontSize: size,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        color: Colors.black,
        height: 1.2,
      ),
    ),
    textDirection: hasArabic(s) ? TextDirection.rtl : TextDirection.ltr,
    textAlign: align,
  );
  tp.layout(minWidth: minW ?? 0, maxWidth: math.max(10, maxW));
  return tp;
}

abstract class TItem {
  double layout(double w);
  void paint(Canvas c, double y, double w);
}

class TText extends TItem {
  final String s;
  final double size;
  final bool bold;
  final TextAlign align;
  late TextPainter _p;
  TText(this.s, {this.size = 20, this.bold = false, this.align = TextAlign.left});
  @override
  double layout(double w) {
    final a = (align == TextAlign.left && hasArabic(s)) ? TextAlign.right : align;
    _p = _tp(s, size, bold, w, a, minW: w);
    return _p.height;
  }

  @override
  void paint(Canvas c, double y, double w) => _p.paint(c, Offset(0, y));
}

/// Ligne : libellé français + libellé arabe à gauche, valeur à droite
class TRow extends TItem {
  final String fr;
  final String ar;
  final String value;
  final double size;
  final bool bold;
  late TextPainter _f, _a, _v;
  TRow(this.fr, this.ar, this.value, {this.size = 20, this.bold = false});
  @override
  double layout(double w) {
    _v = _tp(value, size, bold, w * 0.6, TextAlign.right);
    final avail = w - _v.width - 8;
    _f = _tp(fr, size, bold, avail, TextAlign.left);
    _a = _tp(ar, size * 0.95, bold, math.max(10, avail - _f.width - 6), TextAlign.left);
    return [_f.height, _a.height, _v.height].reduce(math.max);
  }

  @override
  void paint(Canvas c, double y, double w) {
    _f.paint(c, Offset(0, y));
    if (ar.isNotEmpty) _a.paint(c, Offset(_f.width + 6, y));
    _v.paint(c, Offset(w - _v.width, y));
  }
}

/// Deux textes : un à gauche, un à droite
class TPair extends TItem {
  final String left;
  final String right;
  final double size;
  final bool bold;
  late TextPainter _l, _r;
  TPair(this.left, this.right, {this.size = 20, this.bold = false});
  @override
  double layout(double w) {
    _r = _tp(right, size, bold, w * 0.6, TextAlign.right);
    _l = _tp(left, size, bold, w - _r.width - 8, TextAlign.left);
    return math.max(_l.height, _r.height);
  }

  @override
  void paint(Canvas c, double y, double w) {
    _l.paint(c, Offset(0, y));
    _r.paint(c, Offset(w - _r.width, y));
  }
}

class TDivider extends TItem {
  final bool solid;
  TDivider({this.solid = false});
  @override
  double layout(double w) => 12;
  @override
  void paint(Canvas c, double y, double w) {
    final p = Paint()
      ..color = Colors.black
      ..strokeWidth = solid ? 2 : 1.5;
    final yy = y + 6;
    if (solid) {
      c.drawLine(Offset(0, yy), Offset(w, yy), p);
      return;
    }
    double x = 0;
    while (x < w) {
      c.drawLine(Offset(x, yy), Offset(math.min(w, x + 6), yy), p);
      x += 10;
    }
  }
}

class TSpace extends TItem {
  final double h;
  TSpace(this.h);
  @override
  double layout(double w) => h;
  @override
  void paint(Canvas c, double y, double w) {}
}

/// Dessine la liste d'éléments sur une image blanche de [widthPx] points.
Future<ui.Image> renderItems(List<TItem> items, int widthPx) async {
  final w = widthPx.toDouble();
  const pad = 6.0;
  final inner = w - pad * 2;
  final hs = <double>[];
  double h = 8;
  for (final it in items) {
    final ih = it.layout(inner);
    hs.add(ih);
    h += ih;
  }
  h += 16;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = Colors.white);
  double y = 8;
  c.save();
  c.translate(pad, 0);
  for (int i = 0; i < items.length; i++) {
    items[i].paint(c, y, inner);
    y += hs[i];
  }
  c.restore();
  final pic = rec.endRecording();
  return pic.toImage(widthPx, h.ceil());
}

/// Image -> commandes ESC/POS (raster GS v 0), par bandes.
Future<List<int>> imageToEscPos(ui.Image img, {bool cut = true}) async {
  final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  final px = bd!.buffer.asUint8List();
  final w = img.width, h = img.height;
  final bpr = (w + 7) ~/ 8;
  final out = <int>[0x1B, 0x40]; // init
  const band = 128;
  for (int y0 = 0; y0 < h; y0 += band) {
    final bh = math.min(band, h - y0);
    out.addAll([0x1D, 0x76, 0x30, 0x00, bpr & 0xFF, (bpr >> 8) & 0xFF, bh & 0xFF, (bh >> 8) & 0xFF]);
    for (int y = y0; y < y0 + bh; y++) {
      final rowStart = y * w;
      for (int bx = 0; bx < bpr; bx++) {
        int byte = 0;
        for (int bit = 0; bit < 8; bit++) {
          final x = bx * 8 + bit;
          if (x >= w) break;
          final i = (rowStart + x) * 4;
          final lum = (px[i] * 299 + px[i + 1] * 587 + px[i + 2] * 114) ~/ 1000;
          if (px[i + 3] > 100 && lum < 150) byte |= (0x80 >> bit);
        }
        out.add(byte);
      }
    }
  }
  out.addAll([0x0A, 0x0A, 0x0A, 0x0A]);
  if (cut) out.addAll([0x1D, 0x56, 0x42, 0x00]);
  return out;
}

/// Construit le ticket d'un document (bon / facture / achat)
List<TItem> buildDocTicket(PrintData d, int widthPx) {
  final k = widthPx / dots58; // 80mm = textes un peu plus grands
  double s(double v) => v * (k > 1 ? 1.25 : 1.0);
  final items = <TItem>[];

  // En-tête société
  items.add(TText(Company.name, size: s(30), bold: true, align: TextAlign.center));
  if (Company.nameAr.isNotEmpty) {
    items.add(TText(Company.nameAr, size: s(26), bold: true, align: TextAlign.center));
  }
  if (Company.address.isNotEmpty) {
    items.add(TText(Company.address, size: s(18), align: TextAlign.center));
  }
  if (Company.phone.isNotEmpty) {
    items.add(TText('Tél: ${Company.phone}', size: s(19), align: TextAlign.center));
  }
  if (d.isFacture && Company.ice.isNotEmpty) {
    items.add(TText('ICE: ${Company.ice}', size: s(17), align: TextAlign.center));
  }
  items.add(TDivider(solid: true));

  // Titre
  items.add(TText(d.titleFr, size: s(26), bold: true, align: TextAlign.center));
  items.add(TText(d.titleAr, size: s(24), bold: true, align: TextAlign.center));
  items.add(TPair('N° ${d.number}', showDate(toS(d.doc['date'])), size: s(20), bold: true));
  if (toS(d.doc['created']).length >= 16) {
    items.add(TText('Heure: ${toS(d.doc['created']).substring(11, 16)}', size: s(17)));
  }
  items.add(TRow('${d.partnerLabelFr}:', d.partnerLabelAr, d.partnerName, size: s(20), bold: true));
  if (d.partner != null) {
    final ph = toS(d.partner!['phone']);
    if (ph.isNotEmpty) items.add(TText('Tél: $ph', size: s(18)));
    final city = toS(d.partner!['city']);
    if (city.isNotEmpty) items.add(TText(city, size: s(18)));
    final ice = toS(d.partner!['ice']);
    if (d.isFacture && ice.isNotEmpty) items.add(TText('ICE: $ice', size: s(17)));
  }
  final loc = toS(d.doc['location_name']);
  if (loc.isNotEmpty) items.add(TText(loc, size: s(17)));
  items.add(TDivider());

  // Lignes
  for (final l in d.lines) {
    final name = toS(l['name']);
    final nameAr = toS(l['name_ar']);
    items.add(TText(name, size: s(20), bold: true));
    if (nameAr.isNotEmpty && nameAr != name) {
      items.add(TText(nameAr, size: s(19), align: TextAlign.right));
    }
    final unit = toS(l['unit']);
    items.add(TPair(
      '${qtyFmt(toD(l['qty']))}${unit.isEmpty ? '' : ' $unit'} x ${money(toD(l['price']), dh: false)}',
      money(toD(l['total']), dh: false),
      size: s(20),
    ));
  }
  items.add(TDivider());

  // Totaux
  final nbArticles = d.lines.fold<double>(0, (a, l) => a + toD(l['qty']));
  items.add(TRow('Articles', 'عدد السلع', qtyFmt(nbArticles), size: s(18)));
  if (d.discount != 0) {
    items.add(TRow('Sous-total', 'المجموع', money(d.subtotal), size: s(20)));
    items.add(TRow('Remise', 'التخفيض', '-${money(d.discount)}', size: s(20)));
  }
  if (d.isFacture) {
    items.add(TRow('Total HT', 'بدون ضريبة', money(toD(d.doc['total_ht'])), size: s(19)));
    d.tvaBreakdown().forEach((rate, v) {
      items.add(TRow('TVA ${qtyFmt(rate)}%', 'الضريبة', money(v[1]), size: s(19)));
    });
  }
  items.add(TSpace(4));
  items.add(TRow('TOTAL', 'المجموع', money(d.total), size: s(28), bold: true));
  items.add(TSpace(4));
  items.add(TRow('Payé', 'المدفوع', money(d.paid), size: s(20)));
  if (d.payments.isNotEmpty) {
    for (final y in d.payments) {
      final m = toS(y['method']);
      if (m == 'cheque' || m == 'effet') {
        items.add(TText(
            '${methodLabelFr(m)} N° ${toS(y['cheque_no'])} ${toS(y['bank'])} - éch. ${showDate(toS(y['due_date']))}',
            size: s(16)));
      }
    }
  }
  items.add(TRow('Reste', 'الباقي', money(d.rest), size: s(22), bold: true));
  if (d.isSale && d.partner != null) {
    items.add(TDivider());
    items.add(TRow('Solde client', 'رصيد الزبون', money(d.partnerBalance), size: s(22), bold: true));
  }
  items.add(TDivider(solid: true));
  if (Company.footer.isNotEmpty) {
    items.add(TText(Company.footer, size: s(18), align: TextAlign.center));
  }
  items.add(TText('شكرا على ثقتكم', size: s(18), align: TextAlign.center));
  items.add(TSpace(10));
  return items;
}

/// Ticket de relevé client / fournisseur
List<TItem> buildStatementTicket(Map<String, dynamic> partner, List<Map<String, dynamic>> st, int widthPx) {
  final k = widthPx / dots58;
  double s(double v) => v * (k > 1 ? 1.25 : 1.0);
  final items = <TItem>[
    TText(Company.name, size: s(28), bold: true, align: TextAlign.center),
    if (Company.phone.isNotEmpty) TText('Tél: ${Company.phone}', size: s(18), align: TextAlign.center),
    TDivider(solid: true),
    TText('RELEVÉ DE COMPTE', size: s(24), bold: true, align: TextAlign.center),
    TText('كشف الحساب', size: s(22), bold: true, align: TextAlign.center),
    TText(toS(partner['name']), size: s(22), bold: true, align: TextAlign.center),
    TText('Date: ${showDate(today())}', size: s(18), align: TextAlign.center),
    TDivider(),
  ];
  final last = st.take(15).toList().reversed;
  for (final it in last) {
    final isDoc = it['kind'] == 'doc';
    final label = isDoc
        ? toS(it['label'])
        : '${methodLabelFr(toS(it['method']))}${it['status'] == 'bounced' ? ' (impayé)' : ''}';
    final amount = isDoc ? toD(it['debit']) : -toD(it['amount']);
    items.add(TPair('${showDate(toS(it['date']))} $label', money(amount, dh: false), size: s(17)));
  }
  items.add(TDivider());
  items.add(TRow('SOLDE', 'الرصيد', money(toD(partner['balance'])), size: s(26), bold: true));
  final pend = toD(partner['pending']);
  if (pend > 0) {
    items.add(TRow('Chèques en attente', 'شيكات', money(pend), size: s(18)));
  }
  items.add(TSpace(10));
  return items;
}

/// Ticket de test
List<TItem> buildTestTicket(int widthPx) => [
      TText(Company.name, size: 28, bold: true, align: TextAlign.center),
      TText('Test impression', size: 22, align: TextAlign.center),
      TText('تجربة الطبع - الحمد لله', size: 22, align: TextAlign.center),
      TDivider(),
      TRow('Total', 'المجموع', money(1250.5), size: 22, bold: true),
      TText('${widthPx == dots80 ? '80' : '58'} mm', size: 18, align: TextAlign.center),
      TSpace(10),
    ];

Future<List<int>> ticketBytes(List<TItem> items, int widthPx) async {
  final img = await renderItems(items, widthPx);
  return imageToEscPos(img);
}
