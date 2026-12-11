import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../theme/app_theme.dart';

/// Filters [capture.barcodes] to those overlapping [scanWindow]
/// (expanded by [tolerance] in widget coordinates) and sorts closest-first
/// to [scanWindow.center].
///
/// Checking bounding-box overlap avoids native `scanWindow` cropping issues
/// while preventing accidental reads of neighboring barcodes on dense sheets.
List<Barcode> filterBarcodesInScanWindow(
  BarcodeCapture capture, {
  required Size widgetSize,
  required Rect scanWindow,
  double tolerance = 20.0,
}) {
  final barcodes = capture.barcodes
      .where((b) => b.rawValue != null && b.rawValue!.trim().isNotEmpty)
      .toList();
  if (barcodes.isEmpty) return const [];

  final imageSize = capture.size;
  if (imageSize.isEmpty || widgetSize.isEmpty) {
    return barcodes;
  }

  final widthRatio = widgetSize.width / imageSize.width;
  final heightRatio = widgetSize.height / imageSize.height;
  final coverRatio = math.max(widthRatio, heightRatio);
  final horizontalPad = (imageSize.width * coverRatio - widgetSize.width) / 2;
  final verticalPad = (imageSize.height * coverRatio - widgetSize.height) / 2;

  final targetZone = scanWindow.inflate(tolerance);
  final targetCenter = scanWindow.center;

  final List<({Barcode barcode, double distSq})> matched = [];
  for (final barcode in barcodes) {
    if (barcode.corners.isEmpty) {
      matched.add((barcode: barcode, distSq: 0.0));
      continue;
    }

    double minX = double.infinity;
    double minY = double.infinity;
    double maxX = double.negativeInfinity;
    double maxY = double.negativeInfinity;
    double sumX = 0;
    double sumY = 0;

    for (final c in barcode.corners) {
      final wx = c.dx * coverRatio - horizontalPad;
      final wy = c.dy * coverRatio - verticalPad;
      if (wx < minX) minX = wx;
      if (wy < minY) minY = wy;
      if (wx > maxX) maxX = wx;
      if (wy > maxY) maxY = wy;
      sumX += wx;
      sumY += wy;
    }

    final barcodeRect = Rect.fromLTRB(minX, minY, maxX, maxY);
    final center = Offset(
      sumX / barcode.corners.length,
      sumY / barcode.corners.length,
    );

    if (targetZone.overlaps(barcodeRect)) {
      matched.add((
        barcode: barcode,
        distSq: (center - targetCenter).distanceSquared,
      ));
    }
  }

  matched.sort((a, b) => a.distSq.compareTo(b.distSq));
  return [for (final m in matched) m.barcode];
}

/// A precision scanner overlay with a cutout window, corner brackets,
/// and an aiming laser line to target single barcodes on dense lists.
class ScannerOverlay extends StatelessWidget {
  final Rect scanWindow;
  final Color? blinkColor;
  final String? hintText;

  const ScannerOverlay({
    super.key,
    required this.scanWindow,
    this.blinkColor,
    this.hintText,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final hintTop = math.max(
            4.0,
            math.min(scanWindow.bottom + 8, constraints.maxHeight - 28),
          );
          return Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: _ScannerOverlayPainter(
                  scanWindow: scanWindow,
                  borderColor: blinkColor ?? AppTheme.primaryColor,
                  blinkColor: blinkColor,
                ),
              ),
              if (hintText != null)
                Positioned(
                  left: 12,
                  right: 12,
                  top: hintTop,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.68),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: Color(0xFFEF4444),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              hintText!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ScannerOverlayPainter extends CustomPainter {
  final Rect scanWindow;
  final Color borderColor;
  final Color? blinkColor;

  _ScannerOverlayPainter({
    required this.scanWindow,
    required this.borderColor,
    this.blinkColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final backgroundPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));

    const borderRadius = 12.0;
    final cutoutRRect = RRect.fromRectAndRadius(
      scanWindow,
      const Radius.circular(borderRadius),
    );
    final cutoutPath = Path()..addRRect(cutoutRRect);

    // 1. Darkened outer mask with clear cutout
    final maskPath =
        Path.combine(PathOperation.difference, backgroundPath, cutoutPath);
    final maskPaint = Paint()..color = const Color(0x99000000); // 60% black
    canvas.drawPath(maskPath, maskPaint);

    // 2. Glow effect if blinking
    if (blinkColor != null) {
      final glowPaint = Paint()
        ..color = blinkColor!.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.0
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
      canvas.drawRRect(cutoutRRect, glowPaint);
    }

    // 3. Subtle slot border
    final borderPaint = Paint()
      ..color = (blinkColor ?? Colors.white).withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRRect(cutoutRRect, borderPaint);

    // 4. Corner brackets
    final cornerPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = blinkColor != null ? 4.0 : 3.0
      ..strokeCap = StrokeCap.round;

    const cornerLength = 22.0;
    final r = scanWindow;

    // Top-Left
    canvas.drawLine(
        Offset(r.left, r.top + cornerLength), Offset(r.left, r.top), cornerPaint);
    canvas.drawLine(
        Offset(r.left, r.top), Offset(r.left + cornerLength, r.top), cornerPaint);

    // Top-Right
    canvas.drawLine(Offset(r.right - cornerLength, r.top),
        Offset(r.right, r.top), cornerPaint);
    canvas.drawLine(Offset(r.right, r.top),
        Offset(r.right, r.top + cornerLength), cornerPaint);

    // Bottom-Left
    canvas.drawLine(Offset(r.left, r.bottom - cornerLength),
        Offset(r.left, r.bottom), cornerPaint);
    canvas.drawLine(Offset(r.left, r.bottom),
        Offset(r.left + cornerLength, r.bottom), cornerPaint);

    // Bottom-Right
    canvas.drawLine(Offset(r.right - cornerLength, r.bottom),
        Offset(r.right, r.bottom), cornerPaint);
    canvas.drawLine(Offset(r.right, r.bottom),
        Offset(r.right, r.bottom - cornerLength), cornerPaint);

    // 5. Center Laser Aiming Line
    final laserY = r.top + (r.height * 0.5);
    final laserPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          const Color(0x00EF4444),
          blinkColor ?? const Color(0xFFEF4444), // Red laser or green blink
          const Color(0x00EF4444),
        ],
        stops: const [0.0, 0.5, 1.0],
      ).createShader(Rect.fromLTWH(r.left, laserY - 1, r.width, 2))
      ..strokeWidth = blinkColor != null ? 3.0 : 1.8;

    canvas.drawLine(
      Offset(r.left + 10, laserY),
      Offset(r.right - 10, laserY),
      laserPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ScannerOverlayPainter oldDelegate) {
    return oldDelegate.scanWindow != scanWindow ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.blinkColor != blinkColor;
  }
}
