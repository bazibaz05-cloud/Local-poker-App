import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../app/router.dart';
import '../../app/textes.dart';
import '../../network/network.dart';

/// Scan du QR code de la table. Renvoie le [JoinInfo] lu.
class ScanScreen extends StatefulWidget {
  /// Crée l'écran.
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  String? _message;
  String? _lastRejected;
  bool _done = false;

  @override
  void dispose() {
    unawaited(_controller.dispose());
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final code in capture.barcodes) {
      final text = code.rawValue;
      if (text == null || text == _lastRejected) continue;
      try {
        final info = JoinInfo.parse(text);
        _done = true;
        unawaited(_controller.stop());
        Navigator.of(context).pop(info);
        return;
      } on JoinInfoVersionException catch (e) {
        _reject(text, e.messageFr);
      } on FormatException {
        _reject(text, Textes.invalidQr);
      }
    }
  }

  void _reject(String text, String message) {
    _lastRejected = text;
    setState(() => _message = message);
  }

  void _toManual() {
    unawaited(Navigator.of(context).pushReplacementNamed(Routes.manual));
  }

  Widget _error(BuildContext context, MobileScannerException e) {
    final text = switch (e.errorCode) {
      MobileScannerErrorCode.permissionDenied => Textes.cameraDenied,
      MobileScannerErrorCode.unsupported => Textes.cameraUnavailable,
      _ => '${Textes.cameraUnavailable}\n(${e.errorDetails?.message ?? ''})',
    };
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.no_photography, size: 48, color: Colors.white),
              const SizedBox(height: 16),
              Text(
                text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _toManual,
                child: const Text(Textes.manualEntry),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(Textes.scanTitle),
        actions: [
          IconButton(
            tooltip: 'Lampe',
            onPressed: () => unawaited(_controller.toggleTorch()),
            icon: const Icon(Icons.flashlight_on),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: _error,
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white, width: 3),
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_message case final message?)
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        message,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  Text(
                    Textes.scanHelp,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      shadows: [Shadow(blurRadius: 4)],
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _toManual,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white),
                    ),
                    child: const Text(Textes.manualEntry),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
