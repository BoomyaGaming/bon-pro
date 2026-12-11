import 'package:flutter/material.dart';

import '../db.dart';
import '../i18n.dart';
import '../printing/print_data.dart';
import '../utils.dart';
import 'common.dart';
import 'doc_view.dart';

/// Choisir les bons d'un client et en faire une seule facture
class InvoiceBonsScreen extends StatefulWidget {
  final Map<String, dynamic> partner;
  const InvoiceBonsScreen({super.key, required this.partner});
  @override
  State<InvoiceBonsScreen> createState() => _InvoiceBonsScreenState();
}

class _InvoiceBonsScreenState extends State<InvoiceBonsScreen> {
  String from = isoDate(DateTime(DateTime.now().year, DateTime.now().month, 1));
  String to = today();
  String date = today();
  bool grouped = true;
  bool saving = false;
  List<Map<String, dynamic>> bons = [];
  final Set<int> selected = {};

  int get pid => toI(widget.partner['id'])!;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await DB.unbilledBons(pid, from: from, to: to);
    if (!mounted) return;
    setState(() {
      bons = r;
      selected
        ..clear()
        ..addAll(r.map((b) => toI(b['id'])!));
    });
  }

  double get total => bons.where((b) => selected.contains(toI(b['id']))).fold<double>(0, (s, b) => s + toD(b['total']));

  Future<void> _create() async {
    if (selected.isEmpty || saving) return;
    setState(() => saving = true);
    final id = await DB.createInvoice(partnerId: pid, docIds: selected.toList(), date: date, grouped: grouped);
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => InvoiceView(id: id)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${tr('Facturer des bons')} - ${toS(widget.partner['name'])}')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  final d = await pickDate(context, from);
                  if (d != null) {
                    from = d;
                    _load();
                  }
                },
                child: Text('${tr('De')}: ${showDate(from)}'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  final d = await pickDate(context, to);
                  if (d != null) {
                    to = d;
                    _load();
                  }
                },
                child: Text('${tr('Vers')}: ${showDate(to)}'),
              ),
            ),
          ]),
        ),
        Row(children: [
          const SizedBox(width: 4),
          Checkbox(
            value: bons.isNotEmpty && selected.length == bons.length,
            onChanged: (v) => setState(() {
              selected.clear();
              if (v == true) selected.addAll(bons.map((b) => toI(b['id'])!));
            }),
          ),
          Text('${tr('Tous')} (${bons.length})'),
          const Spacer(),
          Text('${selected.length} ${tr('Bon')}', style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(width: 12),
        ]),
        const Divider(height: 1),
        Expanded(
          child: bons.isEmpty
              ? EmptyView(text: tr('Aucun bon à facturer'))
              : ListView.separated(
                  itemCount: bons.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (c, i) {
                    final b = bons[i];
                    final id = toI(b['id'])!;
                    return CheckboxListTile(
                      dense: true,
                      value: selected.contains(id),
                      onChanged: (v) => setState(() => v == true ? selected.add(id) : selected.remove(id)),
                      title: Text(toS(b['number'])),
                      subtitle: Text('${showDate(toS(b['date']))}  •  ${qtyFmt(toD(b['n_lines']))} ${tr('Produits')}'),
                      secondary: Text(money(toD(b['total'])), style: const TextStyle(fontWeight: FontWeight.bold)),
                    );
                  },
                ),
        ),
        const Divider(height: 1),
        SwitchListTile(
          dense: true,
          value: grouped,
          onChanged: (v) => setState(() => grouped = v),
          title: Text(tr('Regrouper les produits identiques')),
          subtitle: Text(grouped ? tr('Une ligne par produit') : tr('Détail par bon')),
        ),
        ListTile(
          dense: true,
          leading: const Icon(Icons.calendar_today),
          title: Text('${tr('Date')} ${tr('Facture')}: ${showDate(date)}'),
          onTap: () async {
            final d = await pickDate(context, date);
            if (d != null) setState(() => date = d);
          },
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            icon: const Icon(Icons.description),
            label: Text('${tr('Créer la facture')}  •  ${money(total)}'),
            onPressed: selected.isEmpty || saving ? null : _create,
          ),
        ),
      ),
    );
  }
}

