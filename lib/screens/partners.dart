import 'package:flutter/material.dart';

import '../db.dart';
import '../i18n.dart';
import '../printing/bt.dart';
import '../printing/pdf_doc.dart';
import '../utils.dart';
import 'common.dart';
import 'doc_form.dart';
import 'doc_view.dart';
import 'invoices.dart';

class PartnerList extends StatefulWidget {
  final String type; // client | supplier
  const PartnerList({super.key, required this.type});
  @override
  State<PartnerList> createState() => _PartnerListState();
}

class _PartnerListState extends State<PartnerList> {
  String q = '';
  bool onlyDebt = false;
  List<Map<String, dynamic>> items = [];

  bool get isClient => widget.type == 'client';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var r = await DB.partners(widget.type, search: q);
    if (onlyDebt) r = r.where((e) => toD(e['balance']) > 0.009).toList();
    if (mounted) setState(() => items = r);
  }

  @override
  Widget build(BuildContext context) {
    final total = items.fold<double>(0, (s, e) => s + toD(e['balance']));
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(isClient ? 'Clients' : 'Fournisseurs')),
        actions: [
          FilterChip(
            label: Text(tr('Solde')),
            selected: onlyDebt,
            onSelected: (v) {
              onlyDebt = v;
              _load();
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        child: const Icon(Icons.person_add),
        onPressed: () async {
          await go(context, PartnerForm(type: widget.type));
          _load();
        },
      ),
      body: Column(children: [
        SearchBox(onChanged: (v) {
          q = v;
          _load();
        }),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(children: [
            Text('${items.length}  •  ${tr('Total')}: '),
            BalanceText(total),
          ]),
        ),
        Expanded(
          child: items.isEmpty
              ? const EmptyView()
              : ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (c, i) {
                    final p = items[i];
                    final pend = toD(p['pending']);
                    final limit = toD(p['credit_limit']);
                    final over = limit > 0 && toD(p['balance']) > limit;
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: over ? Colors.red.shade100 : null,
                        child: Text(toS(p['name']).isEmpty ? '?' : toS(p['name'])[0].toUpperCase()),
                      ),
                      title: Text(toS(p['name'])),
                      subtitle: Text([
                        toS(p['phone']),
                        toS(p['city']),
                        if (pend > 0) '${tr('Chèques')}: ${money(pend)}',
                      ].where((e) => e.isNotEmpty).join('  •  ')),
                      trailing: BalanceText(toD(p['balance'])),
                      onTap: () async {
                        await go(context, PartnerDetail(id: toI(p['id'])!));
                        _load();
                      },
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

class PartnerForm extends StatefulWidget {
  final String type;
  final Map<String, dynamic>? partner;
  const PartnerForm({super.key, required this.type, this.partner});
  @override
  State<PartnerForm> createState() => _PartnerFormState();
}

class _PartnerFormState extends State<PartnerForm> {
  late final Map<String, dynamic> p = Map<String, dynamic>.from(widget.partner ?? {});
  late final name = TextEditingController(text: toS(p['name']));
  late final phone = TextEditingController(text: toS(p['phone']));
  late final address = TextEditingController(text: toS(p['address']));
  late final city = TextEditingController(text: toS(p['city']));
  late final ice = TextEditingController(text: toS(p['ice']));
  late final limit = TextEditingController(
      text: toD(p['credit_limit']) == 0 ? '' : toD(p['credit_limit']).toStringAsFixed(0));
  late final notes = TextEditingController(text: toS(p['notes']));

  Future<void> _save() async {
    if (name.text.trim().isEmpty) {
      snack(context, tr('Nom obligatoire'), error: true);
      return;
    }
    final id = await DB.savePartner({
      'id': p['id'],
      'type': widget.type,
      'name': name.text.trim(),
      'phone': phone.text.trim(),
      'address': address.text.trim(),
      'city': city.text.trim(),
      'ice': ice.text.trim(),
      'credit_limit': parseNum(limit.text),
      'notes': notes.text.trim(),
    });
    if (mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final isClient = widget.type == 'client';
    return Scaffold(
      appBar: AppBar(
        title: Text(p['id'] != null
            ? tr('Modifier')
            : tr(isClient ? 'Nouveau client' : 'Nouveau fournisseur')),
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: name, decoration: InputDecoration(labelText: '${tr('Nom')} *')),
        const SizedBox(height: 12),
        TextField(
          controller: phone,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(labelText: tr('Téléphone')),
        ),
        const SizedBox(height: 12),
        TextField(controller: address, decoration: InputDecoration(labelText: tr('Adresse'))),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: TextField(controller: city, decoration: InputDecoration(labelText: tr('Ville')))),
          const SizedBox(width: 10),
          Expanded(child: TextField(controller: ice, decoration: InputDecoration(labelText: tr('ICE')))),
        ]),
        if (isClient) ...[
          const SizedBox(height: 12),
          TextField(
            controller: limit,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: tr('Plafond crédit'), suffixText: 'DH'),
          ),
        ],
        const SizedBox(height: 12),
        TextField(controller: notes, maxLines: 2, decoration: InputDecoration(labelText: tr('Notes'))),
        const SizedBox(height: 20),
        FilledButton.icon(icon: const Icon(Icons.save), label: Text(tr('Enregistrer')), onPressed: _save),
      ]),
    );
  }
}

