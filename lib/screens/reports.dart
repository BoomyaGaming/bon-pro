import 'package:flutter/material.dart';

import '../db.dart';
import '../i18n.dart';
import '../printing/bt.dart';
import '../printing/print_data.dart';
import '../printing/ticket.dart';
import '../utils.dart';
import 'common.dart';

/// Rapport de la journée : ventes, encaissements, produits vendus
class DayReport extends StatefulWidget {
  const DayReport({super.key});
  @override
  State<DayReport> createState() => _DayReportState();
}

class _DayReportState extends State<DayReport> {
  String date = today();
  Map<String, dynamic>? r;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final x = await DB.dayReport(date);
    if (mounted) setState(() => r = x);
  }

  List<Map<String, dynamic>> _l(String k) => ((r?[k] as List?) ?? const []).cast<Map<String, dynamic>>();

  Future<void> _print() async {
    final mm = int.tryParse(DB.get('ticket_width', '58')) ?? 58;
    final w = BtPrinter.widthFor(mm);
    final big = w > dots58 ? 1.25 : 1.0;
    final items = <TItem>[
      TText(Company.name, size: 26 * big, bold: true, align: TextAlign.center),
      TText('RAPPORT DU JOUR', size: 24 * big, bold: true, align: TextAlign.center),
      TText('تقرير اليوم', size: 22 * big, bold: true, align: TextAlign.center),
      TText(showDate(date), size: 20 * big, align: TextAlign.center),
      TDivider(solid: true),
    ];
    double tot = 0;
    for (final x in _l('byLoc')) {
      tot += toD(x['total']);
      items.add(TPair('${toS(x['name'])} (${qtyFmt(toD(x['n']))})', money(toD(x['total'])), size: 19 * big));
    }
    items.add(TRow('VENTES', 'المبيعات', money(tot), size: 22 * big, bold: true));
    items.add(TDivider());
    double enc = 0;
    for (final x in _l('byMethod')) {
      enc += toD(x['total']);
      items.add(TPair(methodLabelFr(toS(x['method'])), money(toD(x['total'])), size: 19 * big));
    }
    items.add(TRow('ENCAISSÉ', 'المقبوض', money(enc), size: 22 * big, bold: true));
    items.add(TDivider());
    for (final x in _l('products')) {
      items.add(TPair('${toS(x['name'])} x${qtyFmt(toD(x['qty']))}', money(toD(x['total']), dh: false), size: 18 * big));
    }
    items.add(TSpace(10));
    final err = await BtPrinter.printBytes(await ticketBytes(items, w));
    if (mounted) snack(context, err ?? tr('Impression envoyée'), error: err != null);
  }

  @override
  Widget build(BuildContext context) {
    final byLoc = _l('byLoc');
    final byMethod = _l('byMethod');
    final prods = _l('products');
    final tot = byLoc.fold<double>(0, (s, e) => s + toD(e['total']));
    final enc = byMethod.fold<double>(0, (s, e) => s + toD(e['total']));
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Rapport du jour')),
        actions: [IconButton(icon: const Icon(Icons.print), onPressed: _print)],
      ),
      body: r == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(12), children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today),
                label: Text(showDate(date)),
                onPressed: () async {
                  final d = await pickDate(context, date);
                  if (d != null) {
                    date = d;
                    _load();
                  }
                },
              ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: StatCard(
                      title: tr('Ventes'), value: money(tot), icon: Icons.trending_up, color: Colors.blue.shade800),
                ),
                Expanded(
                  child: StatCard(
                      title: tr('Encaissé'), value: money(enc), icon: Icons.payments, color: Colors.green.shade700),
                ),
              ]),
              _section(tr('Emplacements')),
              if (byLoc.isEmpty) const EmptyView(),
              for (final x in byLoc)
                ListTile(
                  dense: true,
                  title: Text(toS(x['name']).isEmpty ? '-' : toS(x['name'])),
                  subtitle: Text('${qtyFmt(toD(x['n']))} bons'),
                  trailing: Text(money(toD(x['total'])), style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              _section(tr('Mode de paiement')),
              for (final x in byMethod)
                ListTile(
                  dense: true,
                  title: Text(methodLabel(toS(x['method']))),
                  trailing: Text(money(toD(x['total'])), style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              _section(tr('Produits')),
              for (final x in prods)
                ListTile(
                  dense: true,
                  title: Text(toS(x['name'])),
                  subtitle: Text('${qtyFmt(toD(x['qty']))} ${toS(x['unit'])}'),
                  trailing: Text(money(toD(x['total']))),
                ),
            ]),
    );
  }

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
        child: Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      );
}
