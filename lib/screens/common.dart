import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../db.dart';
import '../i18n.dart';
import '../printing/bt.dart';
import '../printing/pdf_doc.dart';
import '../printing/print_data.dart';
import '../utils.dart';
import 'partners.dart';
import 'products.dart';

Future<T?> go<T>(BuildContext context, Widget page) =>
    Navigator.push<T>(context, MaterialPageRoute(builder: (_) => page));

String methodLabel(String m) => isAr ? methodLabelAr(m) : tr(methodLabelFr(m));

class EmptyView extends StatelessWidget {
  final String? text;
  const EmptyView({super.key, this.text});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(text ?? tr('Aucun élément'),
              style: TextStyle(color: Colors.grey.shade600, fontSize: 16)),
        ),
      );
}

class SearchBox extends StatelessWidget {
  final ValueChanged<String> onChanged;
  const SearchBox({super.key, required this.onChanged});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: TextField(
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: tr('Rechercher'),
          ),
          onChanged: onChanged,
        ),
      );
}

/// Texte de solde coloré : rouge si dû
class BalanceText extends StatelessWidget {
  final double value;
  final double size;
  const BalanceText(this.value, {super.key, this.size = 15});
  @override
  Widget build(BuildContext context) => Text(
        money(value),
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.bold,
          color: value > 0.009
              ? Colors.red.shade700
              : (value < -0.009 ? Colors.green.shade700 : Colors.grey.shade700),
        ),
      );
}

// ---------------- Sélection client / fournisseur ----------------
Future<Map<String, dynamic>?> pickPartner(BuildContext context, String type) {
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (_) => _PartnerPicker(type: type),
  );
}

class _PartnerPicker extends StatefulWidget {
  final String type;
  const _PartnerPicker({required this.type});
  @override
  State<_PartnerPicker> createState() => _PartnerPickerState();
}

class _PartnerPickerState extends State<_PartnerPicker> {
  String q = '';
  List<Map<String, dynamic>> items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await DB.partners(widget.type, search: q);
    if (mounted) setState(() => items = r);
  }

  @override
  Widget build(BuildContext context) {
    final isClient = widget.type == 'client';
    return AlertDialog(
      title: Text(tr(isClient ? 'Choisir le client' : 'Choisir le fournisseur')),
      contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      content: SizedBox(
        width: double.maxFinite,
        height: 420,
        child: Column(children: [
          TextField(
            autofocus: false,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: tr('Rechercher')),
            onChanged: (v) {
              q = v;
              _load();
            },
          ),
          const SizedBox(height: 6),
          Expanded(
            child: items.isEmpty
                ? const EmptyView()
                : ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (c, i) {
                      final p = items[i];
                      return ListTile(
                        dense: true,
                        title: Text(toS(p['name'])),
                        subtitle: Text([toS(p['phone']), toS(p['city'])].where((e) => e.isNotEmpty).join(' - ')),
                        trailing: BalanceText(toD(p['balance']), size: 13),
                        onTap: () => Navigator.pop(context, p),
                      );
                    },
                  ),
          ),
        ]),
      ),
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.person_add),
          label: Text(tr(isClient ? 'Nouveau client' : 'Nouveau fournisseur')),
          onPressed: () async {
            final id = await go<int>(context, PartnerForm(type: widget.type));
            if (id != null) {
              final p = await DB.partner(id);
              if (context.mounted) Navigator.pop(context, p);
            }
          },
        ),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Annuler'))),
      ],
    );
  }
}

// ---------------- Sélection produit ----------------
Future<Map<String, dynamic>?> pickProduct(BuildContext context, {int? locationId}) {
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (_) => _ProductPicker(locationId: locationId),
  );
}