class PartnerDetail extends StatefulWidget {
  final int id;
  const PartnerDetail({super.key, required this.id});
  @override
  State<PartnerDetail> createState() => _PartnerDetailState();
}

class _PartnerDetailState extends State<PartnerDetail> {
  Map<String, dynamic>? p;
  List<Map<String, dynamic>> st = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final a = await DB.partner(widget.id);
    final b = await DB.statement(widget.id);
    if (mounted) {
      setState(() {
        p = a;
        st = b;
      });
    }
  }

  Future<void> _printMenu() async {
    final partner = p;
    if (partner == null) return;
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Wrap(children: [
          for (final mm in [58, 80])
            ListTile(
              leading: const Icon(Icons.receipt_long),
              title: Text('${tr('Relevé')} - ${tr(mm == 58 ? 'Ticket 58mm' : 'Ticket 80mm')}'),
              onTap: () async {
                Navigator.pop(c);
                final err = await BtPrinter.printStatement(partner, st, mm);
                if (mounted) snack(context, err ?? tr('Impression envoyée'), error: err != null);
              },
            ),
          ListTile(
            leading: const Icon(Icons.description),
            title: Text('${tr('Relevé')} - ${tr('Feuille A4')}'),
            onTap: () {
              Navigator.pop(c);
              PdfOut.printStatement(partner, st);
            },
          ),
          ListTile(
            leading: const Icon(Icons.share, color: Colors.green),
            title: Text('${tr('Relevé')} - ${tr('Partager PDF')}'),
            onTap: () {
              Navigator.pop(c);
              PdfOut.shareStatement(partner, st);
            },
          ),
        ]),
      ),
    );
  }

  Future<void> _payMenu(Map<String, dynamic> it) async {
    final status = toS(it['status']);
    final paper = it['method'] == 'cheque' || it['method'] == 'effet';
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Wrap(children: [
          if (paper && status != 'cashed')
            ListTile(
              leading: const Icon(Icons.check_circle, color: Colors.green),
              title: Text(tr('Marquer encaissé')),
              onTap: () async {
                Navigator.pop(c);
                await DB.setPaymentStatus(toI(it['id'])!, 'cashed');
                _load();
              },
            ),
          if (paper && status != 'bounced')
            ListTile(
              leading: const Icon(Icons.cancel, color: Colors.red),
              title: Text(tr('Marquer impayé')),
              onTap: () async {
                Navigator.pop(c);
                await DB.setPaymentStatus(toI(it['id'])!, 'bounced');
                _load();
              },
            ),
          if (paper && status != 'pending')
            ListTile(
              leading: const Icon(Icons.schedule),
              title: Text(tr('Remettre en attente')),
              onTap: () async {
                Navigator.pop(c);
                await DB.setPaymentStatus(toI(it['id'])!, 'pending');
                _load();
              },
            ),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: Text(tr('Supprimer')),
            onTap: () async {
              Navigator.pop(c);
              final ok = await confirmDialog(context, tr('Supprimer'), money(toD(it['amount'])),
                  cancel: tr('Annuler'));
              if (ok) {
                await DB.deletePayment(toI(it['id'])!);
                _load();
              }
            },
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final partner = p;
    if (partner == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    }
    final isClient = partner['type'] == 'client';
    final bal = toD(partner['balance']);
    final pend = toD(partner['pending']);
    final limit = toD(partner['credit_limit']);
    return Scaffold(
      appBar: AppBar(
        title: Text(toS(partner['name'])),
        actions: [
          IconButton(icon: const Icon(Icons.print), onPressed: _printMenu),
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () async {
              await go(context, PartnerForm(type: toS(partner['type']), partner: partner));
              _load();
            },
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'del') {
                final ok = await confirmDialog(context, tr('Supprimer'), toS(partner['name']),
                    cancel: tr('Annuler'));
                if (ok) {
                  await DB.deletePartner(widget.id);
                  if (context.mounted) Navigator.pop(context);
                }
              }
            },
            itemBuilder: (_) => [PopupMenuItem(value: 'del', child: Text(tr('Supprimer')))],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.only(bottom: 90), children: [
          Card(
            margin: const EdgeInsets.all(12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text(tr('Solde actuel'), style: const TextStyle(fontSize: 15)),
                  const Spacer(),
                  BalanceText(bal, size: 22),
                ]),
                if (pend > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('${tr('Chèques')} ${tr('En attente')}: ${money(pend)}',
                        style: TextStyle(color: Colors.orange.shade900)),
                  ),
                if (limit > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('${tr('Plafond crédit')}: ${money(limit)}',
                        style: TextStyle(color: bal > limit ? Colors.red : Colors.grey.shade700)),
                  ),
                if (toS(partner['phone']).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('📞 ${toS(partner['phone'])}'),
                  ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.payments),
                      label: Text(tr('Nouveau paiement')),
                      onPressed: () async {
                        await go(context, PaymentForm(partner: partner));
                        _load();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: Icon(isClient ? Icons.point_of_sale : Icons.shopping_cart),
                      label: Text(tr(isClient ? 'Nouvelle vente' : 'Nouvel achat')),
                      onPressed: () async {
                        await go(context, DocForm(kind: isClient ? 'sale' : 'purchase', partner: partner));
                        _load();
                      },
                    ),
                  ),
                ]),
                if (isClient) ...[
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.description),
                        label: Text(tr('Facturer des bons')),
                        onPressed: () async {
                          await go(context, InvoiceBonsScreen(partner: partner));
                          _load();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.folder_open),
                        label: Text(tr('Factures groupées')),
                        onPressed: () => go(context, InvoiceList(partnerId: widget.id)),
                      ),
                    ),
                  ]),
                ],
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(tr('Relevé'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
          if (st.isEmpty) const EmptyView(),
          for (final it in st) _stmtTile(it),
        ]),
      ),
    );
  }

  Widget _stmtTile(Map<String, dynamic> it) {
    final isDoc = it['kind'] == 'doc';
    if (isDoc) {
      return ListTile(
        dense: true,
        leading: const Icon(Icons.receipt_long, color: Colors.blue),
        title: Text(toS(it['label'])),
        subtitle: Text(showDate(toS(it['date']))),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('+ ${money(toD(it['debit']))}', style: const TextStyle(fontWeight: FontWeight.bold)),
            Text('${tr('Solde')}: ${money(toD(it['balance']))}', style: const TextStyle(fontSize: 11)),
          ],
        ),
        onTap: () async {
          await go(context, DocView(id: toI(it['id'])!));
          _load();
        },
      );
    }
    final status = toS(it['status']);
    final m = toS(it['method']);
    final paper = m == 'cheque' || m == 'effet';
    Color c = Colors.green.shade700;
    String stl = '';
    if (status == 'pending') {
      c = Colors.orange.shade800;
      stl = ' • ${tr('En attente')} (${showDate(toS(it['due_date']))})';
    } else if (status == 'bounced') {
      c = Colors.red;
      stl = ' • ${tr('Impayé')}';
    }
    return ListTile(
      dense: true,
      leading: Icon(paper ? Icons.request_quote : Icons.payments, color: c),
      title: Text(
          '${methodLabel(m)}${toS(it['cheque_no']).isNotEmpty ? ' N° ${toS(it['cheque_no'])}' : ''}$stl'),
      subtitle: Text(
          '${showDate(toS(it['date']))}${toS(it['doc_number']).isNotEmpty ? '  •  ${toS(it['doc_number'])}' : ''}'),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text('- ${money(toD(it['amount']))}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: c,
                decoration: status == 'bounced' ? TextDecoration.lineThrough : null,
              )),
          Text('${tr('Solde')}: ${money(toD(it['balance']))}', style: const TextStyle(fontSize: 11)),
        ],
      ),
      onTap: () => _payMenu(it),
    );
  }
}

