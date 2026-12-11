import 'package:flutter/material.dart';

import '../db.dart';
import '../i18n.dart';
import '../utils.dart';
import 'common.dart';
import 'transfers.dart';

class StockScreen extends StatefulWidget {
  const StockScreen({super.key});
  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  List<Map<String, dynamic>> locs = [];
  final Map<int, List<double>> summary = {}; // id -> [nb produits, qté, valeur achat]

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await DB.locations();
    summary.clear();
    for (final x in l) {
      final st = await DB.stockAt(toI(x['id'])!);
      double q = 0, v = 0;
      for (final s in st) {
        q += toD(s['qty']);
        v += toD(s['qty']) * toD(s['buy_price']);
      }
      summary[toI(x['id'])!] = [st.length.toDouble(), q, v];
    }
    if (mounted) setState(() => locs = l);
  }

  Future<void> _editLocation([Map<String, dynamic>? loc]) async {
    final name = TextEditingController(text: toS(loc?['name']));
    String type = toS(loc?['type']).isEmpty ? 'vehicle' : toS(loc?['type']);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: Text(loc == null ? tr('Nouvel emplacement') : tr('Modifier')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, autofocus: true, decoration: InputDecoration(labelText: tr('Nom'))),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'depot', label: Text(tr('Dépôt')), icon: const Icon(Icons.warehouse)),
                ButtonSegment(value: 'vehicle', label: Text(tr('Camion')), icon: const Icon(Icons.local_shipping)),
              ],
              selected: {type},
              onSelectionChanged: (s) => setS(() => type = s.first),
            ),
          ]),
          actions: [
            if (loc != null)
              TextButton(
                onPressed: () async {
                  await DB.saveLocation({'id': loc['id'], 'active': 0});
                  if (c.mounted) Navigator.pop(c, true);
                },
                child: Text(tr('Supprimer'), style: const TextStyle(color: Colors.red)),
              ),
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Annuler'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Enregistrer'))),
          ],
        ),
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      await DB.saveLocation({'id': loc?['id'], 'name': name.text.trim(), 'type': type});
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Stock')),
        actions: [
          IconButton(
            icon: const Icon(Icons.local_shipping_outlined),
            tooltip: tr('Rapport camion'),
            onPressed: () => go(context, const TruckReport()),
          ),
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: tr('Bons de chargement'),
            onPressed: () async {
              await go(context, const TransferList());
              _load();
            },
          ),
          IconButton(icon: const Icon(Icons.add_business), tooltip: tr('Nouvel emplacement'), onPressed: () => _editLocation()),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.swap_horiz),
        label: Text(tr('Charger camion')),
        onPressed: () async {
          await go(context, const TransferForm());
          _load();
        },
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(10, 10, 10, 90), children: [
        for (final l in locs) _locCard(l),
      ]),
    );
  }

  Widget _locCard(Map<String, dynamic> l) {
    final s = summary[toI(l['id'])] ?? [0, 0, 0];
    final veh = l['type'] == 'vehicle';
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: veh ? Colors.orange.shade100 : Colors.indigo.shade100,
          child: Icon(veh ? Icons.local_shipping : Icons.warehouse),
        ),
        title: Text(toS(l['name']), style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text('${qtyFmt(s[0])} ${tr('Produits')}  •  ${qtyFmt(s[1])} u.\n${tr('Prix d\'achat')}: ${money(s[2])}'),
        isThreeLine: true,
        trailing: IconButton(icon: const Icon(Icons.edit), onPressed: () => _editLocation(l)),
        onTap: () async {
          await go(context, LocationDetail(location: l));
          _load();
        },
      ),
    );
  }
}

class LocationDetail extends StatefulWidget {
  final Map<String, dynamic> location;
  const LocationDetail({super.key, required this.location});
  @override
  State<LocationDetail> createState() => _LocationDetailState();
}

class _LocationDetailState extends State<LocationDetail> with SingleTickerProviderStateMixin {
  late final TabController tabs = TabController(length: 2, vsync: this);
  List<Map<String, dynamic>> stock = [];
  List<Map<String, dynamic>> mv = [];
  String q = '';