class _ProductPicker extends StatefulWidget {
  final int? locationId;
  const _ProductPicker({this.locationId});
  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  String q = '';
  List<Map<String, dynamic>> items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await DB.products(search: q, locationId: widget.locationId);
    if (mounted) setState(() => items = r);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('Produits')),
      contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      content: SizedBox(
        width: double.maxFinite,
        height: 460,
        child: Column(children: [
          TextField(
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: tr('Rechercher')),
            onChanged: (v) {
              q = v;
              _load();
            },
          ),
          const SizedBox(height: 6),
          Expanded(
            child: items.isEmpty
                ? const EmptyView()
                : ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (c, i) {
                      final p = items[i];
                      final st = toD(widget.locationId == null ? p['stock_total'] : p['stock_here']);
                      return ListTile(
                        dense: true,
                        leading: ProductThumb(p['photo'], size: 40),
                        title: Text(toS(p['name'])),
                        subtitle: Text(
                            '${money(toD(p['sell_price']))}  •  ${tr('Stock')}: ${qtyFmt(st)} ${toS(p['unit'])}'),
                        trailing: Text(toS(p['name_ar'])),
                        onTap: () => Navigator.pop(context, p),
                      );
                    },
                  ),
          ),
        ]),
      ),
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.add),
          label: Text(tr('Nouveau produit')),
          onPressed: () async {
            final id = await go<int>(context, const ProductForm());
            if (id != null) {
              final all = await DB.products(locationId: widget.locationId);
              final p = all.where((e) => toI(e['id']) == id).toList();
              if (context.mounted) Navigator.pop(context, p.isEmpty ? null : p.first);
            }
          },
        ),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Annuler'))),
      ],
    );
  }
}

/// Dialogue quantité + prix d'une ligne
Future<LineDraft?> editLineDialog(BuildContext context, LineDraft line,
    {bool showPrice = true, double? available}) {
  final qc = TextEditingController(text: qtyFmt(line.qty).replaceAll(',', '.'));
  final pc = TextEditingController(text: line.price.toStringAsFixed(2));
  return showDialog<LineDraft>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(line.name),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        if (available != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('${tr('Stock actuel')}: ${qtyFmt(available)} ${line.unit ?? ''}',
                style: TextStyle(color: available <= 0 ? Colors.red : Colors.grey.shade700)),
          ),
        Row(children: [
          IconButton.filledTonal(
            icon: const Icon(Icons.remove),
            onPressed: () {
              final v = parseNum(qc.text) - 1;
              qc.text = qtyFmt(v < 0 ? 0 : v).replaceAll(',', '.');
            },
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: qc,
              autofocus: true,
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: tr('Quantité')),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            icon: const Icon(Icons.add),
            onPressed: () => qc.text = qtyFmt(parseNum(qc.text) + 1).replaceAll(',', '.'),
          ),
        ]),
        if (showPrice) ...[
          const SizedBox(height: 12),
          TextField(
            controller: pc,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: tr('Prix'), suffixText: 'DH'),
          ),
        ],
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Annuler'))),
        FilledButton(
          onPressed: () {
            line.qty = parseNum(qc.text);
            if (showPrice) line.price = parseNum(pc.text);
            Navigator.pop(c, line);
          },
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

// ---------------- Champs de paiement ----------------
class PaymentFields extends StatefulWidget {
  final PaymentDraft pay;
  final TextEditingController amountCtrl;
  final VoidCallback? onChanged;
  final Widget? amountSuffix;
  const PaymentFields({
    super.key,
    required this.pay,
    required this.amountCtrl,
    this.onChanged,
    this.amountSuffix,
  });
  @override
  State<PaymentFields> createState() => _PaymentFieldsState();
}

class _PaymentFieldsState extends State<PaymentFields> {
  late final TextEditingController noC = TextEditingController(text: widget.pay.chequeNo ?? '');
  late final TextEditingController bankC = TextEditingController(text: widget.pay.bank ?? '');

  @override
  Widget build(BuildContext context) {
    final p = widget.pay;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: TextField(
            controller: widget.amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: tr('Montant payé'), suffixText: 'DH'),
            onChanged: (_) => widget.onChanged?.call(),
          ),
        ),
        if (widget.amountSuffix != null) ...[const SizedBox(width: 8), widget.amountSuffix!],
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 4, children: [
        for (final m in paymentMethods)
          ChoiceChip(
            label: Text(methodLabel(m)),
            selected: p.method == m,
            onSelected: (_) {
              setState(() => p.method = m);
              widget.onChanged?.call();
            },
          ),
      ]),
      if (p.isPaper) ...[
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: TextField(
              controller: noC,
              decoration: InputDecoration(labelText: tr('N° chèque')),
              onChanged: (v) => p.chequeNo = v,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: bankC,
              decoration: InputDecoration(labelText: tr('Banque')),
              onChanged: (v) => p.bank = v,
            ),
          ),
        ]),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.event),
          label: Text('${tr('Date d\'échéance')}: ${p.dueDate == null ? '-' : showDate(p.dueDate)}'),
          onPressed: () async {
            final d = await pickDate(context, p.dueDate);
            if (d != null) setState(() => p.dueDate = d);
          },
        ),
      ],
    ]);
  }
}

