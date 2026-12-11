import 'dart:math' as math;
import 'package:billing_app/core/services/sound_service.dart';
import 'package:billing_app/core/widgets/scanner_overlay.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:go_router/go_router.dart';
import 'package:vibration/vibration.dart';

class ScannerPage extends StatefulWidget {
  const ScannerPage({super.key});

  @override
  State<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<ScannerPage> {
  final MobileScannerController controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    returnImage: false,
    formats: const [
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
      BarcodeFormat.code128,
      BarcodeFormat.code39,
      BarcodeFormat.codabar,
      BarcodeFormat.qrCode,
    ],
  );
  bool _isScanned = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(
    BarcodeCapture capture, {
    required Size widgetSize,
    required Rect scanWindow,
  }) async {
    if (_isScanned) return;
    final targeted = filterBarcodesInScanWindow(
      capture,
      widgetSize: widgetSize,
      scanWindow: scanWindow,
    );
    if (targeted.isEmpty) return;

    final rawValue = targeted.first.rawValue!.trim();
    _isScanned = true;

    if (controller.value.isRunning) {
      await controller.stop();
    }

    await SoundService.instance.playScanSound();

    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      final hasVibrator = await Vibration.hasVibrator();
      if (hasVibrator == true) {
        Vibration.vibrate();
      }
    }

    if (mounted) {
      context.pop(rawValue);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) async {
        if (controller.value.isRunning) {
          await controller.stop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: Icon(
              Icons.chevron_left,
              size: 28,
              color: Theme.of(context).primaryColor,
            ),
            onPressed: () async {
              if (controller.value.isRunning) {
                await controller.stop();
              }
              if (context.mounted) {
                context.pop();
              }
            },
          ),
          title: const Text(
            'Scan Barcode',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final layoutSize = constraints.biggest;
            final scanWidth = math.min(layoutSize.width * 0.82, 300.0);
            const scanHeight = 105.0;
            final scanWindow = Rect.fromCenter(
              center: layoutSize.center(const Offset(0, -30)),
              width: scanWidth,
              height: scanHeight,
            );

            return Stack(
              children: [
                MobileScanner(
                  controller: controller,
                  tapToFocus: true,
                  onDetect: (capture) => _onDetect(
                    capture,
                    widgetSize: layoutSize,
                    scanWindow: scanWindow,
                  ),
                ),
                ScannerOverlay(
                  scanWindow: scanWindow,
                  hintText: 'Align red line over barcode',
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