  int get locId => toI(widget.location['id'])!;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final a = await DB.stockAt(locId);
    final b = await DB.moves(locationId: locId);
    if (mounted) {
      setState(() {
        stock = a;
        mv = b;
      });
    }
  }

  Future<void> _adjust([Map<String, dynamic>? item]) async {
    var p = item;
    if (p == null) {
      final r = await pickProduct(context, locationId: locId);
      if (r == null || !mounted) return;
      p = {'id': r['id'], 'name': r['name'], 'unit': r['unit'], 'qty': r['stock_here']};
    }
    final prod = p;
    final qc = TextEditingController(text: qtyFmt(toD(prod['qty'])).replaceAll(',', '.'));
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(toS(prod['name'])),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${tr('Stock actuel')}: ${qtyFmt(toD(prod['qty']))} ${toS(prod['unit'])}'),
          const SizedBox(height: 12),
          TextField(
            controller: qc,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
            decoration: InputDecoration(labelText: tr('Nouvelle quantité')),
          ),
          const SizedBox(height: 8),
          TextField(controller: note, decoration: InputDecoration(labelText: tr('Notes'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Annuler'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Enregistrer'))),
        ],
      ),
    );
    if (ok == true) {
      await DB.adjust(locId, toI(prod['id'])!, parseNum(qc.text), note.text.trim());
      _load();
    }
  }

  String _kindLabel(String k) {
    switch (k) {
      case 'sale':
        return tr('Ventes');
      case 'purchase':
        return tr('Achats');
      case 'transfer':
        return tr('Transfert');
      default:
        return tr('Ajuster stock');
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = q.isEmpty
        ? stock
        : stock
            .where((s) =>
                toS(s['name']).toLowerCase().contains(q.toLowerCase()) ||
                toS(s['name_ar']).contains(q))
            .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(toS(widget.location['name'])),
        bottom: TabBar(controller: tabs, tabs: [Tab(text: tr('Stock')), Tab(text: tr('Mouvements'))]),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: tr('Ajuster stock'),
        child: const Icon(Icons.tune),
        onPressed: () => _adjust(),
      ),
      body: TabBarView(controller: tabs, children: [
        Column(children: [
          SearchBox(onChanged: (v) => setState(() => q = v)),
          Expanded(
            child: list.isEmpty
                ? const EmptyView()
                : ListView.separated(
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (c, i) {
                      final s = list[i];
                      final qn = toD(s['qty']);
                      return ListTile(
                        title: Text(toS(s['name'])),
                        subtitle: toS(s['name_ar']).isEmpty ? null : Text(toS(s['name_ar'])),
                        trailing: Text('${qtyFmt(qn)} ${toS(s['unit'])}',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: qn < 0 ? Colors.red : null)),
                        onTap: () => _adjust(s),
                      );
                    },
                  ),
          ),
        ]),
        mv.isEmpty
            ? const EmptyView()
            : ListView.separated(
                itemCount: mv.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (c, i) {
                  final m = mv[i];
                  final incoming = toI(m['to_loc']) == locId;
                  final other = incoming ? toS(m['from_name']) : toS(m['to_name']);
                  return ListTile(
                    dense: true,
                    leading: Icon(incoming ? Icons.arrow_downward : Icons.arrow_upward,
                        color: incoming ? Colors.green : Colors.red),
                    title: Text(toS(m['product_name'])),
                    subtitle: Text([
                      showDate(toS(m['date'])),
                      _kindLabel(toS(m['kind'])),
                      if (other.isNotEmpty) (incoming ? '${tr('De')} $other' : '${tr('Vers')} $other'),
                      if (toS(m['doc_number']).isNotEmpty) toS(m['doc_number']),
                      if (toS(m['note']).isNotEmpty) toS(m['note']),
                    ].join('  •  ')),
                    trailing: Text('${incoming ? '+' : '-'}${qtyFmt(toD(m['qty']))} ${toS(m['unit'])}',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, color: incoming ? Colors.green : Colors.red)),
                  );
                },
              ),
      ]),
    );
  }
}

/// Transfert entre emplacements (chargement / retour camion)
class TransferForm extends StatefulWidget {
  const TransferForm({super.key});
  @override
  State<TransferForm> createState() => _TransferFormState();
}

class _TransferFormState extends State<TransferForm> {
  List<Map<String, dynamic>> locs = [];
  int? fromLoc;
  int? toLoc;
  String date = today();
  final note = TextEditingController();
  final List<LineDraft> lines = [];
  final Map<int, double> avail = {};