// ---------------- Impression ----------------
Future<void> showPrintSheet(BuildContext context, int docId) async {
  final def = DB.get('ticket_width', '58');
  await showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Wrap(children: [
        ListTile(
          leading: const Icon(Icons.receipt_long),
          title: Text('${tr('Ticket 58mm')}${def == '58' ? '  ✓' : ''}'),
          subtitle: Text(tr('Imprimante Bluetooth')),
          onTap: () {
            Navigator.pop(c);
            printTicket(context, docId, 58);
          },
        ),
        ListTile(
          leading: const Icon(Icons.receipt),
          title: Text('${tr('Ticket 80mm')}${def == '80' ? '  ✓' : ''}'),
          subtitle: Text(tr('Imprimante Bluetooth')),
          onTap: () {
            Navigator.pop(c);
            printTicket(context, docId, 80);
          },
        ),
        ListTile(
          leading: const Icon(Icons.description),
          title: Text(tr('Feuille A4')),
          onTap: () {
            Navigator.pop(c);
            _pdf(context, docId, 'A4', share: false);
          },
        ),
        ListTile(
          leading: const Icon(Icons.description_outlined),
          title: Text(tr('Feuille A5')),
          onTap: () {
            Navigator.pop(c);
            _pdf(context, docId, 'A5', share: false);
          },
        ),
        ListTile(
          leading: const Icon(Icons.share, color: Colors.green),
          title: Text('${tr('Partager PDF')} (WhatsApp) A4'),
          onTap: () {
            Navigator.pop(c);
            _pdf(context, docId, 'A4', share: true);
          },
        ),
        ListTile(
          leading: const Icon(Icons.share_outlined, color: Colors.green),
          title: Text('${tr('Partager PDF')} A5'),
          onTap: () {
            Navigator.pop(c);
            _pdf(context, docId, 'A5', share: true);
          },
        ),
      ]),
    ),
  );
}

Future<void> printTicket(BuildContext context, int docId, int mm) async {
  final d = await PrintData.load(docId);
  if (d == null) return;
  if (!context.mounted) return;
  snack(context, '...');
  try {
    final err = await BtPrinter.printDoc(d, mm);
    if (!context.mounted) return;
    if (err != null) {
      snack(context, err, error: true);
    } else {
      snack(context, tr('Impression envoyée'));
    }
  } catch (e) {
    if (context.mounted) snack(context, 'Erreur: $e', error: true);
  }
}

Future<void> _pdf(BuildContext context, int docId, String f, {required bool share}) async {
  final d = await PrintData.load(docId);
  if (d == null) return;
  try {
    if (share) {
      await PdfOut.shareDoc(d, f);
    } else {
      await PdfOut.printDoc(d, f);
    }
  } catch (e) {
    if (context.mounted) snack(context, 'Erreur: $e', error: true);
  }
}

