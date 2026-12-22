import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../i18n.dart';

/// Scanner code-barre / QR avec la caméra.
/// [continuous] = true : reste ouvert et appelle [onCode] à chaque produit (caisse).
/// [continuous] = false : retourne le premier code lu (Navigator.pop).
class ScanPage extends StatefulWidget {
  final bool continuous;
  final Future<String?> Function(String code)? onCode;
  const ScanPage({super.key, this.continuous = false, this.onCode});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final MobileScannerController ctrl = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
  );
  String? lastCode;
  DateTime lastTime = DateTime(2000);
  String message = '';
  bool busy = false;
  int count = 0;

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  Future<void> _detect(BarcodeCapture cap) async {
    if (busy || cap.barcodes.isEmpty) return;
    final code = cap.barcodes.first.rawValue;
    if (code == null || code.trim().isEmpty) return;
    final now = DateTime.now();
    // même code lu plusieurs fois de suite : on attend 1,5 s
    if (code == lastCode && now.difference(lastTime).inMilliseconds < 1500) return;
    lastCode = code;
    lastTime = now;
    if (!widget.continuous) {
      HapticFeedback.mediumImpact();
      Navigator.pop(context, code.trim());
      return;
    }
    busy = true;
    final msg = await widget.onCode?.call(code.trim());
    HapticFeedback.mediumImpact();
    if (mounted) {
      setState(() {
        message = msg ?? code;
        count++;
      });
    }
    busy = false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(tr('Scanner')),
        actions: [
          IconButton(icon: const Icon(Icons.flash_on), onPressed: () => ctrl.toggleTorch()),
          IconButton(icon: const Icon(Icons.cameraswitch), onPressed: () => ctrl.switchCamera()),
        ],
      ),
      body: Stack(children: [
        MobileScanner(controller: ctrl, onDetect: _detect),
        Center(
          child: Container(
            width: 260,
            height: 160,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.greenAccent, width: 3),
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        if (widget.continuous)
          Positioned(
            left: 12,
            right: 12,
            bottom: 20,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (message.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.black.withAlpha(180),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
                ),
              const SizedBox(height: 10),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                icon: const Icon(Icons.check),
                label: Text('${tr('Terminé')} ($count)'),
                onPressed: () => Navigator.pop(context),
              ),
            ]),
          ),
      ]),
    );
  }
}
