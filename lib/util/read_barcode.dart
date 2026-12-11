import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cardabase/util/camera_barcode_scanner.dart';
import 'package:cardabase/util/decode_barcode.dart';
import 'package:cardabase/util/platform_support.dart';
import 'package:cardabase/util/vibration_provider.dart';
import 'package:cardabase/util/widgets/blur_wrapper.dart';
import 'package:cardabase/util/widgets/custom_snack_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get_it/get_it.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:qr_code_scanner_plus/qr_code_scanner_plus.dart';
import 'package:zxing_lib/zxing.dart' show Result;

import '../feature/settings/get_it.dart';
import '../feature/settings/model.dart';

class QRBarReader extends StatefulWidget {
  const QRBarReader({super.key});

  @override
  State<StatefulWidget> createState() => _QRBarReaderState();
}

class _QRBarReaderState extends State<QRBarReader> {
  Barcode? result;
  QRViewController? controller;
  final GlobalKey qrKey = GlobalKey(debugLabel: 'QR');
  bool _isFlashOn = false;

  /// Which camera [CameraBarcodeScanner] uses, where there is no native
  /// scanner to flip.
  int _cameraIndex = 0;

  bool _permissionDeniedShown = false;

  @override
  void reassemble() {
    super.reassemble();
    if (Platform.isAndroid) {
      controller?.pauseCamera();
    }
    controller?.resumeCamera();
  }