/// Petite carte pour le tableau de bord
class StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  const StatCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    this.onTap,
  });
  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(title,
                      style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                ),
              ]),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(value,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
              ),
            ]),
          ),
        ),
      );
}

/// Liste déroulante d'emplacements (dépôts / camions)
class LocationDropdown extends StatelessWidget {
  final String label;
  final int? value;
  final List<Map<String, dynamic>> locations;
  final ValueChanged<int?> onChanged;
  const LocationDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.locations,
    required this.onChanged,
  });
  @override
  Widget build(BuildContext context) {
    final ids = locations.map((l) => toI(l['id'])).toSet();
    return InputDecorator(
      decoration: InputDecoration(labelText: label),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: ids.contains(value) ? value : null,
          isExpanded: true,
          isDense: true,
          items: [
            for (final l in locations)
              DropdownMenuItem<int>(
                value: toI(l['id']),
                child: Row(children: [
                  Icon(l['type'] == 'vehicle' ? Icons.local_shipping : Icons.warehouse, size: 18),
                  const SizedBox(width: 6),
                  Expanded(child: Text(toS(l['name']), overflow: TextOverflow.ellipsis)),
                ]),
              ),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}

/// Photo du produit (ou icône si pas de photo)
class ProductThumb extends StatelessWidget {
  final Object? photo;
  final double size;
  const ProductThumb(this.photo, {super.key, this.size = 46});
  @override
  Widget build(BuildContext context) {
    final b = photo;
    if (b is Uint8List && b.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.memory(b, width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.grey.shade200,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(Icons.inventory_2, color: Colors.grey.shade500, size: size * 0.5),
    );
  }
}

/// Menu d'impression pour n'importe quel document (facture groupée, etc.)
Future<void> showPrintSheetFor(BuildContext context, Future<PrintData?> Function() load) async {
  final def = DB.get('ticket_width', '58');
  Future<void> pdf(String f, bool share) async {
    final d = await load();
    if (d == null) return;
    try {
      if (share) {
        await PdfOut.shareDoc(d, f);
      } else {
        await PdfOut.printDoc(d, f);
      }
    } catch (e) {
      if (context.mounted) snack(context, 'Erreur: $e', error: true);
    }
  }

  await showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Wrap(children: [
        for (final mm in [58, 80])
          ListTile(
            leading: const Icon(Icons.receipt_long),
            title: Text('${tr(mm == 58 ? 'Ticket 58mm' : 'Ticket 80mm')}${def == '$mm' ? '  ✓' : ''}'),
            subtitle: Text(tr('Imprimante Bluetooth')),
            onTap: () {
              Navigator.pop(c);
              printTicketFor(context, load, mm);
            },
          ),
        ListTile(
          leading: const Icon(Icons.description),
          title: Text(tr('Feuille A4')),
          onTap: () {
            Navigator.pop(c);
            pdf('A4', false);
          },
        ),
        ListTile(
          leading: const Icon(Icons.description_outlined),
          title: Text(tr('Feuille A5')),
          onTap: () {
            Navigator.pop(c);
            pdf('A5', false);
          },
        ),
        ListTile(
          leading: const Icon(Icons.share, color: Colors.green),
          title: Text('${tr('Partager PDF')} (WhatsApp) A4'),
          onTap: () {
            Navigator.pop(c);
            pdf('A4', true);
          },
        ),
      ]),
    ),
  );
}

Future<void> printTicketFor(BuildContext context, Future<PrintData?> Function() load, int mm) async {
  final d = await load();
  if (d == null || !context.mounted) return;
  snack(context, '...');
  try {
    final err = await BtPrinter.printDoc(d, mm);
    if (!context.mounted) return;
    snack(context, err ?? tr('Impression envoyée'), error: err != null);
  } catch (e) {
    if (context.mounted) snack(context, 'Erreur: $e', error: true);
  }
}
