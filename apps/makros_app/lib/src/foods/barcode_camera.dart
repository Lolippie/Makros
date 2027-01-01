import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../theme.dart';

class BarcodeCamera extends StatefulWidget {
  const BarcodeCamera({super.key, required this.onCode});

  final ValueChanged<String> onCode;

  @override
  State<BarcodeCamera> createState() => _BarcodeCameraState();
}

class _BarcodeCameraState extends State<BarcodeCamera> {
  final _controller = MobileScannerController(
    formats: const [
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
    ],
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MobileScanner(
    controller: _controller,
    onDetect: (capture) {
      final code = capture.barcodes.firstOrNull?.rawValue;
      if (code != null) widget.onCode(code);
    },
    errorBuilder: (context, error) => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          error.errorCode == MobileScannerErrorCode.permissionDenied
              ? 'Makros n’a pas accès à la caméra. Autorise-la dans les '
                    'réglages du téléphone, ou tape le numéro.'
              : 'La caméra ne démarre pas. Tape le numéro.',
          textAlign: TextAlign.center,
          style: body(15, weight: 600).copyWith(color: Palette.creme),
        ),
      ),
    ),
  );
}