  @override
  void initState() {
    super.initState();
    DB.locations().then((l) {
      if (!mounted) return;
      setState(() {
        locs = l;
        final dep = l.where((x) => x['type'] == 'depot').toList();
        final veh = l.where((x) => x['type'] == 'vehicle').toList();
        fromLoc = toI((dep.isNotEmpty ? dep.first : (l.isNotEmpty ? l.first : null))?['id']);
        toLoc = toI((veh.isNotEmpty ? veh.first : (l.length > 1 ? l[1] : null))?['id']);
      });
    });
  }

  Future<void> _add() async {
    final p = await pickProduct(context, locationId: fromLoc);
    if (p == null || !mounted) return;
    final pid = toI(p['id'])!;
    final here = toD(p['stock_here']);
    final line = LineDraft(
        productId: pid, name: toS(p['name']), unit: toS(p['unit']), qty: here > 0 ? here : 1, price: 0);
    final r = await editLineDialog(context, line, showPrice: false, available: here);
    if (r != null && r.qty > 0) {
      setState(() {
        lines.removeWhere((l) => l.productId == pid);
        lines.add(r);
        avail[pid] = here;
      });
    }
  }

  Future<void> _loadAll() async {
    if (fromLoc == null) return;
    final st = await DB.stockAt(fromLoc!);
    setState(() {
      lines.clear();
      for (final s in st) {
        final q = toD(s['qty']);
        if (q <= 0) continue;
        lines.add(LineDraft(productId: toI(s['id']), name: toS(s['name']), unit: toS(s['unit']), qty: q, price: 0));
        avail[toI(s['id'])!] = q;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget dd(String label, int? v, ValueChanged<int?> on) =>
        LocationDropdown(label: label, value: v, locations: locs, onChanged: on);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Transfert'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 100), children: [
        Row(children: [
          Expanded(child: dd(tr('De'), fromLoc, (v) => setState(() {
                fromLoc = v;
                lines.clear();
              }))),
          IconButton(
            icon: const Icon(Icons.swap_horiz),
            onPressed: () => setState(() {
              final t = fromLoc;
              fromLoc = toLoc;
              toLoc = t;
              lines.clear();
            }),
          ),
          Expanded(child: dd(tr('Vers'), toLoc, (v) => setState(() => toLoc = v))),
        ]),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: const Icon(Icons.calendar_today),
          label: Text(showDate(date)),
          onPressed: () async {
            final d = await pickDate(context, date);
            if (d != null) setState(() => date = d);
          },
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: FilledButton.tonalIcon(
                icon: const Icon(Icons.add), label: Text(tr('Ajouter produit')), onPressed: _add),
          ),
          const SizedBox(width: 8),
          OutlinedButton(onPressed: _loadAll, child: Text(tr('Tous'))),
        ]),
        const SizedBox(height: 6),
        for (final l in lines)
          Card(
            child: ListTile(
              dense: true,
              title: Text(l.name),
              subtitle: Text('${tr('Stock')}: ${qtyFmt(avail[l.productId] ?? 0)}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${qtyFmt(l.qty)} ${l.unit ?? ''}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => setState(() => lines.remove(l))),
              ]),
              onTap: () async {
                await editLineDialog(context, l, showPrice: false, available: avail[l.productId]);
                setState(() => lines.removeWhere((x) => x.qty <= 0));
              },
            ),
          ),
        const SizedBox(height: 10),
        TextField(controller: note, decoration: InputDecoration(labelText: tr('Notes'))),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            icon: const Icon(Icons.save),
            label: Text(tr('Enregistrer')),
            onPressed: () async {
              if (fromLoc == null || toLoc == null || fromLoc == toLoc || lines.isEmpty) {
                snack(context, tr('Ajoutez au moins un produit'), error: true);
                return;
              }
              final id = await DB.transfer(
                  fromLoc: fromLoc!, toLoc: toLoc!, lines: lines, date: date, note: note.text.trim());
              if (context.mounted) {
                snack(context, tr('Enregistré'));
                Navigator.pushReplacement(
                    context, MaterialPageRoute(builder: (_) => TransferView(id: id, autoPrint: true)));
              }
            },
          ),
        ),
      ),
    );
  }
}
