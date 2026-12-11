import 'dart:isolate';

import 'package:camera/camera.dart';
import 'package:cardabase/util/decode_barcode.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zxing_lib/zxing.dart';

/// A live barcode scanner that decodes the frames of the `camera` plugin
/// itself, for platforms where `qr_code_scanner_plus` has no implementation.
class CameraBarcodeScanner extends StatefulWidget {
  const CameraBarcodeScanner({
    super.key,
    required this.cameraIndex,
    required this.scanAreaSize,
    required this.onDetected,
  });

  /// Which of the available cameras to use. Wraps around, so counting up
  /// cycles through all of them.
  final int cameraIndex;

  /// Width and height of the square marked on the preview to show where to
  /// hold the code.
  final double scanAreaSize;

  /// Called once, with the first barcode found.
  final ValueChanged<Result> onDetected;

  @override
  State<CameraBarcodeScanner> createState() => _CameraBarcodeScannerState();
}

class _CameraBarcodeScannerState extends State<CameraBarcodeScanner> {
  CameraController? _controller;
  String? _error;
  bool _isDecoding = false;
  bool _isDetected = false;

  @override
  void initState() {
    super.initState();
    _startCamera();
  }

  @override
  void didUpdateWidget(CameraBarcodeScanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cameraIndex != widget.cameraIndex) {
      _stopCamera().then((_) => _startCamera());
    }
  }

  @override
  void dispose() {
    _stopCamera();
    super.dispose();
  }

  Future<void> _startCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        _showError('No camera found. Use a picture instead.');
        return;
      }
      final controller = CameraController(
        cameras[widget.cameraIndex % cameras.length],
        ResolutionPreset.high,
        enableAudio: false,
      );
      _controller = controller;
      await controller.initialize();
      if (!mounted || _controller != controller) {
        return;
      }
      await controller.startImageStream(_decodeFrame);
      setState(() => _error = null);
    } on CameraException catch (e) {
      _showError('Could not start the camera: ${e.description ?? e.code}');
    }
  }

  Future<void> _stopCamera() async {
    final controller = _controller;
    _controller = null;
    await controller?.dispose();
  }

  void _showError(String message) {
    if (mounted) {
      setState(() => _error = message);
    }
  }

  /// Frames keep coming while one is being decoded; those are dropped, so the
  /// scanner always looks at a recent frame and never queues up work.
  void _decodeFrame(CameraImage frame) {
    if (_isDecoding || _isDetected) {
      return;
    }
    _isDecoding = true;
    _decodeInBackground(frame).then(
      (result) {
        _isDecoding = false;
        if (result == null || _isDetected || !mounted) {
          return;
        }
        _isDetected = true;
        widget.onDetected(result);
      },
      onError: (_) {
        _isDecoding = false;
      },
    );
  }

  /// Static, so the closure sent to the isolate cannot capture this state.
  static Future<Result?> _decodeInBackground(CameraImage frame) {
    final plane = frame.planes.first;
    final bytes = plane.bytes;
    final width = frame.width;
    final height = frame.height;
    final bytesPerRow = plane.bytesPerRow;
    return Isolate.run(
      () => decodeBarcode(
        LuminanceImage.fromBgra(
          bytes,
          width: width,
          height: height,
          bytesPerRow: bytesPerRow,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(error, textAlign: TextAlign.center),
        ),
      );
    }

    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const Center(child: CircularProgressIndicator());
    }

    final previewSize = controller.value.previewSize;
    return Stack(
      fit: StackFit.expand,
      children: [
        ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: previewSize?.width ?? 1280,
              height: previewSize?.height ?? 720,
              child: controller.buildPreview(),
            ),
          ),
        ),
        CustomPaint(
          painter: _ScanAreaPainter(
            size: widget.scanAreaSize,
            color: const Color(0xFF1960A5),
          ),
        ),
      ],
    );
  }
}

/// Dims everything around a square in the middle and marks its corners.
///
/// `QrScannerOverlayShape` is not used here: it cuts its hole with a blend
/// mode, which comes out inverted over a camera texture.
class _ScanAreaPainter extends CustomPainter {
  const _ScanAreaPainter({required this.size, required this.color});

  final double size;
  final Color color;

  static const _radius = 10.0;
  static const _cornerLength = 50.0;
  static const _cornerWidth = 12.0;

  @override
  void paint(Canvas canvas, Size canvasSize) {
    final side = size.clamp(0.0, canvasSize.shortestSide - _cornerWidth * 2);
    final area = Rect.fromCenter(
      center: canvasSize.center(Offset.zero),
      width: side,
      height: side,
    );

    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & canvasSize)
        ..addRRect(RRect.fromRectAndRadius(area, const Radius.circular(_radius))),
      Paint()..color = Colors.black54,
    );

    final corners = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _cornerWidth;
    final outer = area.inflate(_cornerWidth / 2);
    for (final (corner, dx, dy) in [
      (outer.topLeft, 1.0, 1.0),
      (outer.topRight, -1.0, 1.0),
      (outer.bottomLeft, 1.0, -1.0),
      (outer.bottomRight, -1.0, -1.0),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(corner.dx, corner.dy + dy * _cornerLength)
          ..lineTo(corner.dx, corner.dy)
          ..lineTo(corner.dx + dx * _cornerLength, corner.dy),
        corners,
      );
    }
  }

  @override
  bool shouldRepaint(_ScanAreaPainter oldDelegate) =>
      oldDelegate.size != size || oldDelegate.color != color;
}
