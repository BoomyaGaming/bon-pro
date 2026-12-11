import 'package:flutter/material.dart';

import '../db.dart';
import '../i18n.dart';
import '../printing/bt.dart';
import '../printing/pdf_doc.dart';
import '../printing/print_data.dart';
import '../printing/ticket.dart';
import '../utils.dart';
import 'common.dart';

/// Historique des bons de chargement / retour
class TransferList extends StatefulWidget {
  const TransferList({super.key});
  @override
  State<TransferList> createState() => _TransferListState();
}

class _TransferListState extends State<TransferList> {
  List<Map<String, dynamic>> items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await DB.transfers();
    if (mounted) setState(() => items = r);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Bons de chargement'))),
      body: items.isEmpty
          ? const EmptyView()
          : ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (c, i) {
                final t = items[i];
                final n = toS(t['number']);
                final load = n.startsWith('BC');
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: load ? Colors.orange.shade100 : Colors.teal.shade100,
                    child: Icon(load ? Icons.upload : Icons.download, size: 20),
                  ),
                  title: Text(n),
                  subtitle: Text('${showDate(toS(t['date']))}  •  ${toS(t['from_name'])} → ${toS(t['to_name'])}'),
                  trailing: Text('${qtyFmt(toD(t['qty']))} u.', style: const TextStyle(fontWeight: FontWeight.bold)),
                  onTap: () async {
                    await go(context, TransferView(id: toI(t['id'])!));
                    _load();
                  },
                );
              },
            ),
    );
  }
}

/// Un bon de chargement / retour, avec impression
class TransferView extends StatefulWidget {
  final int id;
  final bool autoPrint;
  const TransferView({super.key, required this.id, this.autoPrint = false});
  @override
  State<TransferView> createState() => _TransferViewState();
}

class _TransferViewState extends State<TransferView> {
  Map<String, dynamic>? f;

  @override
  void initState() {
    super.initState();
    _load().then((_) {
      if (widget.autoPrint && mounted) _printMenu();
    });
  }

  Future<void> _load() async {
    final r = await DB.transferFull(widget.id);
    if (mounted) setState(() => f = r);
  }

