import 'package:flutter/material.dart';

import '../db.dart';
import '../i18n.dart';
import '../printing/bt.dart';
import '../printing/pdf_doc.dart';
import '../printing/print_data.dart';
import '../printing/ticket.dart';
import '../utils.dart';
import 'common.dart';

/// État de stock : quantités, valeur, alertes stock minimum
class StockStateScreen extends StatefulWidget {
  const StockStateScreen({super.key});
  @override
  State<StockStateScreen> createState() => _StockStateScreenState();
}

class _StockStateScreenState extends State<StockStateScreen> {
  List<Map<String, dynamic>> locs = [];
  int? locId; // null = tous
  bool onlyLow = false;
  bool hideZero = false;
  String q = '';
  List<Map<String, dynamic>> rows = [];

  @override
  void initState() {
    super.initState();
    DB.locations().then((l) {
      if (mounted) setState(() => locs = l);
    });
    _load();
  }

  Future<void> _load() async {
    final r = await DB.stockState(locationId: locId);
    if (mounted) setState(() => rows = r);
  }

  bool _isLow(Map<String, dynamic> x) =>
      toD(x['min_stock']) > 0 && toD(x['qty_total']) <= toD(x['min_stock']);

  List<Map<String, dynamic>> get filtered => rows.where((x) {
        if (onlyLow && !_isLow(x)) return false;
        if (hideZero && toD(x['qty']) == 0) return false;
        if (q.isNotEmpty) {
          final s = q.toLowerCase();
          if (!toS(x['name']).toLowerCase().contains(s) &&
              !toS(x['name_ar']).contains(q) &&
              !toS(x['code']).toLowerCase().contains(s)) {
            return false;
          }
        }
        return true;
      }).toList();

  String get locName {
    if (locId == null) return tr('Tous');
    final l = locs.where((e) => toI(e['id']) == locId).toList();
    return l.isEmpty ? '' : toS(l.first['name']);
  }

  Future<void> _print() async {
    final list = filtered;
    final mm = int.tryParse(DB.get('ticket_width', '58')) ?? 58;
    final w = BtPrinter.widthFor(mm);
    final big = w > dots58 ? 1.25 : 1.0;
    double vb = 0;
    final items = <TItem>[
      TText(Company.name, size: 26 * big, bold: true, align: TextAlign.center),
      TText('ÉTAT DE STOCK', size: 24 * big, bold: true, align: TextAlign.center),
      TText('حالة المخزون', size: 22 * big, bold: true, align: TextAlign.center),
      TText('$locName - ${showDate(today())}', size: 19 * big, align: TextAlign.center),
      TDivider(solid: true),
    ];
    for (final x in list) {
      final qn = toD(x['qty']);
      vb += qn * toD(x['buy_price']);
      items.add(TPair('${_isLow(x) ? '! ' : ''}${toS(x['name'])}', '${qtyFmt(qn)} ${toS(x['unit'])}',
          size: 19 * big, bold: _isLow(x)));
    }
    items.add(TDivider());
    items.add(TRow('Produits', 'السلع', '${list.length}', size: 19 * big));
    items.add(TRow('Valeur achat', 'القيمة', money(vb), size: 21 * big, bold: true));
    items.add(TSpace(10));
    final err = await BtPrinter.printBytes(await ticketBytes(items, w));
    if (mounted) snack(context, err ?? tr('Impression envoyée'), error: err != null);
  }

  Future<void> _pdf({required bool share}) async {
    try {
      await PdfOut.stockState(filtered, locName, share: share);
    } catch (e) {
      if (mounted) snack(context, 'Erreur: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = filtered;
    double qt = 0, vb = 0, vs = 0;
    for (final x in list) {
      final qn = toD(x['qty']);
      qt += qn;
      vb += qn * toD(x['buy_price']);
      vs += qn * toD(x['sell_price']);
    }
    final lowCount = rows.where(_isLow).length;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('État de stock')),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.print),
            onSelected: (v) {
              if (v == 'ticket') _print();
              if (v == 'a4') _pdf(share: false);
              if (v == 'share') _pdf(share: true);
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'ticket', child: Text(tr('Imprimante Bluetooth'))),
              PopupMenuItem(value: 'a4', child: Text(tr('Feuille A4'))),
              PopupMenuItem(value: 'share', child: Text(tr('Partager PDF'))),
            ],
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: InputDecorator(
            decoration: InputDecoration(labelText: tr('Emplacement')),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int?>(
                value: locId,
                isExpanded: true,
                isDense: true,
                items: [
                  DropdownMenuItem<int?>(value: null, child: Text(tr('Tous'))),
                  for (final l in locs)
                    DropdownMenuItem<int?>(value: toI(l['id']), child: Text(toS(l['name']))),
                ],
                onChanged: (v) {
                  locId = v;
                  _load();
                },
              ),
            ),
          ),
        ),
        SearchBox(onChanged: (v) => setState(() => q = v)),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            FilterChip(
              avatar: const Icon(Icons.warning_amber, size: 18, color: Colors.red),
              label: Text('${tr('Stock bas')} ($lowCount)'),
              selected: onlyLow,
              onSelected: (v) => setState(() => onlyLow = v),
            ),
            const SizedBox(width: 6),
            FilterChip(
              label: Text(tr('Masquer stock 0')),
              selected: hideZero,
              onSelected: (v) => setState(() => hideZero = v),
            ),
          ]),
        ),
        Card(
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(children: [
              Row(children: [
                Text('${list.length} ${tr('Produits')}  •  ${qtyFmt(qt)} u.'),
              ]),
              const SizedBox(height: 4),
              Row(children: [
                Expanded(child: Text('${tr('Valeur achat')}: ${money(vb)}',
                    style: const TextStyle(fontWeight: FontWeight.bold))),
                Expanded(child: Text('${tr('Valeur vente')}: ${money(vs)}',
                    textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.bold))),
              ]),
            ]),
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? const EmptyView()
              : ListView.separated(
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (c, i) {
                    final x = list[i];
                    final qn = toD(x['qty']);
                    final low = _isLow(x);
                    return ListTile(
                      dense: true,
                      leading: low
                          ? const Icon(Icons.warning_amber, color: Colors.red)
                          : const Icon(Icons.inventory_2_outlined),
                      title: Text(toS(x['name'])),
                      subtitle: Text([
                        '${tr('Valeur achat')}: ${money(qn * toD(x['buy_price']))}',
                        if (toD(x['min_stock']) > 0) 'min: ${qtyFmt(toD(x['min_stock']))}',
                      ].join('  •  ')),
                      trailing: Text('${qtyFmt(qn)} ${toS(x['unit'])}',
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: (qn <= 0 || low) ? Colors.red : null)),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
