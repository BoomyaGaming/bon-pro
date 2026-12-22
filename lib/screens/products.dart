import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../db.dart';
import '../i18n.dart';
import '../utils.dart';
import 'common.dart';
import 'scan.dart';

class ProductList extends StatefulWidget {
  const ProductList({super.key});
  @override
  State<ProductList> createState() => _ProductListState();
}

class _ProductListState extends State<ProductList> {
  String q = '';
  List<Map<String, dynamic>> items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await DB.products(search: q);
    if (mounted) setState(() => items = r);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${tr('Produits')} (${items.length})')),
      floatingActionButton: FloatingActionButton(
        child: const Icon(Icons.add),
        onPressed: () async {
          await go(context, const ProductForm());
          _load();
        },
      ),
      body: Column(children: [
        SearchBox(onChanged: (v) {
          q = v;
          _load();
        }),
        Expanded(
          child: items.isEmpty
              ? const EmptyView()
              : ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (c, i) {
                    final p = items[i];
                    final st = toD(p['stock_total']);
                    final low = toD(p['min_stock']) > 0 && st <= toD(p['min_stock']);
                    return ListTile(
                      leading: ProductThumb(p['photo']),
                      title: Text(toS(p['name'])),
                      subtitle: Text([
                        if (toS(p['name_ar']).isNotEmpty) toS(p['name_ar']),
                        if (toS(p['code']).isNotEmpty) toS(p['code']),
                      ].join('  •  ')),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(money(toD(p['sell_price'])),
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                          Text('${tr('Stock')}: ${qtyFmt(st)} ${toS(p['unit'])}',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: low ? FontWeight.bold : null,
                                  color: (st <= 0 || low) ? Colors.red : Colors.grey.shade700)),
                        ],
                      ),
                      onTap: () async {
                        await go(context, ProductForm(product: p));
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

class ProductForm extends StatefulWidget {
  final Map<String, dynamic>? product;
  const ProductForm({super.key, this.product});
  @override
  State<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<ProductForm> {
  late final Map<String, dynamic> p = Map<String, dynamic>.from(widget.product ?? {});
  late final name = TextEditingController(text: toS(p['name']));
  late final nameAr = TextEditingController(text: toS(p['name_ar']));
  late final code = TextEditingController(text: toS(p['code']));
  late final unit = TextEditingController(text: toS(p['unit']));
  late final sell = TextEditingController(text: p['sell_price'] == null ? '' : toD(p['sell_price']).toString());
  late final buy = TextEditingController(text: p['buy_price'] == null ? '' : toD(p['buy_price']).toString());
  late final tva = TextEditingController(
      text: p['tva'] == null ? DB.get('default_tva', '20') : qtyFmt(toD(p['tva'])).replaceAll(',', '.'));
  late final minStock = TextEditingController(
      text: toD(p['min_stock']) == 0 ? '' : qtyFmt(toD(p['min_stock'])).replaceAll(',', '.'));
  late Uint8List? photo = p['photo'] is Uint8List ? p['photo'] as Uint8List : null;
  List<Map<String, dynamic>> stock = [];

  Future<void> _pick(ImageSource src) async {
    try {
      final x = await ImagePicker().pickImage(source: src, maxWidth: 600, maxHeight: 600, imageQuality: 70);
      if (x == null) return;
      final b = await x.readAsBytes();
      if (mounted) setState(() => photo = b);
    } catch (e) {
      if (mounted) snack(context, 'Erreur: $e', error: true);
    }
  }

  @override
  void initState() {
    super.initState();
    final id = toI(p['id']);
    if (id != null) {
      DB.productStock(id).then((r) {
        if (mounted) setState(() => stock = r);
      });
    }
  }

  Future<void> _save() async {
    if (name.text.trim().isEmpty) {
      snack(context, tr('Nom obligatoire'), error: true);
      return;
    }
    final id = await DB.saveProduct({
      'id': p['id'],
      'name': name.text.trim(),
      'name_ar': nameAr.text.trim(),
      'code': code.text.trim(),
      'unit': unit.text.trim(),
      'sell_price': parseNum(sell.text),
      'buy_price': parseNum(buy.text),
      'tva': parseNum(tva.text),
      'min_stock': parseNum(minStock.text),
      'photo': photo,
    });
    if (mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final editing = p['id'] != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? tr('Modifier') : tr('Nouveau produit')),
        actions: [
          if (editing)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await confirmDialog(context, tr('Supprimer'), toS(p['name']),
                    cancel: tr('Annuler'));
                if (ok) {
                  await DB.deleteProduct(toI(p['id'])!);
                  if (context.mounted) Navigator.pop(context);
                }
              },
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Center(child: ProductThumb(photo, size: 130)),
        const SizedBox(height: 8),
        Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.photo_camera),
            label: Text(tr('Caméra')),
            onPressed: () => _pick(ImageSource.camera),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.photo_library),
            label: Text(tr('Galerie')),
            onPressed: () => _pick(ImageSource.gallery),
          ),
          if (photo != null)
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              onPressed: () => setState(() => photo = null),
            ),
        ]),
        const SizedBox(height: 16),
        TextField(controller: name, decoration: InputDecoration(labelText: '${tr('Nom')} *')),
        const SizedBox(height: 12),
        TextField(
          controller: nameAr,
          textDirection: TextDirection.rtl,
          decoration: InputDecoration(labelText: tr('Nom en arabe')),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: TextField(
              controller: code,
              decoration: InputDecoration(
                labelText: tr('Référence / code'),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.qr_code_scanner),
                  onPressed: () async {
                    final c = await go<String>(context, const ScanPage());
                    if (c != null) setState(() => code.text = c);
                  },
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
              child: TextField(
                  controller: unit,
                  decoration: InputDecoration(labelText: tr('Unité'), hintText: 'pcs, kg, carton...'))),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: TextField(
              controller: sell,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: tr('Prix de vente (TTC)'), suffixText: 'DH'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: buy,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: tr('Prix d\'achat'), suffixText: 'DH'),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        TextField(
          controller: tva,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: tr('TVA %'), helperText: '0 / 7 / 10 / 14 / 20'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: minStock,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: tr('Stock minimum (alerte)'), helperText: tr('0 = pas d\'alerte')),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          icon: const Icon(Icons.save),
          label: Text(tr('Enregistrer')),
          onPressed: _save,
        ),
        if (stock.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(tr('Stock'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          for (final s in stock)
            ListTile(
              dense: true,
              leading: Icon(s['type'] == 'vehicle' ? Icons.local_shipping : Icons.warehouse),
              title: Text(toS(s['name'])),
              trailing: Text('${qtyFmt(toD(s['qty']))} ${unit.text}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
        ],
      ]),
    );
  }
}
