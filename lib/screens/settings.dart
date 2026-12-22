import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart';

import '../db.dart';
import '../i18n.dart';
import '../printing/bt.dart';
import '../utils.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const fields = <String, String>{
    'company_name': 'Nom société',
    'company_name_ar': 'Nom en arabe',
    'company_phone': 'Téléphone',
    'company_address': 'Adresse',
    'company_ice': 'ICE',
    'company_rc': 'RC',
    'company_if': 'IF',
    'company_patente': 'Patente',
    'company_rib': 'RIB',
    'ticket_footer': 'Message bas du ticket',
  };
  final Map<String, TextEditingController> ctrl = {};
  String width = DB.get('ticket_width', '58');
  String printerType = DB.get('printer_type', 'bt');
  final tva = TextEditingController(text: DB.get('default_tva', '20'));

  @override
  void initState() {
    super.initState();
    for (final k in fields.keys) {
      ctrl[k] = TextEditingController(
          text: DB.get(k, k == 'ticket_footer' ? 'Merci pour votre confiance' : ''));
    }
  }

  Future<void> _save() async {
    for (final e in ctrl.entries) {
      await DB.set(e.key, e.value.text.trim());
    }
    await DB.set('ticket_width', width);
    await DB.set('default_tva', tva.text.trim());
    if (mounted) snack(context, tr('Enregistré'));
  }

  Future<void> _choosePrinter() async {
    try {
      final list = await BtPrinter.paired();
      if (!mounted) return;
      if (list.isEmpty) {
        snack(context, tr('Aucune imprimante appairée. Appairez-la dans les réglages Bluetooth du téléphone.'),
            error: true);
        return;
      }
      final chosen = await showDialog<List<String>>(
        context: context,
        builder: (c) => SimpleDialog(
          title: Text(tr('Choisir imprimante')),
          children: [
            for (final b in list)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(c, [b.name, b.macAdress]),
                child: ListTile(
                  leading: const Icon(Icons.print),
                  title: Text(b.name),
                  subtitle: Text(b.macAdress),
                ),
              ),
          ],
        ),
      );
      if (chosen == null) return;
      await BtPrinter.disconnect();
      await DB.set('printer_name', chosen[0]);
      await DB.set('printer_mac', chosen[1]);
      setState(() {});
    } catch (e) {
      if (mounted) snack(context, 'Erreur: $e', error: true);
    }
  }

  Future<void> _backup() async {
    try {
      await DB.db.rawQuery('PRAGMA wal_checkpoint(FULL)');
      final src = await DB.path();
      final dir = await getDatabasesPath();
      final out = p.join(dir, 'BonPro-sauvegarde-${today()}.db');
      await File(src).copy(out);
      await SharePlus.instance.share(
          ShareParams(files: [XFile(out)], text: 'Sauvegarde Bon Pro ${showDate(today())}'));
    } catch (e) {
      if (mounted) snack(context, 'Erreur: $e', error: true);
    }
  }

  Future<void> _restore() async {
    try {
      final res = await FilePicker.platform.pickFiles(type: FileType.any);
      final path = res?.files.single.path;
      if (path == null || !mounted) return;
      final head = await File(path).openRead(0, 15).fold<List<int>>([], (a, b) => a..addAll(b));
      if (String.fromCharCodes(head) != 'SQLite format 3') {
        if (mounted) snack(context, 'Fichier invalide', error: true);
        return;
      }
      if (!mounted) return;
      final ok = await confirmDialog(context, tr('Restaurer une sauvegarde'),
          tr('Restaurer ? Les données actuelles seront remplacées.'),
          cancel: tr('Annuler'));
      if (!ok) return;
      final dst = await DB.path();
      await DB.close();
      for (final ext in ['-wal', '-shm', '-journal']) {
        final f = File('$dst$ext');
        if (await f.exists()) await f.delete();
      }
      await File(path).copy(dst);
      await DB.init();
      appLang.value = DB.get('lang', 'fr');
      if (mounted) {
        snack(context, tr('Restauration terminée. Redémarrez l\'application.'));
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
    } catch (e) {
      if (mounted) snack(context, 'Erreur: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final printer = DB.get('printer_name');
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Paramètres')),
        actions: [IconButton(icon: const Icon(Icons.save), onPressed: _save)],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        // Langue
        Text(tr('Langue'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 6),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'fr', label: Text('Français')),
            ButtonSegment(value: 'ar', label: Text('العربية')),
          ],
          selected: {appLang.value},
          onSelectionChanged: (s) async {
            await _save();
            await DB.set('lang', s.first);
            appLang.value = s.first;
          },
        ),
        const Divider(height: 32),

        // Imprimante
        Text(tr('Imprimante'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 6),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'bt', icon: const Icon(Icons.bluetooth), label: Text(tr('Bluetooth'))),
            ButtonSegment(value: 'pos', icon: const Icon(Icons.point_of_sale), label: Text(tr('POS intégrée'))),
          ],
          selected: {printerType},
          onSelectionChanged: (s) async {
            setState(() => printerType = s.first);
            await DB.set('printer_type', printerType);
          },
        ),
        if (printerType == 'pos')
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(tr('Imprimante intégrée du POS (WD910 / ZCS), papier 58 mm')),
          ),
        if (printerType == 'bt') ...[
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.print),
          title: Text(printer.isEmpty ? '-' : printer),
          subtitle: Text(DB.get('printer_mac')),
          trailing: FilledButton.tonal(onPressed: _choosePrinter, child: Text(tr('Choisir imprimante'))),
        ),
        Text(tr('Largeur ticket par défaut')),
        const SizedBox(height: 6),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: '58', label: Text('58 mm')),
            ButtonSegment(value: '80', label: Text('80 mm')),
          ],
          selected: {width},
          onSelectionChanged: (s) async {
            setState(() => width = s.first);
            await DB.set('ticket_width', width);
          },
        ),
        ],
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.receipt),
          label: Text(tr('Test impression')),
          onPressed: () async {
            await _save();
            final err = await BtPrinter.printTest(int.parse(width));
            if (context.mounted) snack(context, err ?? tr('Impression envoyée'), error: err != null);
          },
        ),
        const Divider(height: 32),

        // Société
        Text(tr('Infos société'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        for (final e in fields.entries) ...[
          TextField(
            controller: ctrl[e.key],
            textDirection: e.key == 'company_name_ar' ? TextDirection.rtl : null,
            decoration: InputDecoration(labelText: tr(e.value)),
          ),
          const SizedBox(height: 10),
        ],
        TextField(
          controller: tva,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: tr('Taux TVA par défaut'), suffixText: '%'),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(icon: const Icon(Icons.save), label: Text(tr('Enregistrer')), onPressed: _save),
        const Divider(height: 32),

        // Sauvegarde
        Text(tr('Sauvegarde'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.cloud_upload),
          label: Text(tr('Exporter la sauvegarde')),
          onPressed: _backup,
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.restore),
          label: Text(tr('Restaurer une sauvegarde')),
          onPressed: _restore,
        ),
        const SizedBox(height: 24),
        Center(child: Text('Bon Pro v1.0', style: TextStyle(color: Colors.grey.shade500))),
      ]),
    );
  }
}
