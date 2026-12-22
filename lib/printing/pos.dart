import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:z92_pos_printer_flutter_sdk/z92_pos_printer_flutter_sdk.dart';

import '../db.dart';
import '../i18n.dart';
import 'ticket.dart';

/// Imprimante intégrée des POS Android ZCS (WD910 / WDLink, Z91, Z92...).
/// Le ticket est dessiné comme une image (arabe + français), puis envoyé
/// au SDK du constructeur.
class PosPrinter {
  static final _p = PrinterPosSystem();

  /// 'pos' = imprimante intégrée, sinon Bluetooth.
  static bool get enabled => DB.get('printer_type', 'bt') == 'pos';

  /// Retourne null si OK, sinon un message d'erreur.
  static Future<String?> printItems(List<TItem> items) async {
    try {
      final img = await renderItems(items, dots58);
      final bd = await img.toByteData(format: ui.ImageByteFormat.png);
      if (bd == null) return tr('Erreur imprimante POS');
      final ok = await _p.printImage(pathImage: bd.buffer.asUint8List());
      if (ok != true) return tr('Imprimante POS non disponible');
      await _p.printSpace(space: 3);
      return null;
    } on PlatformException catch (e) {
      return '${tr('Erreur imprimante POS')}: ${e.message ?? e.code}';
    } on MissingPluginException {
      return tr('Imprimante POS non disponible');
    } catch (e) {
      return '${tr('Erreur imprimante POS')}: $e';
    }
  }
}