/// Paiement sur compte (client qui paie / on paie le fournisseur)
class PaymentForm extends StatefulWidget {
  final Map<String, dynamic> partner;
  const PaymentForm({super.key, required this.partner});
  @override
  State<PaymentForm> createState() => _PaymentFormState();
}

class _PaymentFormState extends State<PaymentForm> {
  final pay = PaymentDraft(amount: 0);
  final amount = TextEditingController();
  final notes = TextEditingController();
  String date = today();

  @override
  Widget build(BuildContext context) {
    final p = widget.partner;
    final isClient = p['type'] == 'client';
    final bal = toD(p['balance']);
    return Scaffold(
      appBar: AppBar(title: Text('${tr('Nouveau paiement')} - ${toS(p['name'])}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Text(tr('Solde actuel')),
          const Spacer(),
          BalanceText(bal, size: 18),
        ]),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.calendar_today),
          label: Text('${tr('Date')}: ${showDate(date)}'),
          onPressed: () async {
            final d = await pickDate(context, date);
            if (d != null) setState(() => date = d);
          },
        ),
        const SizedBox(height: 12),
        PaymentFields(
          pay: pay,
          amountCtrl: amount,
          amountSuffix: bal > 0
              ? TextButton(
                  onPressed: () => amount.text = bal.toStringAsFixed(2),
                  child: Text(tr('Tout payer')),
                )
              : null,
        ),
        const SizedBox(height: 12),
        TextField(controller: notes, decoration: InputDecoration(labelText: tr('Notes'))),
        const SizedBox(height: 20),
        FilledButton.icon(
          icon: const Icon(Icons.save),
          label: Text(tr('Enregistrer')),
          onPressed: () async {
            pay.amount = parseNum(amount.text);
            if (pay.amount <= 0) return;
            pay.notes = notes.text.trim();
            await DB.addPayment(pay,
                direction: isClient ? 'in' : 'out', partnerId: toI(p['id']), date: date);
            if (context.mounted) {
              snack(context, tr('Enregistré'));
              Navigator.pop(context, true);
            }
          },
        ),
      ]),
    );
  }
}
