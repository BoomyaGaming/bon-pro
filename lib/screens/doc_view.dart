import 'package:flutter/material.dart';

import '../db.dart';
import '../i18n.dart';
import '../utils.dart';
import 'common.dart';

class DocView extends StatefulWidget {
  final int id;
  final bool autoPrint;
  const DocView({super.key, required this.id, this.autoPrint = false});
  @override
  State<DocView> createState() => _DocViewState();
}

class _DocViewState extends State<DocView> {
  Map<String, dynamic>? f;

  @override
  void initState() {
    super.initState();
    _load().then((_) {
      if (widget.autoPrint && mounted && f != null) {
        final doc = f!['doc'] as Map<String, dynamic>;
        if (doc['type'] == 'facture') {
          showPrintSheet(context, widget.id);
        } else {
          printTicket(context, widget.id, int.tryParse(DB.get('ticket_width', '58')) ?? 58);
        }
      }
    });
  }

  Future<void> _load() async {
    final r = await DB.docFull(widget.id);
    if (mounted) setState(() => f = r);
  }

  Future<void> _addPayment() async {
    final full = f;
    if (full == null) return;
    final doc = full['doc'] as Map<String, dynamic>;
    final rest = toD(doc['total']) - toD(full['paid']);
    final pay = PaymentDraft(amount: 0);
    final amount = TextEditingController(text: rest > 0 ? rest.toStringAsFixed(2) : '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Nouveau paiement')),
        content: SingleChildScrollView(child: PaymentFields(pay: pay, amountCtrl: amount)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Annuler'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Enregistrer'))),
        ],
      ),
    );
    if (ok != true) return;
    pay.amount = parseNum(amount.text);
    if (pay.amount <= 0) return;
    await DB.addPayment(pay,
        direction: doc['kind'] == 'sale' ? 'in' : 'out',
        partnerId: toI(doc['partner_id']),
        docId: widget.id,
        date: today());
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final full = f;
    if (full == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    }
    final doc = full['doc'] as Map<String, dynamic>;
    final lines = (full['lines'] as List).cast<Map<String, dynamic>>();
    final pays = (full['payments'] as List).cast<Map<String, dynamic>>();
    final partner = full['partner'] as Map<String, dynamic>?;
    final paid = toD(full['paid']);
    final total = toD(doc['total']);
    final isSale = doc['kind'] == 'sale';
    final typeLabel = !isSale ? tr('Achats') : tr(doc['type'] == 'facture' ? 'Facture' : 'Bon');

    return Scaffold(
      appBar: AppBar(
        title: Text(toS(doc['number'])),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'del') {
                final ok = await confirmDialog(context, tr('Supprimer ce document ?'),
                    tr('Le stock et les paiements liés seront annulés.'),
                    ok: tr('Supprimer'), cancel: tr('Annuler'));
                if (ok) {
                  await DB.deleteDocument(widget.id);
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
                Chip(label: Text(typeLabel)),
                const Spacer(),
                Text(showDate(toS(doc['date']))),
              ]),
              const SizedBox(height: 6),
              Text(
                partner == null ? tr(isSale ? 'Client comptoir' : 'Fournisseur') : toS(partner['name']),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              if (toS(doc['invoice_number']).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('✓ ${tr('Facturé')}: ${toS(doc['invoice_number'])}',
                      style: TextStyle(color: Colors.green.shade800, fontWeight: FontWeight.bold)),
                ),
              if (toS(doc['location_name']).isNotEmpty)
                Text('${tr('Emplacement')}: ${toS(doc['location_name'])}'),
              if (toS(doc['ref']).isNotEmpty) Text('${tr('Réf. fournisseur')}: ${toS(doc['ref'])}'),
              if (toS(doc['notes']).isNotEmpty) Text('${tr('Notes')}: ${toS(doc['notes'])}'),
            ]),
          ),
        ),
        Card(
          child: Column(children: [
            for (final l in lines)
              ListTile(
                dense: true,
                title: Text(toS(l['name'])),
                subtitle: Text('${qtyFmt(toD(l['qty']))} ${toS(l['unit'])} x ${money(toD(l['price']))}'),
                trailing: Text(money(toD(l['total'])), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
          ]),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(children: [
              if (toD(doc['discount']) != 0) ...[
                _row(tr('Total'), money(toD(doc['subtotal']))),
                _row(tr('Remise'), '-${money(toD(doc['discount']))}'),
              ],
              if (doc['type'] == 'facture') ...[
                _row('HT', money(toD(doc['total_ht']))),
                _row('TVA', money(toD(doc['total_tva']))),
              ],
              _row(tr('Total TTC'), money(total), big: true),
              _row(tr('Payé'), money(paid)),
              _row(tr('Reste à payer'), money(total - paid), color: total - paid > 0.009 ? Colors.red : Colors.green),
              if (partner != null) _row(tr('Solde actuel'), money(toD(partner['balance']))),
            ]),
          ),
        ),
        if (pays.isNotEmpty)
          Card(
            child: Column(children: [
              for (final y in pays)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.payments),
                  title: Text(
                      '${methodLabel(toS(y['method']))}${toS(y['cheque_no']).isNotEmpty ? ' N° ${toS(y['cheque_no'])}' : ''}'),
                  subtitle: Text([
                    showDate(toS(y['date'])),
                    if (toS(y['due_date']).isNotEmpty) '${tr('Échéance')}: ${showDate(toS(y['due_date']))}',
                    if (y['status'] == 'pending') tr('En attente'),
                    if (y['status'] == 'bounced') tr('Impayé'),
                  ].join('  •  ')),
                  trailing: Text(money(toD(y['amount']))),
                ),
            ]),
          ),
        if (total - paid > 0.009)
          OutlinedButton.icon(
            icon: const Icon(Icons.add_card),
            label: Text(tr('Nouveau paiement')),
            onPressed: _addPayment,
          ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            icon: const Icon(Icons.print),
            label: Text(tr('Imprimer')),
            onPressed: () => showPrintSheet(context, widget.id),
          ),
        ),
      ),
    );
  }

  Widget _row(String a, String b, {bool big = false, Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Text(a, style: TextStyle(fontSize: big ? 17 : 14, fontWeight: big ? FontWeight.bold : null)),
          const Spacer(),
          Text(b,
              style: TextStyle(
                  fontSize: big ? 19 : 14, fontWeight: big ? FontWeight.bold : FontWeight.w600, color: color)),
        ]),
      );
}