/// Liste des factures groupées
class InvoiceList extends StatefulWidget {
  final int? partnerId;
  const InvoiceList({super.key, this.partnerId});
  @override
  State<InvoiceList> createState() => _InvoiceListState();
}

class _InvoiceListState extends State<InvoiceList> {
  List<Map<String, dynamic>> items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await DB.invoices(partnerId: widget.partnerId);
    if (mounted) setState(() => items = r);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Factures groupées'))),
      body: items.isEmpty
          ? const EmptyView()
          : ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (c, i) {
                final f = items[i];
                return ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.description, size: 20)),
                  title: Text(toS(f['number'])),
                  subtitle: Text(
                      '${showDate(toS(f['date']))}  •  ${toS(f['partner_name'])}  •  ${qtyFmt(toD(f['n_bons']))} ${tr('Bon')}'),
                  trailing: Text(money(toD(f['total'])), style: const TextStyle(fontWeight: FontWeight.bold)),
                  onTap: () async {
                    await go(context, InvoiceView(id: toI(f['id'])!));
                    _load();
                  },
                );
              },
            ),
    );
  }
}

/// Détail d'une facture groupée
class InvoiceView extends StatefulWidget {
  final int id;
  const InvoiceView({super.key, required this.id});
  @override
  State<InvoiceView> createState() => _InvoiceViewState();
}

class _InvoiceViewState extends State<InvoiceView> {
  Map<String, dynamic>? f;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await DB.invoiceFull(widget.id);
    if (mounted) setState(() => f = r);
  }

  @override
  Widget build(BuildContext context) {
    final full = f;
    if (full == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    }
    final inv = full['invoice'] as Map<String, dynamic>;
    final bons = (full['bons'] as List).cast<Map<String, dynamic>>();
    final partner = full['partner'] as Map<String, dynamic>?;
    final total = toD(inv['total']);
    final paid = toD(full['paid']);
    return Scaffold(
      appBar: AppBar(
        title: Text(toS(inv['number'])),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'del') {
                final ok = await confirmDialog(context, tr('Annuler la facture ?'),
                    tr('Les bons redeviennent non facturés. Le stock et le crédit ne changent pas.'),
                    ok: tr('Supprimer'), cancel: tr('Annuler'));
                if (ok) {
                  await DB.deleteInvoice(widget.id);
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
              Row(children: [
                Chip(label: Text(tr('Facture groupée'))),
                const Spacer(),
                Text(showDate(toS(inv['date']))),
              ]),
              Text(toS(partner?['name']), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Row(children: [
                Text('HT: ${money(toD(inv['total_ht']))}'),
                const Spacer(),
                Text('TVA: ${money(toD(inv['total_tva']))}'),
              ]),
              const SizedBox(height: 4),
              Row(children: [
                Text(tr('Total TTC'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const Spacer(),
                Text(money(total), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
              ]),
              Row(children: [
                Text(tr('Payé')),
                const Spacer(),
                Text(money(paid)),
              ]),
              Row(children: [
                Text(tr('Reste à payer')),
                const Spacer(),
                BalanceText(total - paid),
              ]),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
          child: Text('${bons.length} ${tr('Bon')}', style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
        Card(
          child: Column(children: [
            for (final b in bons)
              ListTile(
                dense: true,
                leading: const Icon(Icons.receipt_long),
                title: Text(toS(b['number'])),
                subtitle: Text(showDate(toS(b['date']))),
                trailing: Text(money(toD(b['total']))),
                onTap: () => go(context, DocView(id: toI(b['id'])!)),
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
            onPressed: () => showPrintSheetFor(context, () => loadInvoicePrintData(widget.id)),
          ),
        ),
      ),
    );
  }
}
