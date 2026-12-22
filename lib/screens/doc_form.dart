import 'package:flutter/material.dart';

import '../db.dart';
import '../i18n.dart';
import '../utils.dart';
import 'common.dart';
import 'doc_view.dart';
import 'products.dart';
import 'scan.dart';

/// Nouvelle vente (bon / facture) ou nouvel achat
class DocForm extends StatefulWidget {
  final String kind; // sale | purchase
  final Map<String, dynamic>? partner;
  final bool autoScan;
  const DocForm({super.key, required this.kind, this.partner, this.autoScan = false});
  @override
  State<DocForm> createState() => _DocFormState();
}

class _DocFormState extends State<DocForm> {
  bool get isSale => widget.kind == 'sale';
  String type = 'bon';
  String date = today();
  Map<String, dynamic>? partner;
  int? locationId;
  List<Map<String, dynamic>> locations = [];
  final List<LineDraft> lines = [];
  final Map<int, double> available = {};
  final discount = TextEditingController();
  final amount = TextEditingController();
  final ref = TextEditingController();
  final notes = TextEditingController();
  final pay = PaymentDraft(amount: 0);
  bool saving = false;
  final scanCtrl = TextEditingController();
  final scanFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    partner = widget.partner;
    if (!isSale) type = 'achat';
    if (isSale) type = DB.get('default_doc_type', 'bon');
    _init().then((_) {
      if (widget.autoScan && mounted) _openScanner();
    });
  }

  @override
  void dispose() {
    scanFocus.dispose();
    super.dispose();
  }

  /// Ajoute (ou +1) le produit qui a ce code-barre. Retourne un message court.
  Future<String?> _addByCode(String code) async {
    final p = await DB.productByCode(code);
    if (!mounted) return null;
    if (p == null) return '✗ $code : ${tr('Produit introuvable')}';
    final pid = toI(p['id'])!;
    final existing = lines.where((l) => l.productId == pid).toList();
    LineDraft line;
    if (existing.isNotEmpty) {
      line = existing.first;
      line.qty += 1;
    } else {
      line = LineDraft(
        productId: pid,
        name: toS(p['name']),
        nameAr: toS(p['name_ar']).isEmpty ? null : toS(p['name_ar']),
        unit: toS(p['unit']).isEmpty ? null : toS(p['unit']),
        qty: 1,
        price: isSale ? toD(p['sell_price']) : toD(p['buy_price']),
        tva: toD(p['tva']),
      );
      lines.add(line);
      if (locationId != null) available[pid] = await DB.stockQty(pid, locationId!);
    }
    if (mounted) setState(() {});
    return '✓ ${line.name}  x${qtyFmt(line.qty)}\n${tr('Total')}: ${money(total)}';
  }

  Future<void> _scanSubmitted(String v) async {
    final code = v.trim();
    scanCtrl.clear();
    if (code.isEmpty) return;
    final p = await DB.productByCode(code);
    if (!mounted) return;
    if (p == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$code : ${tr('Produit introuvable')}'),
        action: SnackBarAction(
          label: tr('Nouveau produit'),
          onPressed: () async {
            await go(context, ProductForm(product: {'code': code}));
            if (mounted) _addByCode(code);
          },
        ),
      ));
    } else {
      await _addByCode(code);
    }
    if (mounted) scanFocus.requestFocus();
  }

  Future<void> _openScanner() async {
    await go(context, ScanPage(continuous: true, onCode: _addByCode));
  }

  Future<void> _init() async {
    final locs = await DB.locations();
    final saved = int.tryParse(DB.get(isSale ? 'last_loc_sale' : 'last_loc_purchase'));
    int? loc;
    if (saved != null && locs.any((l) => toI(l['id']) == saved)) loc = saved;
    if (loc == null && locs.isNotEmpty) {
      final pref = locs.where((l) => l['type'] == (isSale ? 'vehicle' : 'depot')).toList();
      loc = toI((pref.isEmpty ? locs.first : pref.first)['id']);
    }
    if (mounted) {
      setState(() {
        locations = locs;
        locationId = loc;
      });
    }
  }

  double get subtotal => lines.fold<double>(0, (s, l) => s + l.total);
  double get total => subtotal - parseNum(discount.text);
  double get paid => parseNum(amount.text);
  double get rest => total - paid;

  Future<void> _refreshAvailable() async {
    available.clear();
    if (locationId == null) return;
    for (final l in lines) {
      if (l.productId != null) available[l.productId!] = await DB.stockQty(l.productId!, locationId!);
    }
    if (mounted) setState(() {});
  }

  Future<void> _addProduct() async {
    final p = await pickProduct(context, locationId: locationId);
    if (p == null || !mounted) return;
    final pid = toI(p['id'])!;
    final existing = lines.where((l) => l.productId == pid).toList();
    final stockHere = locationId == null ? null : await DB.stockQty(pid, locationId!);
    if (!mounted) return;
    if (existing.isNotEmpty) {
      await _editLine(existing.first);
      return;
    }
    final line = LineDraft(
      productId: pid,
      name: toS(p['name']),
      nameAr: toS(p['name_ar']).isEmpty ? null : toS(p['name_ar']),
      unit: toS(p['unit']).isEmpty ? null : toS(p['unit']),
      qty: 1,
      price: isSale ? toD(p['sell_price']) : toD(p['buy_price']),
      tva: toD(p['tva']),
    );
    final r = await editLineDialog(context, line, available: stockHere);
    if (r != null && r.qty != 0) {
      setState(() {
        lines.add(r);
        if (stockHere != null) available[pid] = stockHere;
      });
    }
  }

  Future<void> _editLine(LineDraft l) async {
    final r = await editLineDialog(context, l,
        available: l.productId == null ? null : available[l.productId!]);
    if (r == null) return;
    setState(() {
      if (r.qty == 0) lines.remove(l);
    });
  }

  Future<void> _save({bool printAfter = false}) async {
    if (saving) return;
    if (lines.isEmpty) {
      snack(context, tr('Ajoutez au moins un produit'), error: true);
      return;
    }
    if (locationId == null) return;
    pay.amount = paid;
    if (pay.amount > 0 && pay.isPaper && (pay.dueDate == null || pay.dueDate!.isEmpty)) {
      pay.dueDate = date;
    }
    // Vérifs
    if (isSale) {
      final short = lines.where((l) =>
          l.productId != null && available.containsKey(l.productId) && l.qty > (available[l.productId] ?? 0));
      if (short.isNotEmpty) {
        final ok = await confirmDialog(
            context, tr('Stock insuffisant'), short.map((l) => l.name).join('\n'),
            ok: tr('Enregistrer'), cancel: tr('Annuler'));
        if (!ok) return;
      }
      final p = partner;
      if (p != null && rest > 0.009) {
        final limit = toD(p['credit_limit']);
        final after = toD(p['balance']) + rest;
        if (limit > 0 && after > limit && mounted) {
          final ok = await confirmDialog(context, tr('Plafond crédit'),
              '${toS(p['name'])}\n${tr('Solde')}: ${money(after)} > ${money(limit)}',
              ok: tr('Enregistrer'), cancel: tr('Annuler'));
          if (!ok) return;
        }
      }
    }
    setState(() => saving = true);
    try {
      final id = await DB.saveDocument(
        kind: widget.kind,
        type: type,
        date: date,
        partnerId: toI(partner?['id']),
        locationId: locationId!,
        lines: lines,
        discount: parseNum(discount.text),
        ref: ref.text.trim().isEmpty ? null : ref.text.trim(),
        notes: notes.text.trim().isEmpty ? null : notes.text.trim(),
        payments: pay.amount > 0 ? [pay] : const [],
      );
      await DB.set(isSale ? 'last_loc_sale' : 'last_loc_purchase', '$locationId');
      if (isSale) await DB.set('default_doc_type', type);
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => DocView(id: id, autoPrint: printAfter)),
      );
    } catch (e) {
      if (mounted) {
        setState(() => saving = false);
        snack(context, 'Erreur: $e', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = partner;
    return Scaffold(
      appBar: AppBar(title: Text(tr(isSale ? 'Nouvelle vente' : 'Nouvel achat'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 120), children: [
        if (isSale)
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'bon', label: Text(tr('Bon')), icon: const Icon(Icons.receipt_long)),
              ButtonSegment(value: 'facture', label: Text(tr('Facture')), icon: const Icon(Icons.description)),
            ],
            selected: {type},
            onSelectionChanged: (s) => setState(() => type = s.first),
          ),
        const SizedBox(height: 10),
        Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: Icon(isSale ? Icons.person : Icons.local_shipping),
            title: Text(p == null
                ? tr(isSale ? 'Client comptoir' : 'Choisir le fournisseur')
                : toS(p['name'])),
            subtitle: p == null
                ? Text(tr(isSale ? 'Choisir le client' : ''))
                : Text('${tr('Solde')}: ${money(toD(p['balance']))}'),
            trailing: p == null
                ? const Icon(Icons.chevron_right)
                : IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => partner = null),
                  ),
            onTap: () async {
              final r = await pickPartner(context, isSale ? 'client' : 'supplier');
              if (r != null) setState(() => partner = r);
            },
          ),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.calendar_today, size: 18),
              label: Text(showDate(date)),
              onPressed: () async {
                final d = await pickDate(context, date);
                if (d != null) setState(() => date = d);
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: LocationDropdown(
              label: tr('Emplacement'),
              value: locationId,
              locations: locations,
              onChanged: (v) {
                setState(() => locationId = v);
                _refreshAvailable();
              },
            ),
          ),
        ]),
        if (!isSale) ...[
          const SizedBox(height: 10),
          TextField(controller: ref, decoration: InputDecoration(labelText: tr('Facture fournisseur N°'))),
        ],
        const SizedBox(height: 14),
        Row(children: [
          Text('${tr('Produits')} (${lines.length})',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const Spacer(),
          FilledButton.tonalIcon(
            icon: const Icon(Icons.add),
            label: Text(tr('Ajouter produit')),
            onPressed: _addProduct,
          ),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: TextField(
              controller: scanCtrl,
              focusNode: scanFocus,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.qr_code_scanner),
                hintText: tr('Scanner ou taper le code'),
              ),
              onSubmitted: _scanSubmitted,
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            iconSize: 28,
            tooltip: tr('Scanner'),
            icon: const Icon(Icons.photo_camera),
            onPressed: _openScanner,
          ),
        ]),
        const SizedBox(height: 6),
        for (final l in lines) _lineTile(l),
        if (lines.isEmpty)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Center(child: Text(tr('Ajoutez au moins un produit'), style: const TextStyle(color: Colors.grey))),
          ),
        const Divider(height: 24),
        TextField(
          controller: discount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: tr('Remise'), suffixText: 'DH'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(children: [
            Text(tr('Total'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const Spacer(),
            Text(money(total), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          ]),
        ),
        const SizedBox(height: 14),
        Text(tr('Paiement'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        PaymentFields(
          pay: pay,
          amountCtrl: amount,
          onChanged: () => setState(() {}),
          amountSuffix: TextButton(
            onPressed: () => setState(() => amount.text = total.toStringAsFixed(2)),
            child: Text(tr('Tout payer')),
          ),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Text(tr('Reste à payer'), style: const TextStyle(fontSize: 15)),
          const Spacer(),
          BalanceText(rest, size: 18),
        ]),
        if (isSale && p == null && rest > 0.009)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('⚠ ${tr('Client comptoir')}: ${tr('Choisir le client')}',
                style: TextStyle(color: Colors.orange.shade900)),
          ),
        const SizedBox(height: 10),
        TextField(controller: notes, decoration: InputDecoration(labelText: tr('Notes'))),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                icon: const Icon(Icons.save),
                label: Text(tr('Enregistrer')),
                onPressed: saving ? null : () => _save(),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                icon: const Icon(Icons.print),
                label: Text('${tr('Enregistrer')} + ${tr('Imprimer')}', overflow: TextOverflow.ellipsis),
                onPressed: saving ? null : () => _save(printAfter: true),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _lineTile(LineDraft l) {
    final av = l.productId == null ? null : available[l.productId!];
    final short = isSale && av != null && l.qty > av;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 3),
      child: ListTile(
        dense: true,
        title: Text(l.name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          '${qtyFmt(l.qty)} ${l.unit ?? ''} x ${money(l.price)}${short ? '   ⚠ ${tr('Stock')}: ${qtyFmt(av)}' : ''}',
          style: TextStyle(color: short ? Colors.red : null),
        ),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(money(l.total), style: const TextStyle(fontWeight: FontWeight.bold)),
          IconButton(
            icon: const Icon(Icons.delete_outline, size: 20),
            onPressed: () => setState(() => lines.remove(l)),
          ),
        ]),
        onTap: () => _editLine(l),
      ),
    );
  }
}