  Map<String, dynamic> get t => Map<String, dynamic>.from(f!['transfer'] as Map);
  List<Map<String, dynamic>> get lines =>
      (f!['lines'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _ticket(int mm) async {
    final w = BtPrinter.widthFor(mm);
    final big = w > dots58 ? 1.25 : 1.0;
    final titles = transferTitles(toS(t['number']));
    double qt = 0;
    final items = <TItem>[
      TText(Company.name, size: 26 * big, bold: true, align: TextAlign.center),
      if (Company.phone.isNotEmpty) TText('Tél: ${Company.phone}', size: 18 * big, align: TextAlign.center),
      TDivider(solid: true),
      TText(titles[0], size: 24 * big, bold: true, align: TextAlign.center),
      TText(titles[1], size: 22 * big, bold: true, align: TextAlign.center),
      TPair('N° ${toS(t['number'])}', showDate(toS(t['date'])), size: 19 * big, bold: true),
      TText('${toS(t['from_name'])}  →  ${toS(t['to_name'])}', size: 19 * big),
      TDivider(),
    ];
    for (final l in lines) {
      qt += toD(l['qty']);
      items.add(TPair(toS(l['name']), '${qtyFmt(toD(l['qty']))} ${toS(l['unit'])}', size: 19 * big));
    }
    items.addAll([
      TDivider(),
      TRow('Total', 'المجموع', '${qtyFmt(qt)} u.', size: 22 * big, bold: true),
      if (toS(t['note']).isNotEmpty) TText(toS(t['note']), size: 17 * big),
      TSpace(30),
      TPair('Magasinier', 'Chauffeur', size: 17 * big),
      TSpace(40),
    ]);
    final err = await BtPrinter.printBytes(await ticketBytes(items, w));
    if (mounted) snack(context, err ?? tr('Impression envoyée'), error: err != null);
  }

  Future<void> _pdf(String format, bool share) async {
    try {
      await outputTransferPdf(t, lines, format, share: share);
    } catch (e) {
      if (mounted) snack(context, 'Erreur: $e', error: true);
    }
  }

  Future<void> _printMenu() async {
    final def = DB.get('ticket_width', '58');
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Wrap(children: [
          for (final mm in [58, 80])
            ListTile(
              leading: const Icon(Icons.receipt_long),
              title: Text('${tr(mm == 58 ? 'Ticket 58mm' : 'Ticket 80mm')}${def == '$mm' ? '  ✓' : ''}'),
              onTap: () {
                Navigator.pop(c);
                _ticket(mm);
              },
            ),
          ListTile(
            leading: const Icon(Icons.description),
            title: Text(tr('Feuille A4')),
            onTap: () {
              Navigator.pop(c);
              _pdf('A4', false);
            },
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: Text(tr('Feuille A5')),
            onTap: () {
              Navigator.pop(c);
              _pdf('A5', false);
            },
          ),
          ListTile(
            leading: const Icon(Icons.share, color: Colors.green),
            title: Text(tr('Partager PDF')),
            onTap: () {
              Navigator.pop(c);
              _pdf('A4', true);
            },
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (f == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    }
    final tr0 = t;
    final ls = lines;
    final qt = ls.fold<double>(0, (s, l) => s + toD(l['qty']));
    return Scaffold(
      appBar: AppBar(
        title: Text(toS(tr0['number'])),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'del') {
                final ok = await confirmDialog(context, tr('Supprimer'),
                    tr('Le stock sera remis à sa place.'),
                    ok: tr('Supprimer'), cancel: tr('Annuler'));
                if (ok) {
                  await DB.deleteTransfer(widget.id);
                  if (context.mounted) Navigator.pop(context);
                }
              }
            },
            itemBuilder: (_) => [PopupMenuItem(value: 'del', child: Text(tr('Supprimer')))],
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 100), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(transferTitles(toS(tr0['number']))[0],
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(showDate(toS(tr0['date']))),
              const SizedBox(height: 6),
              Text('${toS(tr0['from_name'])}  →  ${toS(tr0['to_name'])}', style: const TextStyle(fontSize: 16)),
              if (toS(tr0['note']).isNotEmpty) Text(toS(tr0['note'])),
            ]),
          ),
        ),
        Card(
          child: Column(children: [
            for (final l in ls)
              ListTile(
                dense: true,
                title: Text(toS(l['name'])),
                trailing: Text('${qtyFmt(toD(l['qty']))} ${toS(l['unit'])}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              ),
            ListTile(
              title: Text(tr('Total'), style: const TextStyle(fontWeight: FontWeight.bold)),
              trailing: Text('${qtyFmt(qt)} u.', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
          ]),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            icon: const Icon(Icons.print),
            label: Text(tr('Imprimer')),
            onPressed: _printMenu,
          ),
        ),
      ),
    );
  }
}

/// Rapport camion : début, chargé, vendu, retour, fin
class TruckReport extends StatefulWidget {
  const TruckReport({super.key});
  @override
  State<TruckReport> createState() => _TruckReportState();
}

class _TruckReportState extends State<TruckReport> {
  List<Map<String, dynamic>> locs = [];
  int? locId;
  String date = today();
  Map<String, dynamic>? r;

  @override
  void initState() {
    super.initState();
    DB.locations().then((l) {
      if (!mounted) return;
      final veh = l.where((x) => x['type'] == 'vehicle').toList();
      setState(() {
        locs = l;
        locId = toI((veh.isNotEmpty ? veh.first : (l.isNotEmpty ? l.first : null))?['id']);
      });
      _load();
    });
  }

  Future<void> _load() async {
    if (locId == null) return;
    final x = await DB.truckReport(locId!, date);
    if (mounted) setState(() => r = x);
  }

  String get locName {
    final l = locs.where((e) => toI(e['id']) == locId).toList();
    return l.isEmpty ? '' : toS(l.first['name']);
  }

  List<Map<String, dynamic>> get rows => ((r?['rows'] as List?) ?? const []).cast<Map<String, dynamic>>();

  Future<void> _print() async {
    final mm = int.tryParse(DB.get('ticket_width', '58')) ?? 58;
    final w = BtPrinter.widthFor(mm);
    final big = w > dots58 ? 1.25 : 1.0;
    final items = <TItem>[
      TText(Company.name, size: 26 * big, bold: true, align: TextAlign.center),
      TText('RAPPORT CAMION', size: 24 * big, bold: true, align: TextAlign.center),
      TText('تقرير الشاحنة', size: 22 * big, bold: true, align: TextAlign.center),
      TText('$locName - ${showDate(date)}', size: 19 * big, align: TextAlign.center),
      TDivider(solid: true),
      TText('Début / Chargé / Vendu / Retour = Fin', size: 16 * big),
      TDivider(),
    ];
    for (final x in rows) {
      items.add(TText(toS(x['name']), size: 18 * big, bold: true));
      items.add(TText(
          '${qtyFmt(toD(x['debut']))} +${qtyFmt(toD(x['loaded']))} -${qtyFmt(toD(x['sold']))} -${qtyFmt(toD(x['returned']))}'
          '${toD(x['other']) != 0 ? ' (${toD(x['other']) > 0 ? '+' : ''}${qtyFmt(toD(x['other']))})' : ''} = ${qtyFmt(toD(x['fin']))}',
          size: 18 * big));
    }
    items.add(TDivider());
    items.add(TRow('Ventes (${r?['n_sales'] ?? 0})', 'المبيعات', money(toD(r?['sales'])), size: 20 * big, bold: true));
    for (final y in ((r?['payments'] as List?) ?? const []).cast<Map<String, dynamic>>()) {
      items.add(TPair(methodLabelFr(toS(y['method'])), money(toD(y['total'])), size: 18 * big));
    }
    items.add(TSpace(10));
    final err = await BtPrinter.printBytes(await ticketBytes(items, w));
    if (mounted) snack(context, err ?? tr('Impression envoyée'), error: err != null);
  }

  @override
  Widget build(BuildContext context) {
    final pays = ((r?['payments'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final enc = pays.fold<double>(0, (s, y) => s + toD(y['total']));
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Rapport camion')),
        actions: [IconButton(icon: const Icon(Icons.print), onPressed: _print)],
      ),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Row(children: [
          Expanded(
            flex: 3,
            child: LocationDropdown(
              label: tr('Camion'),
              value: locId,
              locations: locs,
              onChanged: (v) {
                locId = v;
                _load();
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: OutlinedButton(
              onPressed: () async {
                final d = await pickDate(context, date);
                if (d != null) {
                  date = d;
                  _load();
                }
              },
              child: Text(showDate(date)),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: StatCard(
                title: '${tr('Ventes')} (${r?['n_sales'] ?? 0})',
                value: money(toD(r?['sales'])),
                icon: Icons.trending_up,
                color: Colors.blue.shade800),
          ),
          Expanded(
            child: StatCard(title: tr('Encaissé'), value: money(enc), icon: Icons.payments, color: Colors.green.shade700),
          ),
        ]),
        const SizedBox(height: 8),
        if (rows.isEmpty) const EmptyView(),
        if (rows.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 14,
              headingRowHeight: 36,
              dataRowMinHeight: 32,
              dataRowMaxHeight: 44,
              columns: [
                DataColumn(label: Text(tr('Produit'))),
                DataColumn(label: Text(tr('Début')), numeric: true),
                DataColumn(label: Text(tr('Chargé')), numeric: true),
                DataColumn(label: Text(tr('Vendu')), numeric: true),
                DataColumn(label: Text(tr('Retour')), numeric: true),
                DataColumn(label: Text(tr('Fin')), numeric: true),
              ],
              rows: [
                for (final x in rows)
                  DataRow(cells: [
                    DataCell(ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 140),
                        child: Text(toS(x['name']), overflow: TextOverflow.ellipsis))),
                    DataCell(Text(qtyFmt(toD(x['debut'])))),
                    DataCell(Text(qtyFmt(toD(x['loaded'])), style: const TextStyle(color: Colors.blue))),
                    DataCell(Text(qtyFmt(toD(x['sold'])), style: const TextStyle(color: Colors.green))),
                    DataCell(Text(qtyFmt(toD(x['returned'])), style: const TextStyle(color: Colors.orange))),
                    DataCell(Text(qtyFmt(toD(x['fin'])), style: const TextStyle(fontWeight: FontWeight.bold))),
                  ]),
              ],
            ),
          ),
        if (pays.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(tr('Mode de paiement'), style: const TextStyle(fontWeight: FontWeight.bold)),
          for (final y in pays)
            ListTile(
              dense: true,
              title: Text(methodLabel(toS(y['method']))),
              trailing: Text(money(toD(y['total']))),
            ),
        ],
      ]),
    );
  }
}