  @override
  void initState() {
    super.initState();
    _permissionDeniedShown = false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder(
      valueListenable: GetIt.I<SettingsBox>().listenable(),
      builder: (context, box, _) {
        final settings = box.value;
        final advancedTextures = settings.theme.advancedTextures;
        final rightBackButton = settings.theme.rightBackButton;
        final backButton = Padding(
          padding: const EdgeInsets.fromLTRB(5, 5, 5, 0),
          child: BlurWrapper(
            useBlur: advancedTextures,
            isCircle: true,
            blurSigma: 10,
            child: Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface.withValues(alpha: .4),
                shape: BoxShape.circle,
              ),
              child: IconButton(
                style: ButtonStyle(
                  iconSize: const WidgetStatePropertyAll(24),
                  iconColor: WidgetStatePropertyAll(
                    theme.colorScheme.inverseSurface,
                  ),
                ),
                icon: const Icon(Icons.arrow_back_ios_new),
                onPressed: () {
                  controller?.pauseCamera();
                  Navigator.of(context).pop();
                },
              ),
            ),
          ),
        );

        return Scaffold(
          extendBodyBehindAppBar: true,
          appBar: AppBar(
            automaticallyImplyLeading: false,
            forceMaterialTransparency: true,
            leading: !rightBackButton ? backButton : null,
            actions: [
              if (rightBackButton) backButton,
            ],
            //flexibleSpace: advancedTextures ? const BlurAppBarBackground() : null,
          ),
          body: Column(
            children: <Widget>[
              Expanded(flex: 4, child: _buildQrView(context)),
            ],
          ),
          floatingActionButtonLocation:
              FloatingActionButtonLocation.centerFloat,
          floatingActionButton: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: 10,
            ),
            child: BlurWrapper(
              useBlur: advancedTextures,
              borderRadius: BorderRadius.circular(20),
              blurSigma: 10,
              child: Container(
                //margin: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  color: theme.colorScheme.surface.withValues(alpha: .4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Container(
                      margin: const EdgeInsets.all(10),
                      child: IconButton(
                        style: ButtonStyle(
                          iconSize: const WidgetStatePropertyAll(30),
                          iconColor: WidgetStatePropertyAll(
                            theme.colorScheme.inverseSurface,
                          ),
                        ),
                        icon: const Icon(
                          Icons.cameraswitch,
                          size: 30,
                        ),
                        onPressed: () async {
                          if (!hasNativeBarcodeScanner) {
                            setState(() => _cameraIndex++);
                            return;
                          }
                          await controller?.flipCamera();
                          if (mounted) setState(() {});
                        },
                      ),
                    ),
                    if (supportsTorch)
                      Container(
                        margin: const EdgeInsets.all(10),
                        child: IconButton(
                          style: ButtonStyle(
                            iconSize: const WidgetStatePropertyAll(30),
                            iconColor: WidgetStatePropertyAll(
                              theme.colorScheme.inverseSurface,
                            ),
                          ),
                          icon: Icon(
                            _isFlashOn
                                ? Icons.flash_on
                                : Icons.flash_off,
                            size: 30,
                          ),
                          onPressed: () async {
                            await controller?.toggleFlash();
                            setState(() {
                              _isFlashOn = !_isFlashOn;
                            });
                            if (mounted) setState(() {});
                          },
                        ),
                      ),
                    Container(
                      margin: const EdgeInsets.all(10),
                      child: IconButton(
                        style: ButtonStyle(
                          iconSize: const WidgetStatePropertyAll(30),
                          iconColor: WidgetStatePropertyAll(
                            theme.colorScheme.inverseSurface,
                          ),
                        ),
                        icon: const Icon(
                          Icons.photo,
                          size: 30,
                        ),
                        onPressed: _pickImage,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildQrView(BuildContext context) {
    final scanArea = (MediaQuery.of(context).size.width < 400 ||
            MediaQuery.of(context).size.height < 400)
        ? 250.0
        : 400.0;
    if (!hasNativeBarcodeScanner) {
      return CameraBarcodeScanner(
        cameraIndex: _cameraIndex,
        scanAreaSize: scanArea,
        onDetected: (result) => Navigator.pop(context, {
          'code': result.text,
          'format': result.barcodeFormat.toString(),
        }),
      );
    }
    return QRView(
      key: qrKey,
      onQRViewCreated: _onQRViewCreated,
      overlay: QrScannerOverlayShape(
        borderColor: const Color(0xFF1960A5),
        borderRadius: 10,
        borderLength: 50,
        borderWidth: 12,
        cutOutSize: scanArea,
      ),
      onPermissionSet: (ctrl, p) => _onPermissionSet(context, ctrl, p),
    );
  }

  void _onQRViewCreated(QRViewController controller) {
    if (!mounted) {
      return;
    }
    setState(() {
      this.controller = controller;
    });
    controller.scannedDataStream.listen((scanData) async {
      if (!mounted) {
        return;
      }

      setState(() {
        result = scanData;
      });
      await this.controller?.pauseCamera();

      if (mounted) {
        Navigator.pop(context, {
          'code': result?.code,
          'format': result?.format.toString(),
        });
      }
    });
  }

  Future<void> _pickImage() async {
    final imageFile =
        await ImagePicker().pickImage(source: ImageSource.gallery);
    if (imageFile == null) return;

    final result = await _findBarcodeInPicture(await imageFile.readAsBytes());

    if (!mounted) {
      return;
    }

    if (result != null) {
      Navigator.pop(context, {
        'code': result.text,
        'format': result.barcodeFormat.toString(),
      });
    } else {
      GetIt.I<VibrationProvider>().vibrateError();
      showCustomSnackBar(context, 'No barcode found in this picture', false);
    }
  }

  /// Static, so the closure sent to the isolate cannot capture this state.
  static Future<Result?> _findBarcodeInPicture(Uint8List encoded) {
    return Isolate.run(() {
      final image = LuminanceImage.fromEncoded(encoded);
      return image == null ? null : decodeBarcode(image, tryHarder: true);
    });
  }

  void _onPermissionSet(BuildContext context, QRViewController ctrl, bool p) {
    if (!p) {
      if (!_permissionDeniedShown) {
        GetIt.I<VibrationProvider>().vibrateError();
        controller?.pauseCamera();
        Navigator.of(context).pop();
        if (mounted) {
          showCustomSnackBar(context, 'No camera permission!', false);
          setState(() {
            _permissionDeniedShown = true;
          });
        }
      }
    } else if (_permissionDeniedShown && mounted) {
      setState(() {
        _permissionDeniedShown = false;
      });
    }
  }

  @override
  void dispose() {
    super.dispose();
  }
}
