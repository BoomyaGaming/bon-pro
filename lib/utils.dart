import 'package:flutter/material.dart';

/// Montant au format marocain : 1 250,50
String money(num? v, {bool dh = true}) {
  final x = (v ?? 0).toDouble();
  final neg = x < 0;
  final s = x.abs().toStringAsFixed(2);
  final parts = s.split('.');
  final intPart = parts[0];
  final buf = StringBuffer();
  for (int i = 0; i < intPart.length; i++) {
    if (i > 0 && (intPart.length - i) % 3 == 0) buf.write(' ');
    buf.write(intPart[i]);
  }
  final r = '${neg ? '-' : ''}${buf.toString()},${parts[1]}';
  return dh ? '$r DH' : r;
}

/// Quantité sans décimales inutiles : 2 / 2,5
String qtyFmt(num? v) {
  final x = (v ?? 0).toDouble();
  if (x == x.roundToDouble()) return x.toInt().toString();
  return x.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '').replaceAll('.', ',');
}

double parseNum(String s) {
  final t = s.trim().replaceAll(' ', '').replaceAll(',', '.');
  return double.tryParse(t) ?? 0;
}

String two(int n) => n.toString().padLeft(2, '0');

/// yyyy-MM-dd
String isoDate(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';

String today() => isoDate(DateTime.now());

String nowStamp() {
  final d = DateTime.now();
  return '${isoDate(d)} ${two(d.hour)}:${two(d.minute)}';
}

/// yyyy-MM-dd -> dd/MM/yyyy
String showDate(String? iso) {
  if (iso == null || iso.length < 10) return iso ?? '';
  return '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';
}

DateTime parseIso(String iso) {
  try {
    return DateTime.parse(iso.substring(0, 10));
  } catch (_) {
    return DateTime.now();
  }
}

int daysUntil(String? iso) {
  if (iso == null || iso.isEmpty) return 9999;
  final d = parseIso(iso);
  final n = DateTime.now();
  final t = DateTime(n.year, n.month, n.day);
  return d.difference(t).inDays;
}

final _arabic = RegExp(r'[؀-ۿݐ-ݿﭐ-﷿ﹰ-﻿]');
bool hasArabic(String s) => _arabic.hasMatch(s);

double toD(dynamic v) => v == null ? 0 : (v as num).toDouble();
int? toI(dynamic v) => v == null ? null : (v as num).toInt();
String toS(dynamic v) => v == null ? '' : v.toString();

void snack(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(msg),
    backgroundColor: error ? Colors.red.shade700 : null,
  ));
}

Future<bool> confirmDialog(BuildContext context, String title, String msg,
    {String ok = 'OK', String cancel = 'Annuler'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(msg),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(cancel)),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(ok)),
      ],
    ),
  );
  return r == true;
}

Future<String?> pickDate(BuildContext context, String? current) async {
  final init = (current == null || current.isEmpty) ? DateTime.now() : parseIso(current);
  final d = await showDatePicker(
    context: context,
    initialDate: init,
    firstDate: DateTime(2015),
    lastDate: DateTime(2100),
  );
  return d == null ? null : isoDate(d);
}

// ---------- Montant en lettres (français) pour les factures ----------
const _u = [
  'zéro', 'un', 'deux', 'trois', 'quatre', 'cinq', 'six', 'sept', 'huit', 'neuf', 'dix',
  'onze', 'douze', 'treize', 'quatorze', 'quinze', 'seize', 'dix-sept', 'dix-huit', 'dix-neuf'
];
const _t = [
  '', '', 'vingt', 'trente', 'quarante', 'cinquante', 'soixante', 'soixante',
  'quatre-vingt', 'quatre-vingt'
];

String _fr(int n) {
  if (n < 20) return _u[n];
  if (n < 100) {
    final d = n ~/ 10, r = n % 10;
    if (d == 7 || d == 9) {
      if (d == 7 && r == 1) return 'soixante et onze';
      return '${_t[d]}-${_u[10 + r]}';
    }
    if (r == 0) return d == 8 ? 'quatre-vingts' : _t[d];
    if (r == 1 && d != 8) return '${_t[d]} et un';
    return '${_t[d]}-${_u[r]}';
  }
  if (n < 1000) {
    final c = n ~/ 100, r = n % 100;
    final s = c == 1 ? 'cent' : '${_u[c]} cent';
    if (r == 0) return c > 1 ? '${s}s' : s;
    return '$s ${_fr(r)}';
  }
  if (n < 1000000) {
    final m = n ~/ 1000, r = n % 1000;
    String s;
    if (m == 1) {
      s = 'mille';
    } else {
      var p = _fr(m);
      if (p.endsWith('vingts') || p.endsWith('cents')) p = p.substring(0, p.length - 1);
      s = '$p mille';
    }
    return r == 0 ? s : '$s ${_fr(r)}';
  }
  if (n < 1000000000) {
    final m = n ~/ 1000000, r = n % 1000000;
    final s = m == 1 ? 'un million' : '${_fr(m)} millions';
    return r == 0 ? s : '$s ${_fr(r)}';
  }
  final m = n ~/ 1000000000, r = n % 1000000000;
  final s = m == 1 ? 'un milliard' : '${_fr(m)} milliards';
  return r == 0 ? s : '$s ${_fr(r)}';
}

String amountInWords(double v) {
  final cents = (v.abs() * 100).round();
  final dh = cents ~/ 100, c = cents % 100;
  var s = '${_fr(dh)} dirham${dh > 1 ? 's' : ''}';
  if (c > 0) s += ' et ${_fr(c)} centime${c > 1 ? 's' : ''}';
  return s[0].toUpperCase() + s.substring(1);
}
