import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// يعيد أول باركود تقرؤه الكاميرا.
class BarcodeScanScreen extends StatefulWidget {
  const BarcodeScanScreen({super.key});
  @override
  State<BarcodeScanScreen> createState() => _BarcodeScanScreenState();
}

class _BarcodeScanScreenState extends State<BarcodeScanScreen> {
  bool done = false;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('وجّه الكاميرا نحو الباركود')),
        body: MobileScanner(
          onDetect: (capture) {
            if (done) return;
            for (final barcode in capture.barcodes) {
              final value = barcode.rawValue;
              if (value != null && value.isNotEmpty) {
                done = true;
                Navigator.pop(context, value);
                return;
              }
            }
          },
        ),
      );
}
