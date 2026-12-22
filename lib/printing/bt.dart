import 'dart:math' as math;

import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

import '../db.dart';
import '../i18n.dart';
import 'pos.dart';
import 'print_data.dart';
import 'ticket.dart';

/// Imprimante thermique Bluetooth (58mm / 80mm)
class BtPrinter {
  static Future<void> ensurePermissions() async {
    try {
      await [
        Permission.bluetoothConnect,
        Permission.bluetoothScan,
        Permission.location,
      ].request();
    } catch (_) {}
  }

  static Future<List<BluetoothInfo>> paired() async {
    await ensurePermissions();
    return PrintBluetoothThermal.pairedBluetooths;
  }

  static Future<void> disconnect() async {
    try {
      await PrintBluetoothThermal.disconnect;
    } catch (_) {}
  }

  /// Retourne null si OK, sinon un message d'erreur.
  static Future<String?> printBytes(List<int> bytes) async {
    final mac = DB.get('printer_mac');
    if (mac.isEmpty) return tr('Choisissez une imprimante dans Paramètres');
    await ensurePermissions();
    final enabled = await PrintBluetoothThermal.bluetoothEnabled;
    if (!enabled) return 'Bluetooth OFF';
    bool ok = await PrintBluetoothThermal.connectionStatus;
    if (!ok) {
      ok = await PrintBluetoothThermal.connect(macPrinterAddress: mac);
    }
    if (!ok) return tr('Imprimante non connectée');
    const chunk = 1024;
    for (int i = 0; i < bytes.length; i += chunk) {
      final part = bytes.sublist(i, math.min(i + chunk, bytes.length));
      final r = await PrintBluetoothThermal.writeBytes(part);
      if (!r) return tr('Imprimante non connectée');
      await Future.delayed(const Duration(milliseconds: 20));
    }
    return null;
  }

  /// L'imprimante intégrée du POS est toujours 58 mm.
  static int widthFor(int mm) => PosPrinter.enabled ? dots58 : (mm == 80 ? dots80 : dots58);

  /// Imprime un ticket sur l'imprimante choisie (POS intégrée ou Bluetooth).
  static Future<String?> printTicket(List<TItem> items, int w) async {
    if (PosPrinter.enabled) return PosPrinter.printItems(items);
    return printBytes(await ticketBytes(items, w));
  }

  static Future<String?> printDoc(PrintData d, int mm) async {
    final w = widthFor(mm);
    return printTicket(buildDocTicket(d, w), w);
  }

  static Future<String?> printStatement(
      Map<String, dynamic> partner, List<Map<String, dynamic>> st, int mm) async {
    final w = widthFor(mm);
    return printTicket(buildStatementTicket(partner, st, w), w);
  }

  static Future<String?> printTest(int mm) async {
    final w = widthFor(mm);
    return printTicket(buildTestTicket(w), w);
  }
}
